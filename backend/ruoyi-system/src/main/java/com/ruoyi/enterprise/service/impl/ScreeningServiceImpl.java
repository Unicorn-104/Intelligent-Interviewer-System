package com.ruoyi.enterprise.service.impl;

import java.io.InputStream;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Semaphore;
import java.util.concurrent.TimeUnit;
import jakarta.annotation.PreDestroy;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.enums.ApplicationEndReason;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ScreeningMapper;
import com.ruoyi.enterprise.service.ApplicationStatusService;
import com.ruoyi.enterprise.service.EnterpriseResumeStorage;
import com.ruoyi.enterprise.service.IScreeningService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.enterprise.service.JobStageDecisionService;
import com.ruoyi.enterprise.util.JobPassScoreSupport;
import com.ruoyi.enterprise.ai.completion.screening.ScreeningAiEvaluator;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.service.app.pdf.ResumePdfParser;

/** Real, evidence-based AI evaluation. Running tasks never hold a database transaction across HTTP calls. */
@Service
public class ScreeningServiceImpl implements IScreeningService
{
    private static final Logger log = LoggerFactory.getLogger(ScreeningServiceImpl.class);
    /** AI 初筛兼容通过线；实际判定使用岗位配置的 AI 通过分 */
    public static final double PASS_THRESHOLD = 60.0;

    @Autowired private ScreeningMapper screeningMapper;
    @Autowired private TalStatusService talStatusService;
    @Autowired private DashboardMapper dashboardMapper;
    @Autowired private ScreeningAiEvaluator evaluator;
    @Autowired private ResumePdfParser pdfParser;
    @Autowired private PlatformTransactionManager transactionManager;
    @Autowired private ApplicationStatusService applicationStatusService;
    @Autowired private ApplicationStatusMapper applicationStatusMapper;
    @Autowired private EnterpriseResumeStorage enterpriseStorage;
    @Autowired private JobStageDecisionService stageDecisionService;
    private final ExecutorService workers = Executors.newFixedThreadPool(2);
    private final Semaphore capacity = new Semaphore(2);

    @PreDestroy
    public void shutdown() { workers.shutdownNow(); }

    @Override
    public Map<String, Object> triggerScreening(Long userId, Long positionId, Integer topN)
    {
        Map<String, Object> task = triggerScreeningAsync(userId, positionId, topN);
        long deadline = System.nanoTime() + TimeUnit.MINUTES.toNanos(12);
        while (Boolean.TRUE.equals(task.get("processing")))
        {
            if (System.nanoTime() > deadline) throw new ServiceException("AI筛选仍在后台进行，请稍后读取结果，无需重复提交");
            try { Thread.sleep(200); }
            catch (InterruptedException error)
            {
                Thread.currentThread().interrupt();
                throw new ServiceException("请求已中断，筛选任务仍在后台进行，请稍后读取结果");
            }
            task = getTaskStatus(userId, positionId);
        }
        if ("failed".equals(task.get("state"))) throw new ServiceException(String.valueOf(task.get("error")));
        task = new LinkedHashMap<>(task);
        task.put("topN", topN == null ? 20 : topN);
        return task;
    }

    @Override
    public Map<String, Object> triggerScreeningAsync(Long userId, Long positionId, Integer topN)
    {
        return triggerScreeningAsync(userId, positionId, topN, false);
    }

    @Override
    public Map<String, Object> triggerScreeningAsync(Long userId, Long positionId, Integer topN, boolean fullAnalysis)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> job = requirePosition(companyId, positionId);
        if (topN != null && (topN < 1 || topN > 200)) throw new ServiceException("短名单人数须为1至200");
        // 待分析/已分析候选覆盖 app_status=0(已投递) 与 1(招聘中)；AI 只分析评分，不回写 app_status
        List<Map<String, Object>> candidates = screeningMapper.selectScreenableCandidates(positionId);
        if (candidates.isEmpty())
            return Map.of("taskId", positionId, "state", "completed", "processing", false,
                    "candidateCount", 0, "completedCount", 0, "skippedCount", 0,
                    "results", listResults(userId, positionId),
                    "message", "该岗位暂无待初筛的投递");
        Map<String, Object> current = screeningMapper.selectTaskStatus(companyId, positionId);
        // A processing task is shared; claimTask below recovers a stale lease.
        if (current != null && "processing".equals(current.get("state")))
        {
            Object updated = current.get("updatedAt");
            if (updated != null && java.time.LocalDateTime.parse(updated.toString(),
                    java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"))
                    .isAfter(java.time.LocalDateTime.now().minusMinutes(15))) return taskView(current);
        }
        int total = candidates.size();
        if (!fullAnalysis)
        {
            Map<Long, Map<String, Object>> analyzed = new java.util.HashMap<>();
            for (Map<String, Object> row : screeningMapper.selectAnalyzedCandidates(companyId, positionId))
                analyzed.put(Long.valueOf(row.get("candidateId").toString()), row);
            candidates = candidates.stream().filter(candidate ->
                    !analyzed.containsKey(Long.valueOf(candidate.get("talentId").toString()))).toList();
        }
        if (candidates.isEmpty())
            return Map.of("taskId", positionId, "state", "completed", "processing", false,
                    "candidateCount", 0, "completedCount", 0, "skippedCount", total,
                    "results", listResults(userId, positionId),
                    "message", "已优先读取数据库中的分析结果；没有待补充的新分析");
        final List<Map<String, Object>> pending = candidates;
        if (!capacity.tryAcquire())
        {
            if (current != null && "processing".equals(current.get("state"))) return taskView(current);
            throw new ServiceException("AI筛选任务繁忙，请稍后重试");
        }
        String runId = UUID.randomUUID().toString();
        boolean dispatched = false;
        try
        {
            job.put("requiredSkills", screeningMapper.selectPositionSkills(positionId));
            screeningMapper.initTask(companyId, positionId);
            if (screeningMapper.claimTask(companyId, positionId, runId, candidates.size()) == 0)
                return taskView(screeningMapper.selectTaskStatus(companyId, positionId));
            Map<String, Object> reply = taskView(screeningMapper.selectTaskStatus(companyId, positionId));
            reply.put("skippedCount", total - pending.size());
            reply.put("fullAnalysis", fullAnalysis);
            workers.execute(() -> runScreening(companyId, positionId, runId, job, pending, fullAnalysis));
            dispatched = true;
            return reply;
        }
        catch (RuntimeException error)
        {
            try { screeningMapper.updateTask(companyId, positionId, runId, "failed", 0, 0, "AI筛选任务启动失败，请稍后重试"); }
            catch (RuntimeException ignored) { }
            throw error;
        }
        finally { if (!dispatched) capacity.release(); }
    }

    private void runScreening(Long companyId, Long positionId, String runId, Map<String, Object> job,
            List<Map<String, Object>> candidates, boolean fullAnalysis)
    {
        int completed = 0;
        int scored = 0;
        try
        {
            // Each request contains exactly one resume snapshot; previous scores/ranks are never model input.
            for (Map<String, Object> candidate : candidates)
            {
                if (Thread.currentThread().isInterrupted()) throw new ServiceException("AI筛选任务已中断");
                long applicationId = Long.parseLong(candidate.get("applicationId").toString());
                Map<String, Object> analysis = evaluator.evaluate(job, List.of(resumeEvidence(candidate))).get(0);
                int nextCompleted = completed + 1;
                int nextScored = scored + (analysis.get("totalScore") == null ? 0 : 1);
                new TransactionTemplate(transactionManager).executeWithoutResult(status -> {
                    Map<String, Object> task = screeningMapper.lockTask(companyId, positionId);
                    if (task == null || !runId.equals(task.get("runId"))) throw new ServiceException("AI筛选任务已被更新");
                    Map<String, Object> currentJob = requirePosition(companyId, positionId);
                    if (!java.util.Objects.equals(job.get("positionVersion"), currentJob.get("positionVersion")))
                        throw new ServiceException("分析期间岗位发生变化，请重试；已完成结果已保留");
                    // 快照不可变：确认该投递快照仍存在且内容哈希未变，防止读取到被生命周期清理的对象
                    Map<String, Object> latestSnapshot = screeningMapper.selectSnapshotByApp(applicationId);
                    if (latestSnapshot == null
                            || !java.util.Objects.equals(candidate.get("snapshotId"), latestSnapshot.get("snapshotId"))
                            || !java.util.Objects.equals(candidate.get("contentHash"), latestSnapshot.get("contentHash")))
                        throw new ServiceException("分析期间投递快照不可用，请重试；已完成结果已保留");
                    // The run lease and task lock prevent concurrent writers to this company/job pair.
                    analysis.put("positionId", positionId);
                    analysis.put("positionTitle", job.get("title"));
                    analysis.put("applicationId", applicationId);
                    analysis.put("snapshotId", candidate.get("snapshotId"));
                    analysis.put("resumeId", candidate.get("resumeId"));
                    analysis.put("contentHash", candidate.get("contentHash"));
                    analysis.put("positionVersion", job.get("positionVersion"));
                    analysis.put("resumeVersion", candidate.get("snapshotAt"));
                    analysis.put("analysisMode", fullAnalysis ? "full" : "incremental");
                    Map<String, Object> row = new LinkedHashMap<>(analysis);
                    row.put("companyId", companyId);
                    row.put("resultId", candidate.get("talentId"));
                    row.put("applicationId", applicationId);
                    row.put("snapshotId", candidate.get("snapshotId"));
                    row.put("contentHash", candidate.get("contentHash"));
                    row.put("report", JSON.toJSONString(analysis));
                    screeningMapper.saveAnalysis(row);
                    // AI 初筛完成后回写适配度评分；投递推进/淘汰由阶段判定服务在事务提交后按岗位 AI 通过分执行
                    Double totalScore = asDouble(analysis.get("totalScore"));
                    if (totalScore != null)
                    {
                        screeningMapper.updateApplicationScore(positionId,
                                Long.parseLong(candidate.get("talentId").toString()), totalScore, List.of(0, 1));
                        applyAiDecisionAfterCommit(applicationId, positionId, totalScore);
                    }
                    // Result and progress commit together. No HTTP/model call inside this transaction.
                    String state = nextCompleted == candidates.size() ? "completed" : "processing";
                    if (screeningMapper.updateTask(companyId, positionId, runId, state,
                            nextCompleted, nextScored, null) == 0) throw new ServiceException("AI筛选任务已被更新");
                });
                completed = nextCompleted;
                scored = nextScored;
            }
        }
        catch (RuntimeException error)
        {
            String message = error instanceof ServiceException ? error.getMessage() : "AI筛选失败，请稍后重试";
            message += "；已完成的独立分析已保存，重试增量分析仅处理尚无结果的求职者";
            try { screeningMapper.updateTask(companyId, positionId, runId, "failed", completed, scored, message); }
            catch (RuntimeException ignored) { /* Never log resumes, credentials or database details. */ }
        }
        finally
        {
            // 任务结束（含失败）统一同步一次：回写已有 AI 分析分数，并按 AI 通过分推进或淘汰投递
            try { syncScreenedApplications(companyId, positionId); }
            catch (RuntimeException ignored) { /* 同步失败不影响已保存的分析结果 */ }
            capacity.release();
        }
    }

    private Map<String, Object> resumeEvidence(Map<String, Object> candidate)
    {
        Long id = Long.valueOf(candidate.get("talentId").toString());
        Long snapshotId = Long.valueOf(candidate.get("snapshotId").toString());
        Map<String, Object> evidence = new LinkedHashMap<>();
        evidence.put("candidateId", id);
        // 结构化证据全部来自该投递快照，不读 C-App 当前简历
        evidence.put("skills", screeningMapper.selectSnapshotSkills(snapshotId));
        evidence.put("education", screeningMapper.selectSnapshotEducation(snapshotId));
        evidence.put("workAndInternships", screeningMapper.selectSnapshotWork(snapshotId));
        evidence.put("projects", screeningMapper.selectSnapshotProject(snapshotId));
        List<String> warnings = new ArrayList<>();
        Object reference = candidate.get("fileReference");
        if (reference != null && !reference.toString().isBlank())
        {
            try
            {
                byte[] bytes;
                // 企业 PDF 经独立存储读取，权限由调用方保证，无需 userId
                try (InputStream input = enterpriseStorage.read(reference.toString()).getInputStream())
                {
                    bytes = input.readNBytes(10 * 1024 * 1024 + 1);
                }
                if (bytes.length > 10 * 1024 * 1024) throw new ServiceException("原始简历过大");
                String text = redact(pdfParser.parse(bytes).text());
                if (text.length() > 16000)
                {
                    text = text.substring(0, 16000);
                    warnings.add("原始简历较长，仅分析前16000字，未覆盖内容待人工核实");
                }
                evidence.put("originalResumeText", text);
            }
            catch (java.io.IOException | ServiceException error)
            {
                warnings.add("原始简历暂无法读取，本次仅依据结构化简历分析");
            }
        }
        else warnings.add("未提供原始简历，科研和荣誉仅从已保存经历中提取，未提供内容不评分");
        evidence.put("sourceWarnings", warnings);
        // Also sanitize free-form structured descriptions before sending them to the model.
        return sanitizeMap(evidence);
    }

    private static Map<String, Object> sanitizeMap(Map<String, Object> input)
    {
        Map<String, Object> result = new LinkedHashMap<>();
        input.forEach((key, value) -> result.put(key, sanitize(value)));
        return result;
    }

    private static Object sanitize(Object value)
    {
        if (value instanceof String text) return redact(text);
        if (value instanceof List<?> list) return list.stream().map(ScreeningServiceImpl::sanitize).toList();
        if (value instanceof Map<?, ?> map)
        {
            Map<String, Object> result = new LinkedHashMap<>();
            map.forEach((key, item) -> result.put(key.toString(), sanitize(item)));
            return result;
        }
        return value;
    }

    private static String redact(String text)
    {
        return text.replaceAll("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "[联系方式已隐藏]")
                .replaceAll("(?<![0-9])(?:\\+?86[- ]?)?1[3-9][0-9]{9}(?![0-9])", "[联系方式已隐藏]")
                .replaceAll("(?<![0-9])[1-9][0-9]{16}[0-9Xx](?![0-9])", "[身份信息已隐藏]")
                .replaceAll("(?m)^(?:姓名|性别|年龄|民族|婚育|籍贯|住址|身份证|联系电话|邮箱)[:：].*$", "[个人信息已隐藏]");
    }

    @Override
    public Map<String, Object> getTaskStatus(Long userId, Long taskId)
    {
        Long companyId = resolveCompanyId(userId);
        requirePosition(companyId, taskId);
        return taskView(screeningMapper.selectTaskStatus(companyId, taskId));
    }

    private Map<String, Object> taskView(Map<String, Object> task)
    {
        if (task == null) return Map.of("state", "idle", "processing", false);
        Map<String, Object> result = new LinkedHashMap<>(task);
        result.remove("runId");
        result.put("processing", "processing".equals(task.get("state")));
        return result;
    }

    @Override
    public Map<String, Object> screenPendingApplications(Long userId, Long positionId)
    {
        Long companyId = resolveCompanyId(userId);
        requirePosition(companyId, positionId);
        List<Map<String, Object>> applications = screeningMapper.selectPendingApplications(positionId);
        if (applications.isEmpty())
        {
            Map<String, Object> empty = new LinkedHashMap<>();
            empty.put("positionId", positionId);
            empty.put("state", "completed");
            empty.put("processing", false);
            empty.put("message", "该岗位暂无待初筛的投递");
            return empty;
        }
        // 已有 AI 分析结果的投递直接按真实评分回写（仅评分，不改 app_status），避免前台长期停留在待分析
        int writtenBack = syncScreenedApplications(companyId, positionId);
        Map<String, Object> task = new LinkedHashMap<>(triggerScreeningAsync(userId, positionId, 20));
        task.put("writtenBackCount", writtenBack);
        return task;
    }

    /** AI 分析提交后再按岗位通过分收口投递状态，避免状态流转失败回滚已保存的分析。 */
    private void applyAiDecisionAfterCommit(Long appId, Long positionId, Double score)
    {
        Runnable apply = () -> {
            try
            {
                stageDecisionService.applyAiResult(appId, positionId, score, null);
            }
            catch (RuntimeException error)
            {
                log.warn("AI初筛结果已保存，但投递状态收口失败，appId={}", appId, error);
            }
        };
        if (TransactionSynchronizationManager.isSynchronizationActive())
        {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization()
            {
                @Override
                public void afterCommit()
                {
                    apply.run();
                }
            });
        }
        else
        {
            apply.run();
        }
    }

    /** 按已有 AI 分析结果回写投递的适配度评分；只写 app_matched_score，绝不写 app_status。 */
    private int syncScreenedApplications(Long companyId, Long positionId)
    {
        int writtenBack = 0;
        for (Map<String, Object> application : screeningMapper.selectPendingApplications(positionId))
        {
            Long talId = Long.valueOf(String.valueOf(application.get("talentId")));
            Long appId = Long.valueOf(String.valueOf(application.get("applicationId")));
            Map<String, Object> analysis = readAnalysis(
                    screeningMapper.selectAnalysis(companyId, positionId, appId, talId));
            Double score = analysis == null ? null : asDouble(analysis.get("totalScore"));
            if (score == null)
            {
                continue;
            }
            screeningMapper.updateApplicationMatchedScore(
                    Long.valueOf(String.valueOf(application.get("applicationId"))), score);
            applyAiDecisionAfterCommit(appId, positionId, score);
            writtenBack++;
        }
        return writtenBack;
    }

    @Override
    public Map<String, Object> syncAllPendingApplications(Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        int synced = 0;
        int touchedPositions = 0;
        for (Long positionId : screeningMapper.selectPendingPositions(companyId))
        {
            int count = syncScreenedApplications(companyId, positionId);
            if (count > 0)
            {
                touchedPositions++;
            }
            synced += count;
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("syncedApplications", synced);
        result.put("positions", touchedPositions);
        result.put("message", synced == 0
                ? "暂无可用 AI 分析结果回写的待分析投递"
                : "已按 AI 分析结果回写 " + synced + " 条投递，并按 AI 通过分推进或淘汰");
        return result;
    }

    @Override
    public Map<String, Object> screenAllPendingPositions(Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        List<Long> positionIds = screeningMapper.selectPendingPositions(companyId);
        int queuedPositions = 0;
        int queuedCandidates = 0;
        int skippedPositions = 0;
        int busyPositions = 0;
        for (Long positionId : positionIds)
        {
            try
            {
                Map<String, Object> task = triggerScreeningAsync(userId, positionId, 20);
                // 仅本次真正派发的新任务计入排队；已在处理中的岗位与无新人选的岗位跳过
                if (!task.containsKey("fullAnalysis"))
                {
                    skippedPositions++;
                    if ("processing".equals(task.get("state"))) busyPositions++;
                    continue;
                }
                queuedPositions++;
                int candidateCount = asInt(task.get("candidateCount"));
                int skippedCount = asInt(task.get("skippedCount"));
                queuedCandidates += Math.max(0, candidateCount - skippedCount);
            }
            catch (RuntimeException error)
            {
                skippedPositions++;
                busyPositions++;
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("queuedPositions", queuedPositions);
        result.put("queuedCandidates", queuedCandidates);
        result.put("skippedPositions", skippedPositions);
        result.put("busyPositions", busyPositions);
        String message;
        if (queuedPositions == 0)
        {
            message = busyPositions > 0 ? "系统繁忙，部分岗位未能发起，请稍后重试" : "暂无需要发起 AI 初筛的岗位";
        }
        else
        {
            message = "已为 " + queuedPositions + " 个岗位发起 AI 初筛，共 " + queuedCandidates + " 位求职者";
            if (skippedPositions > 0)
                message += "；" + skippedPositions + " 个岗位跳过"
                        + (busyPositions > 0 ? "（系统繁忙 " + busyPositions + " 个）" : "");
        }
        result.put("message", message);
        return result;
    }

    @Override
    public List<Map<String, Object>> listTasks(Long userId, Integer pageNum, Integer pageSize)
    {
        Long companyId = resolveCompanyId(userId);
        PageUtils.startPage(pageNum, pageSize);
        try
        {
            return screeningMapper.selectTaskList(companyId);
        }
        finally
        {
            PageUtils.clearPage();
        }
    }

    @Override
    public List<Map<String, Object>> listResults(Long userId, Long taskId)
    {
        Long companyId = resolveCompanyId(userId);
        requirePosition(companyId, taskId);
        List<Map<String, Object>> candidates = screeningMapper.selectResultsByPosition(taskId);
        // 每阶段独立通过分：AI + 每次笔试/面试/实操各自判定，不再计算综合加权分
        List<JobPassScoreSupport.Item> scoreItems = stageDecisionService.items(taskId);
        List<Map<String, Object>> examStageRows = screeningMapper.selectStageExamScores(taskId);
        Map<Long, Map<Long, Double>> examStageScores = stageScoreIndex(examStageRows, "scoreRate");
        Map<Long, Map<Long, Double>> examRawScores = stageScoreIndex(examStageRows, "score");
        Map<Long, Map<Long, Double>> examMaxScores = stageScoreIndex(examStageRows, "paperScore");
        Map<Long, Map<Long, Double>> interviewStageScores =
                stageScoreIndex(screeningMapper.selectStageInterviewScores(taskId), "score");
        int aiPassScore = JobPassScoreSupport.aiPassScore(scoreItems);
        // 岗位必备技能整批只查一次，供逐行硬性条件比对
        List<String> requiredSkills = screeningMapper.selectPositionSkills(taskId);
        for (Map<String, Object> candidate : candidates)
        {
            Long id = Long.valueOf(candidate.get("resultId").toString());
            Long applicationId = candidate.get("applicationId") == null ? null
                    : Long.valueOf(candidate.get("applicationId").toString());
            // 当前投递快照（权威）：先取，用于技能口径与 AI 分析的 snapshot_id/content_hash 一致性校验
            Map<String, Object> brief = applicationId == null ? null
                    : screeningMapper.selectSnapshotByApp(applicationId);
            Long currentSnapshotId = brief == null || brief.get("snapshotId") == null ? null
                    : Long.valueOf(brief.get("snapshotId").toString());
            String currentContentHash = brief == null || brief.get("contentHash") == null ? null
                    : brief.get("contentHash").toString();
            Map<String, Object> analysis = readAnalysis(
                    screeningMapper.selectAnalysis(companyId, taskId, applicationId, id));
            // Old rule-based scores must never be presented as a completed AI evaluation.
            candidate.put("totalScore", null);
            for (String key : ScreeningAiEvaluator.WEIGHTS.keySet()) candidate.put(key, null);
            candidate.put("source", "not_analyzed");
            if (analysis != null)
            {
                // 一致性校验：分析绑定的 snapshot_id 与 content_hash 必须与当前投递快照匹配
                Long boundSnapshotId = analysis.get("snapshotId") == null ? null
                        : Long.valueOf(analysis.get("snapshotId").toString());
                Object boundContentHash = analysis.get("contentHash");
                boolean snapshotMatched = java.util.Objects.equals(currentSnapshotId, boundSnapshotId)
                        && java.util.Objects.equals(currentContentHash,
                                boundContentHash == null ? null : boundContentHash.toString());
                analysis.put("snapshotMatched", snapshotMatched);
                if (!snapshotMatched)
                {
                    // 分析属于历史版本：标注未核实，不冒充当前快照匹配结果
                    analysis.put("versionStatus", "UNVERIFIED");
                }
                candidate.putAll(analysis);
            }
            // AI 分单独留存：HR 人工评分只覆盖 totalScore，不篡改 AI 阶段原始分
            Double aiScore = analysis == null ? null : asDouble(analysis.get("totalScore"));
            candidate.put("aiScore", aiScore);
            // 笔试阶段展示系统笔试分数：统一换算为百分制用于圆环与排序，原始分与满分保留给报告
            Double examScore = asDouble(candidate.get("examScore"));
            Double examPaperScore = asDouble(candidate.get("examPaperScore"));
            Double examScoreRate = examScore != null && examPaperScore != null && examPaperScore > 0
                    ? Math.round(examScore / examPaperScore * 1000.0) / 10.0 : null;
            candidate.put("examScoreRate", examScoreRate);
            // HR 人工评分独立挂载，不覆盖 AI 六维字段，前端独立展示
            Map<String, Object> manual = readAnalysis(
                    screeningMapper.selectManualAnalysis(companyId, taskId, applicationId, id));
            if (manual != null) candidate.put("manualAnalysis", manual);
            // 仅人工评分的候选人：用人工总分回填，使其进入「已评分」而不是停留在待人工评分
            if (manual != null && candidate.get("totalScore") == null)
            {
                Double manualScore = asDouble(manual.get("totalScore"));
                if (manualScore != null)
                {
                    candidate.put("totalScore", manualScore);
                    candidate.put("source", "manual");
                    candidate.put("manual", true);
                }
            }
            Integer applicationStatus = candidate.get("applicationStatus") == null ? null
                    : Integer.valueOf(candidate.get("applicationStatus").toString());
            Map<String, Object> progress = stageDecisionService.buildProgress(scoreItems,
                    applicationStatus, aiScore,
                    examStageScores.getOrDefault(id, Map.of()),
                    interviewStageScores.getOrDefault(id, Map.of()),
                    examRawScores.getOrDefault(id, Map.of()),
                    examMaxScores.getOrDefault(id, Map.of()));
            candidate.put("scoreProgress", progress);
            candidate.put("currentScore", progress.get("currentScore"));
            candidate.put("currentPassScore", progress.get("currentPassScore"));
            candidate.put("currentStageStatus", progress.get("currentStatus"));
            candidate.put("suggestedStageName", progress.get("currentStageName"));
            candidate.put("eliminated", progress.get("eliminated"));
            candidate.put("eliminatedStage", progress.get("eliminatedStage"));
            candidate.put("scoreSummary", progress.get("categories"));
            candidate.put("scoreBreakdown", progress.get("rows"));
            candidate.put("finalScore", progress.get("currentScore"));
            // 硬过滤技能口径改为该投递快照技能，不再读 t_tal 当前简历
            List<String> snapshotSkills = List.of();
            if (currentSnapshotId != null)
            {
                snapshotSkills = screeningMapper.selectSnapshotSkills(currentSnapshotId);
            }
            List<String> missingSkills = missingSkills(requiredSkills, snapshotSkills);
            candidate.put("threshold", aiPassScore);
            candidate.put("passed", aiScore != null && aiScore >= aiPassScore);
            candidate.put("requiredSkills", requiredSkills);
            candidate.put("missingSkills", missingSkills);
            candidate.put("hardFilterPassed", requiredSkills.isEmpty() || missingSkills.size() < requiredSkills.size());
        }
        candidates.sort((left, right) -> {
            boolean leftEliminated = Boolean.TRUE.equals(left.get("eliminated"));
            boolean rightEliminated = Boolean.TRUE.equals(right.get("eliminated"));
            if (leftEliminated != rightEliminated) return leftEliminated ? 1 : -1;
            double leftScore = left.get("currentScore") instanceof Number n ? n.doubleValue() : -1.0;
            double rightScore = right.get("currentScore") instanceof Number n ? n.doubleValue() : -1.0;
            return Double.compare(rightScore, leftScore);
        });
        return candidates;
    }

    /** 将按候选人+阶段查询的成绩行压成 candidateId -> stageId -> 百分制得分。 */
    private Map<Long, Map<Long, Double>> stageScoreIndex(List<Map<String, Object>> rows, String field)
    {
        Map<Long, Map<Long, Double>> result = new LinkedHashMap<>();
        if (rows == null) return result;
        for (Map<String, Object> row : rows)
        {
            if (row == null || row.get("candidateId") == null || row.get("stageId") == null) continue;
            Double score = asDouble(row.get(field));
            if (score == null) continue;
            result.computeIfAbsent(Long.valueOf(row.get("candidateId").toString()), key -> new LinkedHashMap<>())
                    .put(Long.valueOf(row.get("stageId").toString()), score);
        }
        return result;
    }

    /** 必备技能中未被候选人技能覆盖的部分（忽略大小写与首尾空白） */
    private List<String> missingSkills(List<String> requiredSkills, List<String> candidateSkills)
    {
        List<String> missing = new ArrayList<>();
        if (requiredSkills.isEmpty()) return missing;
        List<String> owned = new ArrayList<>();
        if (candidateSkills != null)
        {
            for (String skill : candidateSkills)
            {
                if (skill != null) owned.add(skill.trim().toLowerCase());
            }
        }
        for (String required : requiredSkills)
        {
            if (required != null && !owned.contains(required.trim().toLowerCase())) missing.add(required);
        }
        return missing;
    }

    @Override
    public List<Map<String, Object>> listShortlist(Long userId, Long taskId, Integer topN)
    {
        if (topN != null && (topN < 1 || topN > 200)) throw new ServiceException("短名单人数须为1至200");
        List<Map<String, Object>> results = listResults(userId, taskId);
        results.removeIf(row -> row.get("totalScore") == null);
        return results.subList(0, topN == null ? results.size() : Math.min(topN, results.size()));
    }

    @Override
    public Map<String, Object> getReport(Long userId, Long resultId)
    {
        Long companyId = resolveCompanyId(userId);
        requireCandidate(companyId, resultId);
        Map<String, Object> report = readAnalysis(screeningMapper.selectLatestAnalysis(companyId, resultId));
        if (report == null) throw new ServiceException("该候选人暂无 AI 推荐报告（请先在岗位中运行AI辅助筛选）");
        // 无岗位上下文：明确标注为当前人才库分析，不冒充某条历史投递的快照分析
        report.put("analysisScope", "current_talent_pool");
        report.put("analysisScopeLabel", "当前人才库分析");
        return report;
    }

    private Map<String, Object> readAnalysis(Map<String, Object> row)
    {
        if (row == null || row.get("report") == null) return null;
        Map<String, Object> report = JSON.parseObject(row.get("report").toString());
        // 只认 AI 真实评估（llm）与 HR 人工评分（manual），历史规则分不作为有效结果
        if (!"llm".equals(report.get("source")) && !"manual".equals(report.get("source"))) return null;
        // Normalize cached pre-zero-policy reports without invoking the provider or writing on GET.
        // Retain original evidence and distinguish missing material from a model-backed zero.
        if (report.get("dimensions") instanceof Map<?, ?> storedDimensions)
        {
            double weighted = 0;
            Map<String, Object> normalized = new LinkedHashMap<>();
            for (Map.Entry<String, Integer> entry : ScreeningAiEvaluator.WEIGHTS.entrySet())
            {
                Object raw = storedDimensions.get(entry.getKey());
                Map<String, Object> dimension = new LinkedHashMap<>();
                if (raw instanceof Map<?, ?> values)
                    values.forEach((key, value) -> dimension.put(key.toString(), value));
                Object rawScore = dimension.get("score");
                double score = rawScore instanceof Number n && Double.isFinite(n.doubleValue())
                        ? n.doubleValue() : 0.0;
                dimension.put("score", score);
                dimension.put("weight", entry.getValue());
                if (rawScore == null) dimension.put("evidence", List.of());
                normalized.put(entry.getKey(), dimension);
                report.put(entry.getKey(), score);
                weighted += score * entry.getValue();
            }
            report.put("dimensions", normalized);
            report.put("totalScore", Math.round(weighted / 100.0 * 10.0) / 10.0);
            report.put("scoringPolicy", "missing-zero-v1");
        }
        // HR 复核调整过的分数优先展示，其余评分逻辑保持不变
        Double adjusted = asDouble(report.get("adjustedTotalScore"));
        if (adjusted != null) report.put("totalScore", adjusted);
        report.putIfAbsent("adjustedTotalScore", adjusted);
        report.putIfAbsent("hrAdjusted", adjusted != null);
        // 透传该条分析绑定的快照/哈希/版本状态，供读取侧与当前投递快照做一致性校验
        report.put("snapshotId", row.get("snapshotId"));
        report.put("contentHash", row.get("contentHash"));
        report.put("versionStatus", row.get("versionStatus"));
        report.put("generatedAt", row.get("generatedAt"));
        report.put("content", report.get("recommendation"));
        List<String> points = new ArrayList<>();
        Object dimensions = report.get("dimensions");
        if (dimensions instanceof Map<?, ?> map)
        {
            for (Object dimension : map.values())
                if (dimension instanceof Map<?, ?> data && data.get("score") != null && data.get("evidence") instanceof List<?> quotes)
                    for (Object quote : quotes) points.add(quote.toString());
        }
        report.put("matchPoints", points.stream().distinct().toList());
        return report;
    }

    @Override
    public Map<String, Object> getGreeting(Long userId, Long resultId)
    {
        Long companyId = resolveCompanyId(userId);
        requireCandidate(companyId, resultId);
        Map<String, Object> record = screeningMapper.selectGreetingByCandidate(companyId, resultId);
        if (record == null) throw new ServiceException("该候选人暂无个性化招呼语（Top 3 才自动生成）");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("content", record.get("content"));
        result.put("status", record.get("status"));
        result.put("sentAt", record.get("sentAt"));
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> reviewResult(Long userId, Long resultId, Boolean approved, Double adjustScore,
            Long positionId, Long applicationId)
    {
        Long companyId = resolveCompanyId(userId);
        requireCandidate(companyId, resultId);
        // approved 为空且未填分数时无从判断；只填分数表示 HR 对未完成 AI 评估的候选人进行人工评分
        if (approved == null && adjustScore == null) throw new ServiceException("请选择复核结论或填写人工评分");
        if (adjustScore != null && (!Double.isFinite(adjustScore) || adjustScore < 0 || adjustScore > 100))
            throw new ServiceException("调整评分须为0至100");
        if (positionId != null)
        {
            requirePosition(companyId, positionId);
            // 岗位上下文必须由调用方明确传入当前投递ID，禁止用 LIMIT 1 无 ORDER BY 反查猜测
            if (applicationId == null || applicationId <= 0)
                throw new ServiceException("缺少当前投递ID，无法复核");
            // 投递ID必须精确属于该企业、该岗位、该候选人，防止跨投递/跨企业终止或写错分析
            if (screeningMapper.countOwnedApplicationById(companyId, positionId, resultId, applicationId) == 0)
                throw new ServiceException("该投递不属于当前岗位或候选人，无法复核");
        }
        if (approved == null && positionId == null) throw new ServiceException("人工评分须指定岗位");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("resultId", resultId);
        result.put("approved", approved);
        Double currentScore = null;
        if (adjustScore != null)
        {
            double rounded = Math.round(adjustScore * 10.0) / 10.0;
            screeningMapper.updateMatchedScore(resultId, rounded);
            result.put("adjustScore", rounded);
            currentScore = rounded;
            // HR 调整后的分数写回 AI 分析报告，列表与报告统一按调整后总分展示
            if (positionId != null)
            {
                writeAdjustedReport(companyId, positionId, resultId, applicationId, rounded);
                // 同步投递记录的匹配度，人才库/投递列表与报告展示同一分数
                screeningMapper.updateApplicationScore(positionId, resultId, rounded, List.of(0, 1));
            }
        }
        else if (positionId != null)
        {
            // 只读分支：直接用调用方传入的当前投递ID，不再反查
            Map<String, Object> analysis = readAnalysis(
                    screeningMapper.selectAnalysis(companyId, positionId, applicationId, resultId));
            currentScore = analysis == null ? null : asDouble(analysis.get("totalScore"));
        }
        if (approved == null)
        {
            // 仅人工评分：只写适配度评分与 AI 分析报告，不写 app_status；
            // 是否通过/淘汰由 HR 通过/驳回决策触发，绝不按分数阈值自动改投递状态
            result.put("message", "已保存人工评分 " + currentScore + " 分；投递状态保持不变，可在列表中继续通过或驳回");
            return result;
        }
        if (Boolean.TRUE.equals(approved))
        {
            // HR 复核通过：不改 app_status（仅作参考）；约面/笔试等后续环节经状态机推进，已录用/未录用不可回退
            if (!talStatusService.change(resultId, TalStatusService.TAL_SCREENED, List.of(0, 1), positionId,
                    null, "HR复核通过", userId))
                throw new ServiceException("候选人已淘汰或已录用，状态不可回退");
            result.put("message", positionId == null
                    ? "已确认通过，候选人状态推进为待面试，等待流入面试邀约"
                    : "已确认通过，投递状态保持不变（仅作参考），候选人状态推进为待面试，等待流入面试邀约");
        }
        else
        {
            // HR 驳回：唯一合法淘汰路径是经状态机 terminate → 未录用(5)，由状态机写日志与流程实例收尾
            if (positionId != null)
            {
                // applicationId 已在方法入口校验非空，直接按当前投递终止，不再反查
                applicationStatusService.terminate(applicationId, ApplicationEndReason.HR_REJECTED, userId,
                        ApplicationStatusService.SOURCE_HR, "HR 初筛复核驳回");
                result.put("applicationId", applicationId);
            }
            // tal_status 由 TalStatusService 独立维护，调用方式不变
            if (!talStatusService.change(resultId, TalStatusService.TAL_REJECTED, List.of(0, 1), positionId,
                    4, "初筛未通过", userId))
                throw new ServiceException("候选人已淘汰或已录用，状态不可变更");
            result.put("message", positionId == null
                    ? "已驳回，候选人状态更新为已淘汰并归档人才库"
                    : "已驳回，该岗位投递经状态机终止为未录用（HR 主动淘汰），候选人状态更新为已淘汰并归档人才库");
        }
        return result;
    }

    /** HR 人工评分独立追加（source=manual），不覆盖 AI 六维；绑定该岗位投递快照。 */
    private void writeAdjustedReport(Long companyId, Long positionId, Long talId, Long applicationId, double score)
    {
        // applicationId 由调用方明确传入，不再 selectAppId 反查
        Long snapshotId = null;
        String contentHash = null;
        if (applicationId != null)
        {
            Map<String, Object> brief = screeningMapper.selectSnapshotByApp(applicationId);
            if (brief != null)
            {
                snapshotId = Long.valueOf(brief.get("snapshotId").toString());
                contentHash = brief.get("contentHash") == null ? null : brief.get("contentHash").toString();
            }
        }
        Map<String, Object> manual = new LinkedHashMap<>();
        manual.put("source", "manual");
        manual.put("manual", true);
        manual.put("totalScore", score);
        manual.put("adjustedTotalScore", score);
        manual.put("hrAdjusted", true);
        manual.put("generatedAt", java.time.LocalDateTime.now().format(
                java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")));
        manual.put("recommendation", "该候选人未完成 AI 评估，当前分数由 HR 人工评分录入");
        manual.put("companyId", companyId);
        manual.put("positionId", positionId);
        manual.put("resultId", talId);
        manual.put("applicationId", applicationId);
        manual.put("snapshotId", snapshotId);
        manual.put("contentHash", contentHash);
        manual.put("versionStatus", null);
        manual.put("resumeId", screeningMapper.selectApplicationResume(companyId, positionId, talId));
        manual.put("report", JSON.toJSONString(manual));
        screeningMapper.saveManualAnalysis(manual);
    }

    private Map<String, Object> requirePosition(Long companyId, Long positionId)
    {
        if (positionId == null || positionId <= 0) throw new ServiceException("岗位ID不能为空");
        Map<String, Object> job = screeningMapper.selectPosition(companyId, positionId);
        if (job == null) throw new ServiceException("岗位不存在或无权访问");
        return new LinkedHashMap<>(job);
    }

    private void requireCandidate(Long companyId, Long resultId)
    {
        if (resultId == null || screeningMapper.selectOwnedCandidate(companyId, resultId) == null)
            throw new ServiceException("候选人不存在或无权访问");
    }

    /** 数值型字段兼容 Number 与数字字符串，非法值返回 null。 */
    private Double asDouble(Object value)
    {
        if (value instanceof Number number) return Double.isFinite(number.doubleValue()) ? number.doubleValue() : null;
        if (value == null) return null;
        try { return Double.valueOf(value.toString().trim()); }
        catch (NumberFormatException error) { return null; }
    }

    private int asInt(Object value)
    {
        if (value instanceof Number number) return number.intValue();
        if (value == null) return 0;
        try { return Integer.parseInt(value.toString().trim()); }
        catch (NumberFormatException error) { return 0; }
    }

    private Long resolveCompanyId(Long userId)
    {
        // This is a scalar authorization lookup with its own LIMIT 1, never a paginated query.
        // Discard stale thread-local pagination before it can append another LIMIT.
        PageUtils.clearPage();
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null) throw new ServiceException("当前账号未绑定企业");
        return companyId;
    }
}
