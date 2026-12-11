package com.ruoyi.enterprise.util;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;

/**
 * 岗位综合分权重：AI 初筛 + 招聘流程中的每个可评分阶段。
 *
 * <p>权重按真实阶段保存，因此两次笔试、两次面试会各占一行；流程增减阶段时，
 * 缺失阶段按已有阶段均值补位后整体归一，避免历史配置出现总分不等于 100。</p>
 */
public final class JobScoreWeightSupport
{
    public static final String AI_KEY = "ai";
    public static final int DEFAULT_AI_WEIGHT = 30;

    private JobScoreWeightSupport()
    {
    }

    /** 一个可配置的评分项：AI 初筛或某个流程阶段。 */
    public static final class Item
    {
        public final String key;
        public final Long stageId;
        public final String name;
        public final String category;
        public final int type;
        public final int weight;

        public Item(String key, Long stageId, String name, String category, int type, int weight)
        {
            this.key = key;
            this.stageId = stageId;
            this.name = name;
            this.category = category;
            this.type = type;
            this.weight = weight;
        }

        public Item withWeight(int nextWeight)
        {
            return new Item(key, stageId, name, category, type, nextWeight);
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
            row.put("weight", weight);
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
     * 根据当前流程和已保存配置生成权重项。
     * 已保存项保留原权重；新增阶段用已有阶段均值补位；删除阶段直接移除；最后归一到 100。
     */
    public static List<Item> resolveItems(List<Map<String, Object>> stages, String storedJson)
    {
        List<Item> baseline = defaultItems(stages);
        Map<String, Integer> stored = parseStored(storedJson);
        if (stored.isEmpty()) return baseline;

        int savedStageAverage = averageStageWeight(stored);
        List<Item> resolved = new ArrayList<>();
        for (Item item : baseline)
        {
            Integer saved = stored.get(item.key);
            int weight = saved == null
                    ? (AI_KEY.equals(item.key) ? DEFAULT_AI_WEIGHT : Math.max(1, savedStageAverage))
                    : saved;
            resolved.add(item.withWeight(weight));
        }
        return normalize(resolved, 100);
    }

    /** 新建岗位或从未配置时：AI 30%，其余阶段均分 70%。 */
    public static List<Item> defaultItems(List<Map<String, Object>> stages)
    {
        List<Item> items = new ArrayList<>();
        List<Map<String, Object>> stageRows = scoreStages(stages);
        if (stageRows.isEmpty())
        {
            items.add(new Item(AI_KEY, null, "AI初筛", "ai", 0, 100));
            return items;
        }
        int aiWeight = DEFAULT_AI_WEIGHT;
        items.add(new Item(AI_KEY, null, "AI初筛", "ai", 0, aiWeight));
        List<Integer> shares = distribute(100 - aiWeight, stageRows.size());
        for (int i = 0; i < stageRows.size(); i++)
        {
            Map<String, Object> stage = stageRows.get(i);
            Long stageId = longValue(stage.get("stageId"));
            String category = categoryForType(stage.get("type"));
            items.add(new Item(stageKey(stageId), stageId,
                    text(stage.get("name"), "未命名阶段"), category,
                    intValue(stage.get("type")) == null ? 0 : intValue(stage.get("type")),
                    shares.get(i)));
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

    public static Map<String, Integer> parseStored(String storedJson)
    {
        Map<String, Integer> result = new LinkedHashMap<>();
        if (storedJson == null || storedJson.isBlank()) return result;
        try
        {
            Map<String, Object> parsed = JSON.parseObject(storedJson);
            if (parsed == null) return result;
            for (Map.Entry<String, Object> entry : parsed.entrySet())
            {
                Integer weight = intValue(entry.getValue());
                if (weight != null && weight >= 0 && weight <= 100)
                {
                    result.put(entry.getKey(), weight);
                }
            }
        }
        catch (RuntimeException ignored)
        {
            // 历史坏数据按未配置处理，不阻断评分列表。
        }
        return result;
    }

    public static String toJson(List<Item> items)
    {
        Map<String, Object> values = new LinkedHashMap<>();
        for (Item item : items) values.put(item.key, item.weight);
        return JSON.toJSONString(values);
    }

    /**
     * 校验前端提交的权重：必须覆盖当前全部评分项，每项 0-100 整数，合计 100。
     */
    public static List<Item> applySubmittedWeights(List<Item> current, List<?> submitted)
    {
        if (submitted == null || submitted.isEmpty())
        {
            throw new ServiceException("请至少保留一个评分阶段");
        }
        Map<String, Item> expected = new LinkedHashMap<>();
        for (Item item : current) expected.put(item.key, item);
        Map<String, Integer> weights = new LinkedHashMap<>();
        for (Object raw : submitted)
        {
            if (!(raw instanceof Map<?, ?> row))
            {
                throw new ServiceException("权重项格式不正确");
            }
            String key = row.get("key") == null ? "" : String.valueOf(row.get("key"));
            if (!expected.containsKey(key))
            {
                throw new ServiceException("权重项与当前招聘流程不一致，请刷新后重试");
            }
            if (weights.containsKey(key))
            {
                throw new ServiceException("同一评分阶段不能重复配置权重");
            }
            Integer weight = intValue(row.get("weight"));
            if (weight == null || weight < 0 || weight > 100)
            {
                throw new ServiceException("每项权重须为0-100的整数");
            }
            weights.put(key, weight);
        }
        if (weights.size() != expected.size())
        {
            throw new ServiceException("请为当前招聘流程的每个评分阶段设置权重");
        }
        int total = weights.values().stream().mapToInt(Integer::intValue).sum();
        if (total != 100)
        {
            throw new ServiceException("所有阶段权重合计必须为100%");
        }
        List<Item> result = new ArrayList<>();
        for (Item item : current) result.add(item.withWeight(weights.get(item.key)));
        return result;
    }

    public static int totalWeight(List<Item> items)
    {
        return items.stream().mapToInt(item -> item.weight).sum();
    }

    private static int averageStageWeight(Map<String, Integer> stored)
    {
        int sum = 0;
        int count = 0;
        for (Map.Entry<String, Integer> entry : stored.entrySet())
        {
            if (!AI_KEY.equals(entry.getKey()) && entry.getValue() != null)
            {
                sum += entry.getValue();
                count++;
            }
        }
        return count == 0 ? 0 : Math.max(1, Math.round((float) sum / count));
    }

    private static List<Item> normalize(List<Item> items, int total)
    {
        int current = items.stream().mapToInt(item -> Math.max(0, item.weight)).sum();
        if (current <= 0) return defaultItemsFromItems(items);
        List<Integer> scaled = new ArrayList<>();
        double factor = total / (double) current;
        for (Item item : items)
        {
            scaled.add((int) Math.floor(Math.max(0, item.weight) * factor));
        }
        int remaining = total - scaled.stream().mapToInt(Integer::intValue).sum();
        List<Integer> order = new ArrayList<>();
        for (int i = 0; i < items.size(); i++) order.add(i);
        order.sort((a, b) -> {
            double left = Math.max(0, items.get(a).weight) * factor - scaled.get(a);
            double right = Math.max(0, items.get(b).weight) * factor - scaled.get(b);
            return Double.compare(right, left);
        });
        for (int i = 0; i < remaining && !order.isEmpty(); i++)
        {
            int index = order.get(i % order.size());
            scaled.set(index, scaled.get(index) + 1);
        }
        List<Item> result = new ArrayList<>();
        for (int i = 0; i < items.size(); i++) result.add(items.get(i).withWeight(scaled.get(i)));
        return result;
    }

    private static List<Item> defaultItemsFromItems(List<Item> items)
    {
        if (items.isEmpty()) return items;
        int ai = AI_KEY.equals(items.get(0).key) ? DEFAULT_AI_WEIGHT : 0;
        List<Integer> shares = distribute(100 - ai, items.size() - 1);
        List<Item> result = new ArrayList<>();
        result.add(items.get(0).withWeight(ai));
        for (int i = 1; i < items.size(); i++) result.add(items.get(i).withWeight(shares.get(i - 1)));
        return result;
    }

    private static List<Integer> distribute(int total, int count)
    {
        List<Integer> result = new ArrayList<>();
        if (count <= 0) return result;
        int base = total / count;
        int remainder = total % count;
        for (int i = 0; i < count; i++) result.add(base + (i < remainder ? 1 : 0));
        return result;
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
