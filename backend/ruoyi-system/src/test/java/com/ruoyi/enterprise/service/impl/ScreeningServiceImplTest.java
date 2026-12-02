package com.ruoyi.enterprise.service.impl;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ScreeningMapper;
import com.ruoyi.enterprise.service.ApplicationStatusService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.enterprise.ai.completion.screening.ScreeningAiEvaluator;
import com.ruoyi.system.mapper.DashboardMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.SimpleTransactionStatus;

class ScreeningServiceImplTest
{
    ScreeningServiceImpl service;
    ScreeningMapper mapper;
    DashboardMapper dashboard;
    ScreeningAiEvaluator evaluator;
    PlatformTransactionManager transactions;
    TalStatusService talStatusService;
    ApplicationStatusService applicationStatusService;
    ApplicationStatusMapper applicationStatusMapper;

    @BeforeEach void setup()
    {
        service = new ScreeningServiceImpl();
        mapper = mock(ScreeningMapper.class); dashboard = mock(DashboardMapper.class);
        evaluator = mock(ScreeningAiEvaluator.class); transactions = mock(PlatformTransactionManager.class);
        talStatusService = mock(TalStatusService.class);
        applicationStatusService = mock(ApplicationStatusService.class);
        applicationStatusMapper = mock(ApplicationStatusMapper.class);
        ReflectionTestUtils.setField(service, "screeningMapper", mapper);
        ReflectionTestUtils.setField(service, "dashboardMapper", dashboard);
        ReflectionTestUtils.setField(service, "evaluator", evaluator);
        ReflectionTestUtils.setField(service, "transactionManager", transactions);
        ReflectionTestUtils.setField(service, "talStatusService", talStatusService);
        ReflectionTestUtils.setField(service, "applicationStatusService", applicationStatusService);
        ReflectionTestUtils.setField(service, "applicationStatusMapper", applicationStatusMapper);
        when(transactions.getTransaction(any())).thenAnswer(call -> new SimpleTransactionStatus());
        when(dashboard.selectCompanyIdByUser(3L)).thenReturn(1L);
        when(mapper.selectPosition(1L, 7L)).thenReturn(Map.of("positionId", 7L, "title", "演示数据Java岗位", "positionVersion", "p1"));
        when(mapper.selectScreenableCandidates(7L)).thenReturn(List.of(candidate(11L, 21L)));
        when(mapper.selectSnapshotByApp(anyLong())).thenAnswer(call -> {
            Object applicationId = call.getArgument(0);
            return Map.of("snapshotId", applicationId, "contentHash", "hash-" + applicationId);
        });
        when(mapper.selectOwnedCandidate(anyLong(), anyLong())).thenReturn(null);
        when(mapper.selectSnapshotSkills(anyLong())).thenReturn(List.of("Java"));
        when(mapper.selectSnapshotEducation(anyLong())).thenReturn(List.of(Map.of("major", "计算机科学")));
        when(mapper.selectSnapshotWork(anyLong())).thenReturn(List.of());
        when(mapper.selectSnapshotProject(anyLong())).thenReturn(List.of(Map.of("description", "Java订单开发")));
        when(mapper.selectPositionSkills(7L)).thenReturn(List.of("Java"));
        when(mapper.selectTaskStatus(1L, 7L)).thenReturn(Map.of("taskId", 7L, "state", "processing"));
        when(mapper.claimTask(eq(1L), eq(7L), anyString(), eq(1))).thenAnswer(call -> {
            when(mapper.lockTask(1L, 7L)).thenReturn(Map.of("runId", call.getArgument(2)));
            return 1;
        });
        when(mapper.updateTask(anyLong(), anyLong(), anyString(), anyString(), anyInt(), anyInt(), nullable(String.class))).thenReturn(1);
    }

    @AfterEach void cleanup() { service.shutdown(); }

    /** 一个投递只会携带自己的快照与内容哈希；AI 只按该快照分析。 */
    Map<String, Object> candidate(long talentId, long applicationId)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("talentId", talentId);
        row.put("applicationId", applicationId);
        row.put("resumeId", applicationId);
        row.put("snapshotId", applicationId);
        row.put("contentHash", "hash-" + applicationId);
        row.put("snapshotAt", "2026-11-01 10:00:00");
        return row;
    }

    Map<String, Object> analysis()
    {
        return new LinkedHashMap<>(Map.of("resultId", 11L, "totalScore", 82.0, "source", "llm",
                "skillMatch", 82.0, "recommendation", "演示数据：Java订单项目与后端岗位相关，建议核实项目贡献。"));
    }

    @Test void unboundUserNeverFallsBackToCompanyOne()
    {
        when(dashboard.selectCompanyIdByUser(3L)).thenReturn(null);
        assertThrows(ServiceException.class, () -> service.triggerScreeningAsync(3L, 7L, 20));
        verifyNoInteractions(mapper, evaluator);
    }

    @Test void foreignPositionIsRejectedBeforeReadingResumes()
    {
        when(mapper.selectPosition(1L, 7L)).thenReturn(null);
        assertThrows(ServiceException.class, () -> service.triggerScreeningAsync(3L, 7L, 20));
        verify(mapper, never()).selectCandidatesByPosition(anyLong()); verifyNoInteractions(evaluator);
    }

    @Test void taskReturnsBeforeModelCompletesAndPersistsValidatedReportAtomically() throws Exception
    {
        CountDownLatch started = new CountDownLatch(1), release = new CountDownLatch(1);
        when(evaluator.evaluate(anyMap(), anyList())).thenAnswer(call -> {
            started.countDown(); release.await(2, TimeUnit.SECONDS); return List.of(analysis());
        });
        try
        {
            Map<String, Object> reply = service.triggerScreeningAsync(3L, 7L, 20);
            assertEquals(true, reply.get("processing"));
            assertTrue(started.await(1, TimeUnit.SECONDS));
            verify(mapper, never()).saveAnalysis(anyMap());
        }
        finally { release.countDown(); }
        verify(mapper, timeout(2000)).updateTask(eq(1L), eq(7L), anyString(), eq("completed"), eq(1), eq(1), isNull());
        var row = ArgumentCaptor.forClass(Map.class);
        verify(mapper).saveAnalysis(row.capture());
        assertEquals(1L, row.getValue().get("companyId"));
        assertEquals(7L, row.getValue().get("positionId"));
        assertEquals("llm", JSON.parseObject(row.getValue().get("report").toString()).get("source"));
        verify(transactions).commit(any());
    }

    @Test void legacyTriggerWaitsForCompletionRatherThanReportingPrematureSuccess()
    {
        when(evaluator.evaluate(anyMap(), anyList())).thenReturn(List.of(analysis()));
        when(mapper.updateTask(eq(1L), eq(7L), anyString(), eq("completed"), eq(1), eq(1), isNull())).thenAnswer(call -> {
            when(mapper.selectTaskStatus(1L, 7L)).thenReturn(Map.of("taskId", 7L, "state", "completed", "passedCount", 1));
            return 1;
        });
        Map<String, Object> reply = service.triggerScreening(3L, 7L, 20);
        assertEquals("completed", reply.get("state"));
        assertEquals(false, reply.get("processing"));
        assertEquals(20, reply.get("topN"));
        verify(mapper).saveAnalysis(anyMap());
    }

    @Test void providerFailurePreservesOldScoresAndReports()
    {
        when(evaluator.evaluate(anyMap(), anyList())).thenThrow(new ServiceException("模型暂不可用"));
        service.triggerScreeningAsync(3L, 7L, 20);
        verify(mapper, timeout(2000)).updateTask(eq(1L), eq(7L), anyString(), eq("failed"), eq(0), eq(0), contains("模型暂不可用"));
        verify(mapper, never()).saveAnalysis(anyMap()); verify(mapper, never()).updateMatchedScore(anyLong(), any());
    }

    @Test void duplicateTriggerDoesNotCallModelAgain()
    {
        when(mapper.claimTask(eq(1L), eq(7L), anyString(), eq(1))).thenReturn(0);
        assertEquals(true, service.triggerScreeningAsync(3L, 7L, 20).get("processing"));
        verifyNoInteractions(evaluator);
    }

    @Test void oldRuleScoresAreNotExposedAsAiAnalysis()
    {
        when(mapper.selectResultsByPosition(7L)).thenReturn(new ArrayList<>(List.of(new LinkedHashMap<>(Map.of("resultId", 11L, "totalScore", 95.0)))));
        var row = service.listResults(3L, 7L).get(0);
        assertNull(row.get("totalScore")); assertNull(row.get("skillMatch"));
        assertEquals("not_analyzed", row.get("source"));
    }

    @Test void jobResultReadsOnlyThatJobsReport()
    {
        when(mapper.selectResultsByPosition(7L)).thenReturn(new ArrayList<>(List.of(new LinkedHashMap<>(Map.of("resultId", 11L)))));
        when(mapper.selectAnalysis(1L, 7L, null, 11L)).thenReturn(Map.of("report", JSON.toJSONString(analysis()), "generatedAt", "2026-10-20 10:00:00"));
        assertEquals(82.0, ((Number)service.listResults(3L, 7L).get(0).get("totalScore")).doubleValue());
        verify(mapper, never()).selectLatestAnalysis(anyLong(), anyLong());
    }

    @Test void reportChecksCompanyBeforeReadingContent()
    {
        assertThrows(ServiceException.class, () -> service.getReport(3L, 11L));
        verify(mapper, never()).selectLatestAnalysis(anyLong(), anyLong());
    }

    @Test void saveFailureRollsBackOnlyCurrentCandidate()
    {
        when(evaluator.evaluate(anyMap(), anyList())).thenReturn(List.of(analysis()));
        when(mapper.saveAnalysis(anyMap())).thenThrow(new IllegalStateException("synthetic-private-database-message"));
        service.triggerScreeningAsync(3L, 7L, 20);
        verify(transactions, timeout(2000)).rollback(any());
        verify(mapper, timeout(2000)).updateTask(eq(1L), eq(7L), anyString(), eq("failed"), eq(0), eq(0), contains("已完成的独立分析已保存"));
        verify(transactions, never()).commit(any());
    }

    @Test void incrementalSkipsExistingReportsWithoutContactingModel()
    {
        when(mapper.selectAnalyzedCandidates(1L, 7L)).thenReturn(List.of(Map.of("candidateId", 11L, "resumeVersion", "v1", "positionVersion", "p1")));
        when(mapper.selectTaskStatus(1L, 7L)).thenReturn(Map.of("state", "completed"));
        var reply = service.triggerScreeningAsync(3L, 7L, 20);
        assertEquals(false, reply.get("processing"));
        assertEquals(0, reply.get("candidateCount"));
        assertEquals(1, reply.get("skippedCount"));
        verifyNoInteractions(evaluator);
        verify(mapper, never()).claimTask(anyLong(), anyLong(), anyString(), anyInt());
        verify(mapper, never()).saveAnalysis(anyMap());
    }

    @Test void newCandidateOnlyGetsIndependentRequestAndExistingScoreIsNotWritten()
    {
        when(mapper.selectScreenableCandidates(7L)).thenReturn(List.of(candidate(12L, 22L), candidate(11L, 21L)));
        when(mapper.selectAnalyzedCandidates(1L, 7L)).thenReturn(List.of(Map.of("candidateId", 12L, "resumeVersion", "v1", "positionVersion", "p1")));
        when(evaluator.evaluate(anyMap(), anyList())).thenAnswer(call -> {
            List<Map<String, Object>> input = call.getArgument(1);
            assertEquals(1, input.size()); assertEquals(11L, input.get(0).get("candidateId"));
            assertFalse(input.get(0).containsKey("totalScore"));
            return List.of(analysis());
        });
        var reply = service.triggerScreeningAsync(3L, 7L, 20);
        assertEquals(1, reply.get("skippedCount"));
        verify(mapper, timeout(2000)).saveAnalysis(argThat(row -> row.get("resultId").equals(11L)));
        verify(evaluator, timeout(2000).times(1)).evaluate(anyMap(), anyList());
        verify(mapper, never()).updateMatchedScore(anyLong(), any());
    }

    @Test void existingReportIsReadEvenIfResumeChangedUntilExplicitFullAnalysis()
    {
        when(mapper.selectAnalyzedCandidates(1L, 7L)).thenReturn(List.of(
                Map.of("candidateId", 11L, "resumeVersion", "old", "positionVersion", "p1")));
        when(mapper.selectCandidatesByPosition(7L)).thenReturn(List.of(
                new LinkedHashMap<>(Map.of("talentId", 11L, "resumeId", 21L, "resumeVersion", "new"))));
        when(mapper.selectScreenableCandidates(7L)).thenReturn(List.of(
                new LinkedHashMap<>(Map.of("talentId", 11L, "resumeId", 21L, "resumeVersion", "new"))));
        var reply = service.triggerScreeningAsync(3L, 7L, 20);
        assertEquals(1, reply.get("skippedCount"));
        assertEquals(false, reply.get("processing"));
        verifyNoInteractions(evaluator);
        verify(mapper, never()).saveAnalysis(anyMap());
    }

    @Test void cachedMissingDimensionsBecomeZeroWithoutModelOrDatabaseWrite()
    {
        var report = analysis();
        Map<String, Object> dimensions = new LinkedHashMap<>();
        for (String key : ScreeningAiEvaluator.WEIGHTS.keySet())
        {
            Map<String, Object> dimension = new LinkedHashMap<>();
            dimension.put("score", null); dimension.put("evidence", List.of());
            dimensions.put(key, dimension);
        }
        dimensions.put("skillMatch", Map.of("score", 80.0, "evidence", List.of("Java")));
        report.put("dimensions", dimensions);
        when(mapper.selectResultsByPosition(7L)).thenReturn(new ArrayList<>(List.of(
                new LinkedHashMap<>(Map.of("resultId", 11L)))));
        when(mapper.selectAnalysis(1L, 7L, null, 11L)).thenReturn(Map.of("report", JSON.toJSONString(report)));
        var row = service.listResults(3L, 7L).get(0);
        assertEquals(0.0, row.get("researchMatch"));
        assertEquals(0.0, row.get("awardMatch"));
        assertEquals(20.0, row.get("totalScore"));
        verifyNoInteractions(evaluator);
        verify(mapper, never()).saveAnalysis(anyMap());
    }

    @Test void fullAnalysisReevaluatesExistingCandidate()
    {
        when(mapper.selectAnalyzedCandidates(1L, 7L)).thenReturn(List.of(Map.of("candidateId", 11L, "resumeVersion", "v1", "positionVersion", "p1")));
        when(evaluator.evaluate(anyMap(), anyList())).thenReturn(List.of(analysis()));
        service.triggerScreeningAsync(3L, 7L, 20, true);
        verify(mapper, timeout(2000)).saveAnalysis(anyMap());
        verify(evaluator).evaluate(anyMap(), argThat(input -> input.size() == 1));
        verify(mapper, never()).selectAnalyzedCandidates(anyLong(), anyLong());
    }

    @Test void secondFailureDoesNotUndoFirstCandidateResult()
    {
        when(mapper.selectScreenableCandidates(7L)).thenReturn(List.of(candidate(11L, 21L), candidate(12L, 22L)));
        when(mapper.claimTask(eq(1L), eq(7L), anyString(), eq(2))).thenAnswer(call -> {
            when(mapper.lockTask(1L, 7L)).thenReturn(Map.of("runId", call.getArgument(2))); return 1;
        });
        when(evaluator.evaluate(anyMap(), anyList())).thenReturn(List.of(analysis()))
                .thenThrow(new ServiceException("演示模型失败"));
        service.triggerScreeningAsync(3L, 7L, 20, true);
        verify(mapper, timeout(2000)).updateTask(eq(1L), eq(7L), anyString(), eq("failed"), eq(1), eq(1), contains("已保存"));
        verify(mapper, times(1)).saveAnalysis(anyMap());
        verify(transactions, times(1)).commit(any());
    }

    @Test void refreshReadsSavedResultsAndNeverCallsModel()
    {
        when(mapper.selectResultsByPosition(7L)).thenReturn(new ArrayList<>(List.of(new LinkedHashMap<>(Map.of("resultId", 11L)))));
        when(mapper.selectAnalysis(1L, 7L, null, 11L)).thenReturn(Map.of("report", JSON.toJSONString(analysis())));
        service.listResults(3L, 7L); service.listResults(3L, 7L);
        verifyNoInteractions(evaluator);
        verify(mapper, never()).saveAnalysis(anyMap());
        verify(mapper, never()).initTask(anyLong(), anyLong());
    }

    @Test void invalidReviewScoreCannotChangeCandidate()
    {
        when(mapper.selectOwnedCandidate(1L, 11L)).thenReturn(Map.of("talentId", 11L));
        assertThrows(ServiceException.class, () -> service.reviewResult(3L, 11L, true, Double.NaN, null, null));
        verify(mapper, never()).updateMatchedScore(anyLong(), any());
    }

    @Test void manualScoreSavesReportAndScoreWithoutChangingApplicationStatus()
    {
        when(mapper.selectOwnedCandidate(1L, 11L)).thenReturn(Map.of("talentId", 11L));
        when(mapper.selectApplicationResume(1L, 7L, 11L)).thenReturn(21L);
        when(mapper.countOwnedApplicationById(1L, 7L, 11L, 31L)).thenReturn(1);
        when(mapper.selectAnalysis(1L, 7L, 31L, 11L)).thenReturn(null);
        when(mapper.selectSnapshotByApp(31L)).thenReturn(Map.of("snapshotId", 21L, "contentHash", "hash-1"));

        Map<String, Object> reply = service.reviewResult(3L, 11L, null, 72.0, 7L, 31L);

        assertNull(reply.get("approved"));
        assertFalse(reply.containsKey("applicationStatus"));
        // 无 AI 分析时创建人工评分报告，并回写适配度评分
        verify(mapper).saveManualAnalysis(argThat(row -> "manual".equals(row.get("source"))
                && row.get("resultId").equals(11L) && row.get("resumeId").equals(21L)));
        verify(mapper).updateMatchedScore(11L, 72.0);
        verify(mapper).updateApplicationScore(eq(7L), eq(11L), anyDouble(), anyList());
        // 人工评分不触发状态机淘汰，也不推进候选人状态
        verifyNoInteractions(applicationStatusService);
        verifyNoInteractions(talStatusService);
    }

    @Test void lowManualScoreNeverAutoRejectsApplication()
    {
        when(mapper.selectOwnedCandidate(1L, 11L)).thenReturn(Map.of("talentId", 11L));
        when(mapper.selectApplicationResume(1L, 7L, 11L)).thenReturn(21L);
        when(mapper.countOwnedApplicationById(1L, 7L, 11L, 31L)).thenReturn(1);
        when(mapper.selectAnalysis(1L, 7L, 31L, 11L)).thenReturn(null);
        when(mapper.selectSnapshotByApp(31L)).thenReturn(Map.of("snapshotId", 21L, "contentHash", "hash-1"));

        Map<String, Object> reply = service.reviewResult(3L, 11L, null, 55.0, 7L, 31L);

        assertNull(reply.get("approved"));
        // 低分只保存评分，绝不自动终止投递
        verify(mapper).updateMatchedScore(11L, 55.0);
        verify(mapper).updateApplicationScore(eq(7L), eq(11L), anyDouble(), anyList());
        verifyNoInteractions(applicationStatusService);
        verifyNoInteractions(talStatusService);
    }

    @Test void reviewRequiresEitherConclusionOrManualScore()
    {
        when(mapper.selectOwnedCandidate(1L, 11L)).thenReturn(Map.of("talentId", 11L));
        when(mapper.countOwnedApplicationById(1L, 7L, 11L, 31L)).thenReturn(1);

        assertThrows(ServiceException.class, () -> service.reviewResult(3L, 11L, null, null, 7L, 31L));
        verify(mapper, never()).updateApplicationScore(anyLong(), anyLong(), any(), anyList());
        verify(mapper, never()).saveAnalysis(anyMap());
    }

    @Test void reviewRejectsApplicationOutsideCurrentCandidateOrCompany()
    {
        when(mapper.selectOwnedCandidate(1L, 11L)).thenReturn(Map.of("talentId", 11L));
        when(mapper.countOwnedApplicationById(1L, 7L, 11L, 31L)).thenReturn(0);

        assertThrows(ServiceException.class, () -> service.reviewResult(3L, 11L, null, 72.0, 7L, 31L));
        verify(mapper, never()).saveManualAnalysis(anyMap());
        verifyNoInteractions(applicationStatusService);
    }

    @Test void listResultsExposesManualScoreWhenAiAnalysisMissing()
    {
        when(mapper.selectResultsByPosition(7L)).thenReturn(new ArrayList<>(
                List.of(new LinkedHashMap<>(Map.of("resultId", 11L, "applicationId", 31L)))));
        when(mapper.selectAnalysis(1L, 7L, 31L, 11L)).thenReturn(null);
        when(mapper.selectManualAnalysis(1L, 7L, 31L, 11L)).thenReturn(Map.of(
                "report", JSON.toJSONString(Map.of("totalScore", 72.0, "source", "manual", "manual", true)),
                "generatedAt", "2026-12-02 10:00:00"));

        var row = service.listResults(3L, 7L).get(0);

        assertEquals(72.0, ((Number) row.get("totalScore")).doubleValue());
        assertEquals("manual", row.get("source"));
    }

    @Test void syncWritesBackOnlyApplicationsWithAiAnalysis()
    {
        when(mapper.selectPendingApplications(7L)).thenReturn(List.of(
                new LinkedHashMap<>(Map.of("applicationId", 31L, "talentId", 11L)),
                new LinkedHashMap<>(Map.of("applicationId", 32L, "talentId", 12L))));
        when(mapper.selectAnalysis(1L, 7L, 31L, 11L)).thenReturn(Map.of("report", JSON.toJSONString(analysis())));
        when(mapper.selectAnalysis(1L, 7L, 32L, 12L)).thenReturn(null);
        when(mapper.selectAnalyzedCandidates(1L, 7L)).thenReturn(List.of(
                Map.of("candidateId", 11L, "resumeVersion", "v1", "positionVersion", "p1")));

        Map<String, Object> reply = service.screenPendingApplications(3L, 7L);

        assertEquals(1, reply.get("writtenBackCount"));
        // 有 AI 分析的投递按真实评分回写适配度（仅评分，不改 app_status）
        verify(mapper, atLeastOnce()).updateApplicationMatchedScore(eq(31L), anyDouble());
        // 无 AI 分析结果（评估失败）的投递不回写，等待人工评分
        verify(mapper, never()).updateApplicationMatchedScore(eq(32L), any());
    }

    @Test void screenPendingApplicationsRequiresPosition()
    {
        assertThrows(ServiceException.class, () -> service.screenPendingApplications(3L, null));
        verify(mapper, never()).selectPendingApplications(anyLong());
        verifyNoInteractions(evaluator);
    }

    @Test void noPendingApplicationsCompletesWithoutTouchingApplications()
    {
        when(mapper.selectPendingApplications(7L)).thenReturn(List.of());

        Map<String, Object> result = service.screenPendingApplications(3L, 7L);

        assertEquals(7L, result.get("positionId"));
        assertEquals("completed", result.get("state"));
        assertTrue(String.valueOf(result.get("message")).contains("暂无待初筛"));
        verify(mapper, never()).updateApplicationMatchedScore(anyLong(), any());
        verify(mapper, never()).saveAnalysis(anyMap());
        verifyNoInteractions(evaluator);
    }
}
