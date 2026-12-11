package com.ruoyi.enterprise.util;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import com.ruoyi.common.exception.ServiceException;

class JobPassScoreSupportTest
{
    private List<Map<String, Object>> stages()
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        rows.add(stage(11L, "在线笔试（一）", 1, 1, 70));
        rows.add(stage(12L, "在线笔试（二）", 1, 2, 60));
        rows.add(stage(13L, "AI技术面试", 2, 3, 80));
        rows.add(stage(14L, "HR综合面试", 3, 4, null));
        return rows;
    }

    private Map<String, Object> stage(Long id, String name, int type, int sort, Integer threshold)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("stageId", id);
        row.put("name", name);
        row.put("type", type);
        row.put("sortOrder", sort);
        row.put("passThreshold", threshold);
        return row;
    }

    private List<Map<String, Object>> submitted(List<JobPassScoreSupport.Item> items, int ai, int pass)
    {
        List<Map<String, Object>> body = new ArrayList<>();
        for (JobPassScoreSupport.Item item : items)
        {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("key", item.key);
            row.put("passScore", JobPassScoreSupport.AI_KEY.equals(item.key) ? ai : pass);
            body.add(row);
        }
        return body;
    }

    @Test
    void defaultItemsUseAiThirtyAndEachStageOwnThreshold()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        assertEquals(5, items.size());
        assertEquals(30, JobPassScoreSupport.aiPassScore(items));
        assertEquals(70, JobPassScoreSupport.stagePassScore(items, 11L));
        assertEquals(60, JobPassScoreSupport.stagePassScore(items, 12L));
        assertEquals(80, JobPassScoreSupport.stagePassScore(items, 13L));
        assertEquals(60, JobPassScoreSupport.stagePassScore(items, 14L));
        assertEquals("exam", items.get(1).category);
        assertEquals("interview", items.get(3).category);
    }

    @Test
    void legacyWeightJsonIsIgnoredInsteadOfTreatedAsPassScores()
    {
        String legacy = "{\"ai\":30,\"stage:11\":10,\"stage:12\":10,\"stage:13\":20,\"stage:14\":30}";
        assertTrue(JobPassScoreSupport.parseStored(legacy).isEmpty());
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.resolveItems(stages(), legacy);
        assertEquals(70, JobPassScoreSupport.stagePassScore(items, 11L));
        assertEquals(30, JobPassScoreSupport.aiPassScore(items));
    }

    @Test
    void versionedPassScoresRoundTripAndNewStageFallsBackToThreshold()
    {
        List<JobPassScoreSupport.Item> defaults = JobPassScoreSupport.defaultItems(stages());
        List<JobPassScoreSupport.Item> saved = JobPassScoreSupport.applySubmittedPassScores(
                defaults, submitted(defaults, 35, 65));
        String json = JobPassScoreSupport.toJson(saved);
        assertTrue(json.contains("\"version\":2"));

        List<Map<String, Object>> changed = stages();
        changed.add(stage(15L, "终面", 3, 5, 75));
        List<JobPassScoreSupport.Item> resolved = JobPassScoreSupport.resolveItems(changed, json);
        assertEquals(35, JobPassScoreSupport.aiPassScore(resolved));
        assertEquals(65, JobPassScoreSupport.stagePassScore(resolved, 11L));
        assertEquals(75, JobPassScoreSupport.stagePassScore(resolved, 15L));
    }

    @Test
    void submittedPassScoresMustCoverEveryCurrentItemButNeedNotSumToHundred()
    {
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.defaultItems(stages());
        List<Map<String, Object>> body = submitted(items, 30, 30);
        List<JobPassScoreSupport.Item> applied = JobPassScoreSupport.applySubmittedPassScores(items, body);
        assertEquals(30, JobPassScoreSupport.aiPassScore(applied));
        assertEquals(30, JobPassScoreSupport.stagePassScore(applied, 13L));

        body.remove(body.size() - 1);
        assertThrows(ServiceException.class,
                () -> JobPassScoreSupport.applySubmittedPassScores(items, body));

        List<Map<String, Object>> tooHigh = submitted(items, 30, 101);
        assertThrows(ServiceException.class,
                () -> JobPassScoreSupport.applySubmittedPassScores(items, tooHigh));

        List<Map<String, Object>> zero = submitted(items, 0, 0);
        List<JobPassScoreSupport.Item> zeroApplied =
                JobPassScoreSupport.applySubmittedPassScores(items, zero);
        assertEquals(0, JobPassScoreSupport.aiPassScore(zeroApplied));
        assertEquals(0, JobPassScoreSupport.stagePassScore(zeroApplied, 13L));

        List<Map<String, Object>> tooLow = submitted(items, 30, -1);
        assertThrows(ServiceException.class,
                () -> JobPassScoreSupport.applySubmittedPassScores(items, tooLow));
    }

    @Test
    void scoreStagesIgnoreUnsupportedTypesAndKeepWorkflowOrder()
    {
        List<Map<String, Object>> rows = stages();
        rows.add(stage(16L, "资格审核", 9, 6, 60));
        List<Map<String, Object>> scoreStages = JobPassScoreSupport.scoreStages(rows);
        assertEquals(4, scoreStages.size());
        assertEquals(11L, ((Number) scoreStages.get(0).get("stageId")).longValue());
        assertEquals("stage:11", JobPassScoreSupport.stageKey(11L));
        assertNull(JobPassScoreSupport.categoryForType(9));
    }
}
