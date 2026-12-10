package com.ruoyi.enterprise.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.enterprise.util.JobPassScoreSupport;

class JobStageDecisionServiceTest
{
    private final JobStageDecisionService service =
            new JobStageDecisionService(null, null, null, null, null);

    private List<Map<String, Object>> stages()
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        rows.add(stage(11L, "在线笔试（一）", 1, 1, 60));
        rows.add(stage(12L, "在线笔试（二）", 1, 2, 60));
        rows.add(stage(13L, "AI技术面试", 2, 3, 70));
        rows.add(stage(14L, "HR综合面试", 3, 4, 70));
        return rows;
    }

    private Map<String, Object> stage(Long id, String name, int type, int sort, int threshold)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("stageId", id);
        row.put("name", name);
        row.put("type", type);
        row.put("sortOrder", sort);
        row.put("passThreshold", threshold);
        return row;
    }

    @Test
    void progressUsesLatestScoreAsCurrentAndKeepsPerStageStatus()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        Map<Long, Double> exams = new LinkedHashMap<>();
        exams.put(11L, 88.0);
        exams.put(12L, 84.0);
        Map<Long, Double> interviews = new LinkedHashMap<>();
        interviews.put(13L, 89.0);

        Map<String, Object> progress = service.buildProgress(items, 1, 82.0, exams, interviews);
        assertEquals(89.0, ((Number) progress.get("currentScore")).doubleValue(), .001);
        assertEquals(70, ((Number) progress.get("currentPassScore")).intValue());
        assertEquals("PASSED", progress.get("currentStatus"));
        assertEquals(4, ((Number) progress.get("passedCount")).intValue());
        assertEquals(5, ((Number) progress.get("totalStages")).intValue());
        assertEquals(false, progress.get("eliminated"));
        assertEquals("HR综合面试", progress.get("currentStageName"));

        @SuppressWarnings("unchecked")
        List<Map<String, Object>> rows = (List<Map<String, Object>>) progress.get("rows");
        assertEquals("PASSED", rows.get(0).get("status"));
        assertEquals("PASSED", rows.get(1).get("status"));
        assertEquals("PASSED", rows.get(2).get("status"));
        assertEquals("PENDING", rows.get(4).get("status"));
    }

    @Test
    void anyFailedStageMarksCandidateEliminated()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        Map<Long, Double> exams = new LinkedHashMap<>();
        exams.put(11L, 45.0);
        Map<Long, Double> interviews = new LinkedHashMap<>();

        Map<String, Object> progress = service.buildProgress(items, 1, 82.0, exams, interviews);
        assertEquals(true, progress.get("eliminated"));
        assertEquals("在线笔试（一）", progress.get("eliminatedStage"));
        assertEquals("在线笔试（一）", progress.get("currentStageName"));
        assertEquals(45.0, ((Number) progress.get("currentScore")).doubleValue(), .001);
        assertEquals("FAILED", progress.get("currentStatus"));
    }

    @Test
    void notHiredStatusAloneStillShowsEliminated()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        Map<String, Object> progress = service.buildProgress(items,
                ApplicationStatus.NOT_HIRED.getCode(), 82.0, Map.of(), Map.of());
        assertTrue((Boolean) progress.get("eliminated"));
        assertEquals("招聘流程", progress.get("eliminatedStage"));
        assertEquals(1, ((Number) progress.get("passedCount")).intValue());
    }

    @Test
    void progressKeepsRawExamScoreAndPaperMax()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        Map<Long, Double> exams = new LinkedHashMap<>();
        exams.put(11L, 88.0);
        Map<Long, Double> rawScores = new LinkedHashMap<>();
        rawScores.put(11L, 44.0);
        Map<Long, Double> maxScores = new LinkedHashMap<>();
        maxScores.put(11L, 50.0);

        Map<String, Object> progress = service.buildProgress(items, 1, 82.0, exams, Map.of(),
                rawScores, maxScores);
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> rows = (List<Map<String, Object>>) progress.get("rows");
        assertEquals(88.0, ((Number) rows.get(1).get("score")).doubleValue(), .001);
        assertEquals(44.0, ((Number) rows.get(1).get("rawScore")).doubleValue(), .001);
        assertEquals(50.0, ((Number) rows.get(1).get("scoreMax")).doubleValue(), .001);
        assertEquals(82.0, ((Number) rows.get(0).get("rawScore")).doubleValue(), .001);
        assertEquals(100.0, ((Number) rows.get(0).get("scoreMax")).doubleValue(), .001);
    }
}
