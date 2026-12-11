package com.ruoyi.enterprise.service;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ScreeningMapper;
import com.ruoyi.enterprise.util.JobPassScoreSupport;

/**
 * 投递阶段闸门：以 {@link JobStageDecisionService#buildProgress} 为唯一判定来源，
 * 判断投递是否可以进入「待发Offer」、发送 Offer 或进入「待确认Offer」。
 *
 * <p>口径与 App 端一致：AI 初筛与流程中每个笔试/面试/实操阶段各自按 0–100 的通过分
 * 独立判定、互不加权；任一阶段未达通过分即自动淘汰。必填标记（psg_is_required）
 * 不参与判定，仅作展示。禁止在 Controller、Mapper 或客户端另行实现一套判定。</p>
 *
 * @author enterprise
 */
@Service
public class ApplicationStageGateService
{
    private final ApplicationStatusMapper applicationStatusMapper;

    private final ScreeningMapper screeningMapper;

    private final JobStageDecisionService stageDecisionService;

    public ApplicationStageGateService(ApplicationStatusMapper applicationStatusMapper,
            ScreeningMapper screeningMapper, JobStageDecisionService stageDecisionService)
    {
        this.applicationStatusMapper = applicationStatusMapper;
        this.screeningMapper = screeningMapper;
        this.stageDecisionService = stageDecisionService;
    }

    /**
     * 读取投递的阶段判定明细：AI 分、笔试/面试各阶段得分、progress 与逐项 rows。
     */
    public Map<String, Object> evaluate(Long applicationId)
    {
        if (applicationId == null)
        {
            throw new ServiceException("缺少投递ID");
        }
        Map<String, Object> application = applicationStatusMapper.selectApplicationById(applicationId);
        if (application == null)
        {
            throw new ServiceException("投递不存在");
        }
        Long candidateId = asLong(application.get("candidateId"));
        Long positionId = asLong(application.get("positionId"));
        Integer status = asInt(application.get("status"));

        List<JobPassScoreSupport.Item> items = stageDecisionService.items(positionId);
        Double aiScore = candidateId == null || positionId == null ? null
                : screeningMapper.selectLatestAiScore(positionId, candidateId);
        Map<Long, Double> examScores = stageScores(
                screeningMapper.selectStageExamScores(positionId), candidateId, "scoreRate");
        Map<Long, Double> interviewScores = stageScores(
                screeningMapper.selectStageInterviewScores(positionId), candidateId, "score");
        Map<String, Object> progress = stageDecisionService.buildProgress(items, status, aiScore,
                examScores, interviewScores);

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("applicationId", applicationId);
        result.put("candidateId", candidateId);
        result.put("positionId", positionId);
        result.put("appStatus", status);
        result.put("aiScore", aiScore);
        result.put("progress", progress);
        result.put("items", progress.get("rows"));
        return result;
    }

    /**
     * 阶段闸门校验结果：
     * <ul>
     *   <li>{@code completed}：未被淘汰，且 AI 与每个流程阶段都已出分并通过；</li>
     *   <li>{@code allowed}：在 completed 基础上，投递已处于「待发Offer」。</li>
     * </ul>
     */
    public Map<String, Object> check(Long applicationId)
    {
        Map<String, Object> evaluation = evaluate(applicationId);
        Map<String, Object> progress = asMap(evaluation.get("progress"));
        List<Map<String, Object>> rows = asRows(progress.get("rows"));

        List<Map<String, Object>> failedStages = new ArrayList<>();
        List<Map<String, Object>> pendingStages = new ArrayList<>();
        for (Map<String, Object> row : rows)
        {
            String status = row.get("status") == null ? "" : String.valueOf(row.get("status"));
            if (JobStageDecisionService.STATUS_FAILED.equals(status))
            {
                failedStages.add(stageBrief(row, true));
            }
            else if (JobStageDecisionService.STATUS_PENDING.equals(status))
            {
                pendingStages.add(stageBrief(row, false));
            }
        }
        boolean eliminated = Boolean.TRUE.equals(progress.get("eliminated"));
        int appStatus = asInt(evaluation.get("appStatus"));
        boolean completed = !eliminated && failedStages.isEmpty() && pendingStages.isEmpty();
        boolean allowed = completed && appStatus == ApplicationStatus.PENDING_OFFER.getCode();

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("applicationId", applicationId);
        result.put("appStatus", appStatus);
        result.put("completed", completed);
        result.put("allowed", allowed);
        result.put("eliminated", eliminated);
        result.put("eliminatedStage", progress.get("eliminatedStage"));
        result.put("passedCount", progress.get("passedCount"));
        result.put("totalStages", progress.get("totalStages"));
        result.put("failedStages", failedStages);
        result.put("pendingStages", pendingStages);
        result.put("message", message(eliminated, progress, failedStages, pendingStages, appStatus));
        return result;
    }

    /** 闸门拒绝时的统一异常文案，供 Offer 发送等入口直接抛出。 */
    public void requireAllowed(Long applicationId)
    {
        Map<String, Object> gate = check(applicationId);
        if (!Boolean.TRUE.equals(gate.get("allowed")))
        {
            throw new ServiceException(String.valueOf(gate.get("message")));
        }
    }

    private String message(boolean eliminated, Map<String, Object> progress,
            List<Map<String, Object>> failedStages, List<Map<String, Object>> pendingStages, int appStatus)
    {
        if (eliminated)
        {
            Object stage = progress.get("eliminatedStage");
            return "招聘流程已淘汰" + (stage == null ? "" : "：" + stage) + "，无法发送 Offer";
        }
        if (!failedStages.isEmpty())
        {
            StringBuilder text = new StringBuilder("以下阶段未通过，暂不能发送 Offer：");
            for (int i = 0; i < failedStages.size(); i++)
            {
                Map<String, Object> row = failedStages.get(i);
                if (i > 0) text.append("、");
                text.append(row.get("name")).append("（").append(row.get("score")).append(" / ")
                        .append(row.get("passScore")).append("）");
            }
            return text.toString();
        }
        if (!pendingStages.isEmpty())
        {
            StringBuilder text = new StringBuilder("以下阶段尚未完成，暂不能发送 Offer：");
            for (int i = 0; i < pendingStages.size(); i++)
            {
                if (i > 0) text.append("、");
                text.append(pendingStages.get(i).get("name"));
            }
            return text.toString();
        }
        if (appStatus != ApplicationStatus.PENDING_OFFER.getCode())
        {
            ApplicationStatus status = ApplicationStatus.fromCode(appStatus);
            return "投递当前为「" + (status == null ? "未知状态" : status.getLabel())
                    + "」，阶段已全部通过后才可进入待发 Offer";
        }
        return "阶段已全部通过，可以发送 Offer";
    }

    private Map<String, Object> stageBrief(Map<String, Object> row, boolean withScore)
    {
        Map<String, Object> brief = new LinkedHashMap<>();
        brief.put("key", row.get("key"));
        brief.put("stageId", row.get("stageId"));
        brief.put("name", row.get("name"));
        brief.put("category", row.get("category"));
        brief.put("passScore", row.get("passScore"));
        if (withScore) brief.put("score", row.get("score"));
        return brief;
    }

    /** 按候选人+阶段压成百分制得分索引；同一阶段多次尝试取最新一次。 */
    private Map<Long, Double> stageScores(List<Map<String, Object>> rows, Long candidateId, String field)
    {
        Map<Long, Double> result = new LinkedHashMap<>();
        if (rows == null || candidateId == null) return result;
        for (Map<String, Object> row : rows)
        {
            if (!candidateId.equals(asLong(row.get("candidateId")))) continue;
            Long stageId = asLong(row.get("stageId"));
            if (stageId == null || result.containsKey(stageId)) continue;
            Double score = asDouble(row.get(field));
            if (score != null) result.put(stageId, score);
        }
        return result;
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> asMap(Object value)
    {
        return value instanceof Map ? (Map<String, Object>) value : new LinkedHashMap<>();
    }

    @SuppressWarnings("unchecked")
    private List<Map<String, Object>> asRows(Object value)
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        if (value instanceof List)
        {
            for (Object item : (List<?>) value)
            {
                if (item instanceof Map)
                {
                    rows.add((Map<String, Object>) item);
                }
            }
        }
        return rows;
    }

    private Long asLong(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.longValue();
        try { return Long.valueOf(String.valueOf(value).trim()); }
        catch (NumberFormatException ignored) { return null; }
    }

    private Integer asInt(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.intValue();
        try { return Integer.valueOf(String.valueOf(value).trim()); }
        catch (NumberFormatException ignored) { return null; }
    }

    private Double asDouble(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.doubleValue();
        try { return Double.valueOf(String.valueOf(value).trim()); }
        catch (NumberFormatException ignored) { return null; }
    }
}
