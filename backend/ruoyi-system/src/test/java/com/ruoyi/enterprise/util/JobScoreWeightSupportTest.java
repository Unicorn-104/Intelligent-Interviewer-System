package com.ruoyi.enterprise.util;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class JobScoreWeightSupportTest
{
    private List<Map<String, Object>> stages()
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        rows.add(stage(11L, "在线笔试（一）", 1, 1));
        rows.add(stage(12L, "在线笔试（二）", 1, 2));
        rows.add(stage(13L, "AI技术面试", 2, 3));
        rows.add(stage(14L, "HR综合面试", 3, 4));
        return rows;
    }

    private Map<String, Object> stage(Long id, String name, int type, int sort)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("stageId", id);
        row.put("name", name);
        row.put("type", type);
        row.put("sortOrder", sort);
        return row;
    }

    @Test
    void resolvesPerStageWeightsAndCalculatesPartialComposite()
    {
        String json = "{\"ai\":30,\"stage:11\":10,\"stage:12\":10,\"stage:13\":20,\"stage:14\":30}";
        List<JobScoreWeightSupport.Item> items = JobScoreWeightSupport.resolveItems(stages(), json);
        assertEquals(5, items.size());
        assertEquals(100, JobScoreWeightSupport.totalWeight(items));

        Map<String, Double> scores = new LinkedHashMap<>();
        scores.put("ai", 82.0);
        scores.put("stage:11", 88.0);
        scores.put("stage:12", 84.0);
        scores.put("stage:13", 89.0);
        Map<String, Object> result = JobCompositeScoreCalculator.calculate(items, scores);
        assertEquals(85.1, ((Number) result.get("finalScore")).doubleValue(), .001);
        assertEquals(4, result.get("scoreCompletedParts"));
        assertEquals(5, result.get("scoreTotalParts"));
        assertEquals(70.0, ((Number) result.get("completedWeight")).doubleValue(), .001);
        assertEquals(59.6, ((Number) result.get("weightedScore")).doubleValue(), .001);

        @SuppressWarnings("unchecked")
        List<Map<String, Object>> summary = (List<Map<String, Object>>) result.get("scoreSummary");
        assertEquals(3, summary.size());
        assertEquals(86.0, ((Number) summary.get(1).get("score")).doubleValue(), .001);
        assertEquals(1, summary.get(2).get("completed"));
        assertEquals(2, summary.get(2).get("total"));
    }

    @Test
    void addingStageKeepsTotalAtOneHundredAndUsesAverageForNewStage()
    {
        String json = "{\"ai\":30,\"stage:11\":20,\"stage:12\":20,\"stage:13\":30}";
        List<Map<String, Object>> rows = stages();
        List<JobScoreWeightSupport.Item> items = JobScoreWeightSupport.resolveItems(rows, json);
        assertEquals(5, items.size());
        assertEquals(100, JobScoreWeightSupport.totalWeight(items));
        assertNotNull(items.get(4).weight);
    }

    @Test
    void submittedWeightsMustCoverEveryCurrentStageAndSumToHundred()
    {
        List<JobScoreWeightSupport.Item> items = JobScoreWeightSupport.defaultItems(stages());
        List<Map<String, Object>> body = new ArrayList<>();
        for (JobScoreWeightSupport.Item item : items)
        {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("key", item.key);
            row.put("weight", item.key.equals("ai") ? 28 : 18);
            body.add(row);
        }
        List<JobScoreWeightSupport.Item> applied = JobScoreWeightSupport.applySubmittedWeights(items, body);
        assertEquals(100, JobScoreWeightSupport.totalWeight(applied));
    }
}
