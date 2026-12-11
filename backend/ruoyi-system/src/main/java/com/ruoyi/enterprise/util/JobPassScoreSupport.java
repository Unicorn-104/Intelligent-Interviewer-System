package com.ruoyi.enterprise.util;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;

/**
 * 岗位阶段通过分：AI 初筛 + 招聘流程中的每个可评分阶段。
 *
 * <p>每个阶段独立按百分制判定，达到通过分进入下一阶段，未达到自动淘汰；
 * 各项互不加权，因此不要求合计 100。两次笔试、两次面试会各占一行。</p>
 *
 * <p>历史综合分权重 JSON 没有 {@code version=2} 标记，读取时按未配置处理，
 * 改用阶段自身的通过阈值，避免把旧权重 10、20 误当通过分。</p>
 *
 * @author tqy
 */
public final class JobPassScoreSupport
{
    public static final String AI_KEY = "ai";
    public static final String VERSION_KEY = "version";
    public static final int CURRENT_VERSION = 2;
    public static final int DEFAULT_AI_PASS = 30;
    public static final int DEFAULT_STAGE_PASS = 60;
    public static final int MAX_SCORE = 100;

    private JobPassScoreSupport()
    {
    }

    /** 一个可配置项：AI 初筛或某个流程阶段。 */
    public static final class Item
    {
        public final String key;
        public final Long stageId;
        public final String name;
        public final String category;
        public final int type;
        public final int passScore;

        public Item(String key, Long stageId, String name, String category, int type, int passScore)
        {
            this.key = key;
            this.stageId = stageId;
            this.name = name;
            this.category = category;
            this.type = type;
            this.passScore = passScore;
        }

        public Item withPassScore(int nextPassScore)
        {
            return new Item(key, stageId, name, category, type, nextPassScore);
        }

        public Map<String, Object> toMap()
        {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("key", key);
            row.put("stageId", stageId);
            row.put("name", name);
            row.put("category", category);
            row.put("categoryLabel", categoryLabel(category));
            row.put("type", type);
            row.put("passScore", passScore);
            row.put("maxScore", MAX_SCORE);
            return row;
        }
    }

    public static String stageKey(Long stageId)
    {
        return "stage:" + stageId;
    }

    public static String categoryForType(Object type)
    {
        Integer value = intValue(type);
        if (value == null) return null;
        return switch (value)
        {
            case 1 -> "exam";
            case 2, 3 -> "interview";
            case 4 -> "practice";
            default -> null;
        };
    }

    public static String categoryLabel(String category)
    {
        return switch (category == null ? "" : category)
        {
            case "ai" -> "AI评分";
            case "exam" -> "笔试";
            case "interview" -> "面试";
            case "practice" -> "实操";
            default -> "其他";
        };
    }

    public static int categoryOrder(String category)
    {
        return switch (category == null ? "" : category)
        {
            case "ai" -> 0;
            case "exam" -> 1;
            case "interview" -> 2;
            case "practice" -> 3;
            default -> 4;
        };
    }

    /**
     * 根据当前流程和已保存配置生成通过分项。
     * 已保存项保留原通过分；新增阶段使用阶段自身阈值；删除阶段直接移除。
     */
    public static List<Item> resolveItems(List<Map<String, Object>> stages, String storedJson)
    {
        List<Item> baseline = defaultItems(stages);
        Map<String, Integer> stored = parseStored(storedJson);
        if (stored.isEmpty()) return baseline;
        List<Item> resolved = new ArrayList<>();
        for (Item item : baseline)
        {
            Integer saved = stored.get(item.key);
            resolved.add(item.withPassScore(saved == null ? item.passScore : saved));
        }
        return resolved;
    }

    /** 新建岗位或从未配置时：AI 初筛 30 分，流程阶段沿用自身阈值。 */
    public static List<Item> defaultItems(List<Map<String, Object>> stages)
    {
        List<Item> items = new ArrayList<>();
        items.add(new Item(AI_KEY, null, "AI初筛", "ai", 0, DEFAULT_AI_PASS));
        for (Map<String, Object> stage : scoreStages(stages))
        {
            Long stageId = longValue(stage.get("stageId"));
            String category = categoryForType(stage.get("type"));
            items.add(new Item(stageKey(stageId), stageId,
                    text(stage.get("name"), "未命名阶段"), category,
                    intValue(stage.get("type")) == null ? 0 : intValue(stage.get("type")),
                    defaultStagePass(stage)));
        }
        return items;
    }

    /** 当前流程中允许打分的阶段，按流程顺序。 */
    public static List<Map<String, Object>> scoreStages(List<Map<String, Object>> stages)
    {
        List<Map<String, Object>> result = new ArrayList<>();
        if (stages == null) return result;
        for (Map<String, Object> stage : stages)
        {
            if (stage == null) continue;
            String category = categoryForType(stage.get("type"));
            Long stageId = longValue(stage.get("stageId"));
            if (category != null && stageId != null) result.add(stage);
        }
        result.sort(Comparator.comparingInt(row -> {
            Integer sort = intValue(row.get("sortOrder"));
            return sort == null ? Integer.MAX_VALUE : sort;
        }));
        return result;
    }

    /** 读取新版本通过分配置；旧权重 JSON 无版本标记，按未配置处理。 */
    public static Map<String, Integer> parseStored(String storedJson)
    {
        Map<String, Integer> result = new LinkedHashMap<>();
        if (storedJson == null || storedJson.isBlank()) return result;
        try
        {
            Map<String, Object> parsed = JSON.parseObject(storedJson);
            if (parsed == null || !Integer.valueOf(CURRENT_VERSION).equals(intValue(parsed.get(VERSION_KEY))))
                return result;
            for (Map.Entry<String, Object> entry : parsed.entrySet())
            {
                if (VERSION_KEY.equals(entry.getKey())) continue;
                Integer pass = intValue(entry.getValue());
                if (pass != null && pass >= 0 && pass <= MAX_SCORE)
                {
                    result.put(entry.getKey(), pass);
                }
            }
        }
        catch (RuntimeException ignored)
        {
            // 历史坏数据按未配置处理，不阻断候选人列表。
        }
        return result;
    }

    public static String toJson(List<Item> items)
    {
        Map<String, Object> values = new LinkedHashMap<>();
        values.put(VERSION_KEY, CURRENT_VERSION);
        for (Item item : items) values.put(item.key, item.passScore);
        return JSON.toJSONString(values);
    }

    /**
     * 校验前端提交的通过比例：必须覆盖当前全部评分项，每项 0-100 整数，不要求合计 100。
     */
    public static List<Item> applySubmittedPassScores(List<Item> current, List<?> submitted)
    {
        if (submitted == null || submitted.isEmpty())
        {
            throw new ServiceException("请至少保留一个评分阶段");
        }
        Map<String, Item> expected = new LinkedHashMap<>();
        for (Item item : current) expected.put(item.key, item);
        Map<String, Integer> values = new LinkedHashMap<>();
        for (Object raw : submitted)
        {
            if (!(raw instanceof Map<?, ?> row))
            {
                throw new ServiceException("通过比例项格式不正确");
            }
            String key = row.get("key") == null ? "" : String.valueOf(row.get("key"));
            if (!expected.containsKey(key))
            {
                throw new ServiceException("通过比例项与当前招聘流程不一致，请刷新后重试");
            }
            if (values.containsKey(key))
            {
                throw new ServiceException("同一评分阶段不能重复配置通过比例");
            }
            Integer pass = intValue(row.get("passScore") != null ? row.get("passScore") : row.get("weight"));
            if (pass == null || pass < 0 || pass > MAX_SCORE)
            {
                throw new ServiceException("每项通过比例须为0-100的整数");
            }
            values.put(key, pass);
        }
        if (values.size() != expected.size())
        {
            throw new ServiceException("请为当前招聘流程的每个评分阶段设置通过分");
        }
        List<Item> result = new ArrayList<>();
        for (Item item : current) result.add(item.withPassScore(values.get(item.key)));
        return result;
    }

    public static int aiPassScore(List<Item> items)
    {
        for (Item item : items)
        {
            if (AI_KEY.equals(item.key)) return item.passScore;
        }
        return DEFAULT_AI_PASS;
    }

    /** 指定流程阶段的通过分；流程中不存在该阶段时返回 null。 */
    public static Integer stagePassScore(List<Item> items, Long stageId)
    {
        if (stageId == null) return null;
        String key = stageKey(stageId);
        for (Item item : items)
        {
            if (key.equals(item.key)) return item.passScore;
        }
        return null;
    }

    private static int defaultStagePass(Map<String, Object> stage)
    {
        Integer threshold = intValue(stage.get("passThreshold"));
        return threshold != null && threshold >= 0 && threshold <= MAX_SCORE
                ? threshold : DEFAULT_STAGE_PASS;
    }

    private static Integer intValue(Object raw)
    {
        if (raw == null) return null;
        if (raw instanceof Number number) return number.intValue();
        try
        {
            return Integer.valueOf(String.valueOf(raw).trim());
        }
        catch (NumberFormatException ignored)
        {
            return null;
        }
    }

    private static Long longValue(Object raw)
    {
        if (raw == null) return null;
        if (raw instanceof Number number) return number.longValue();
        try
        {
            return Long.valueOf(String.valueOf(raw).trim());
        }
        catch (NumberFormatException ignored)
        {
            return null;
        }
    }

    private static String text(Object raw, String fallback)
    {
        String value = raw == null ? "" : String.valueOf(raw).trim();
        return value.isEmpty() ? fallback : value;
    }
}
