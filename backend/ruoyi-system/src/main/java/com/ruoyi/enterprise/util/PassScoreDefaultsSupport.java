package com.ruoyi.enterprise.util;

import java.util.LinkedHashMap;
import java.util.Map;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;

/**
 * 企业级通过分默认比例：AI 初筛、笔试、面试各自维护一个百分比。
 *
 * <p>岗位通过分设置中的「恢复默认」使用这里的值，不改变岗位已经保存的通过比例。
 * 未配置时回退系统默认 AI 30%、笔试 70%、面试 70%。</p>
 *
 * @author tqy
 */
public final class PassScoreDefaultsSupport
{
    public static final String AI = "ai";
    public static final String EXAM = "exam";
    public static final String INTERVIEW = "interview";
    public static final int DEFAULT_AI = 30;
    public static final int DEFAULT_EXAM = 70;
    public static final int DEFAULT_INTERVIEW = 70;
    public static final int MIN_SCORE = 0;
    public static final int MAX_SCORE = 100;

    private PassScoreDefaultsSupport()
    {
    }

    /** 系统默认值，保持固定顺序便于接口展示。 */
    public static Map<String, Integer> defaults()
    {
        Map<String, Integer> result = new LinkedHashMap<>();
        result.put(AI, DEFAULT_AI);
        result.put(EXAM, DEFAULT_EXAM);
        result.put(INTERVIEW, DEFAULT_INTERVIEW);
        return result;
    }

    /** 读取企业配置；字段缺失、非法或 JSON 损坏时逐项回退系统默认。 */
    public static Map<String, Integer> parse(String storedJson)
    {
        Map<String, Integer> result = defaults();
        if (storedJson == null || storedJson.isBlank()) return result;
        try
        {
            Map<String, Object> parsed = JSON.parseObject(storedJson);
            if (parsed == null) return result;
            for (String category : result.keySet())
            {
                Integer value = percent(parsed.get(category));
                if (value != null) result.put(category, value);
            }
        }
        catch (RuntimeException ignored)
        {
            // 历史坏数据按系统默认处理，不阻断设置页加载。
        }
        return result;
    }

    /** 合并本次提交的字段；未提交的字段保留原值。 */
    public static Map<String, Integer> apply(Map<String, Integer> current, Map<String, Object> body)
    {
        Map<String, Integer> result = new LinkedHashMap<>(current == null ? defaults() : current);
        if (body == null) return result;
        for (String category : result.keySet())
        {
            if (!body.containsKey(category)) continue;
            result.put(category, requirePercent(body.get(category), label(category)));
        }
        return result;
    }

    public static String toJson(Map<String, Integer> values)
    {
        Map<String, Integer> ordered = new LinkedHashMap<>();
        for (String category : defaults().keySet())
        {
            Integer value = values == null ? null : values.get(category);
            ordered.put(category, value == null ? defaults().get(category) : value);
        }
        return JSON.toJSONString(ordered);
    }

    /** 按岗位阶段类目取默认值；实操等未配置类目返回 null，由岗位自身阈值兜底。 */
    public static Integer forCategory(Map<String, Integer> values, String category)
    {
        if (values == null || category == null) return null;
        return switch (category)
        {
            case AI, EXAM, INTERVIEW -> values.get(category);
            default -> null;
        };
    }

    public static int requirePercent(Object raw, String label)
    {
        Integer value = percent(raw);
        if (value == null || value < MIN_SCORE || value > MAX_SCORE)
        {
            throw new ServiceException(label + "默认通过比例须为0-100的整数");
        }
        return value;
    }

    private static Integer percent(Object raw)
    {
        Integer value = intValue(raw);
        return value != null && value >= MIN_SCORE && value <= MAX_SCORE ? value : null;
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

    private static String label(String category)
    {
        return switch (category)
        {
            case AI -> "AI评分";
            case EXAM -> "笔试";
            case INTERVIEW -> "面试";
            default -> "阶段";
        };
    }
}
