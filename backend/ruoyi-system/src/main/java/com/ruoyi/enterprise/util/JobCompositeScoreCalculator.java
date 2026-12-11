package com.ruoyi.enterprise.util;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 按阶段权重计算候选人综合分，并对未完成阶段做分母归一。 */
public final class JobCompositeScoreCalculator
{
    private JobCompositeScoreCalculator()
    {
    }

    /**
     * @param items  当前岗位全部评分项（含未完成阶段）
     * @param scores key -> 百分制得分；缺失表示该阶段未完成
     */
    public static Map<String, Object> calculate(List<JobScoreWeightSupport.Item> items, Map<String, Double> scores)
    {
        List<Map<String, Object>> breakdown = new ArrayList<>();
        double weightSum = 0;
        double weightedSum = 0;
        int completedParts = 0;
        Map<String, CategoryAccumulator> categories = new LinkedHashMap<>();

        for (JobScoreWeightSupport.Item item : items)
        {
            Double raw = scores.get(item.key);
            Double score = raw == null || !Double.isFinite(raw) ? null : clamp(raw);
            Double weighted = score == null ? null : round1(score * item.weight / 100.0);
            boolean completed = score != null;
            if (completed) completedParts++;
            if (completed && item.weight > 0)
            {
                weightSum += item.weight;
                weightedSum += score * item.weight;
            }
            CategoryAccumulator accumulator = categories.computeIfAbsent(item.category,
                    key -> new CategoryAccumulator(item.category));
            accumulator.add(score, item.weight);

            Map<String, Object> row = new LinkedHashMap<>();
            row.put("key", item.key);
            row.put("stageId", item.stageId);
            row.put("name", item.name);
            row.put("category", item.category);
            row.put("categoryLabel", JobScoreWeightSupport.categoryLabel(item.category));
            row.put("type", item.type);
            row.put("weight", item.weight);
            row.put("score", score == null ? null : round1(score));
            row.put("weighted", weighted);
            row.put("completed", completed);
            breakdown.add(row);
        }

        Double finalScore = weightSum > 0 ? round1(weightedSum / weightSum) : null;
        List<Map<String, Object>> summary = new ArrayList<>();
        for (CategoryAccumulator accumulator : categories.values()) summary.add(accumulator.toMap());

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("finalScore", finalScore);
        result.put("scoreCompletedParts", completedParts);
        result.put("scoreTotalParts", items.size());
        result.put("completedWeight", Math.round(weightSum * 10.0) / 10.0);
        result.put("weightedScore", round1(weightedSum / 100.0));
        result.put("scoreBreakdown", breakdown);
        result.put("scoreSummary", summary);
        return result;
    }

    private static final class CategoryAccumulator
    {
        private final String category;
        private int total;
        private int completed;
        private double weightedSum;
        private double weightSum;
        private double plainSum;

        private CategoryAccumulator(String category)
        {
            this.category = category;
        }

        private void add(Double score, int weight)
        {
            total++;
            if (score == null) return;
            completed++;
            plainSum += score;
            if (weight > 0)
            {
                weightedSum += score * weight;
                weightSum += weight;
            }
        }

        private Map<String, Object> toMap()
        {
            Double score = null;
            if (completed > 0)
            {
                score = weightSum > 0
                        ? Math.round(weightedSum / weightSum * 10.0) / 10.0
                        : Math.round(plainSum / completed * 10.0) / 10.0;
            }
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("category", category);
            row.put("label", JobScoreWeightSupport.categoryLabel(category));
            row.put("score", score);
            row.put("completed", completed);
            row.put("total", total);
            return row;
        }
    }

    private static double clamp(double value)
    {
        return Math.max(0, Math.min(100, value));
    }

    private static double round1(double value)
    {
        return Math.round(value * 10.0) / 10.0;
    }
}
