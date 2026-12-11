package com.ruoyi.enterprise.service;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.enums.ApplicationEndReason;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.domain.ProcessStageInstance;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ScreeningMapper;
import com.ruoyi.enterprise.util.JobPassScoreSupport;

/**
 * 岗位阶段通过分判定：AI 初筛、笔试、面试各自独立判定，达到通过分进入下一阶段，
 * 未达到自动淘汰。状态变更统一经 {@link ApplicationStatusService} 与 {@link TalStatusService}。
 *
 * <p>本服务只负责“是否通过”和投递状态收口，不负责自动排期下一轮笔试/面试；
 * 下一阶段仍由企业按现有流程发起。</p>
 *
 * @author tqy
 */
@Service
public class JobStageDecisionService
{
    public static final String STATUS_PASSED = "PASSED";
    public static final String STATUS_FAILED = "FAILED";
    public static final String STATUS_PENDING = "PENDING";

    /** 面试阶段未配置通过分时的兜底阈值（见《企业端候选人阶段通过看板方案》§6）。 */
    private static final int DEFAULT_INTERVIEW_PASS = 70;

    private final ScreeningMapper screeningMapper;
    private final ApplicationStatusMapper applicationStatusMapper;
    private final ApplicationStatusService applicationStatusService;
    private final TalStatusService talStatusService;
    private final ProcessStageInstanceService stageInstanceService;

    public JobStageDecisionService(ScreeningMapper screeningMapper,
            ApplicationStatusMapper applicationStatusMapper,
            ApplicationStatusService applicationStatusService,
            TalStatusService talStatusService,
            ProcessStageInstanceService stageInstanceService)
    {
        this.screeningMapper = screeningMapper;
        this.applicationStatusMapper = applicationStatusMapper;
        this.applicationStatusService = applicationStatusService;
        this.talStatusService = talStatusService;
        this.stageInstanceService = stageInstanceService;
    }

    /** 读取岗位通过分配置；表尚未迁移时回退默认值，保证旧库仍可查看候选人。 */
    public List<JobPassScoreSupport.Item> items(Long positionId)
    {
        List<Map<String, Object>> stages = screeningMapper.selectPositionScoreStages(positionId);
        String storedJson = null;
        try
        {
            Map<String, Object> stored = screeningMapper.selectScoreWeightConfig(positionId);
            storedJson = stored == null || stored.get("configJson") == null
                    ? null : String.valueOf(stored.get("configJson"));
        }
        catch (RuntimeException error)
        {
            if (!missingTable(error)) throw error;
        }
        return JobPassScoreSupport.resolveItems(stages, storedJson);
    }

    public int aiPassScore(Long positionId)
    {
        return JobPassScoreSupport.aiPassScore(items(positionId));
    }

    public Integer stagePassScore(Long positionId, Long stageId)
    {
        return JobPassScoreSupport.stagePassScore(items(positionId), stageId);
    }

    /** 笔试通过分是百分制，按试卷满分换算为绝对分；无配置时沿用试卷阈值。 */
    public BigDecimal examPassThreshold(Long positionId, Long stageId, BigDecimal paperTotalScore,
            BigDecimal fallback)
    {
        Integer pass = stagePassScore(positionId, stageId);
        if (pass == null || paperTotalScore == null || paperTotalScore.compareTo(BigDecimal.ZERO) <= 0)
            return fallback;
        return paperTotalScore.multiply(BigDecimal.valueOf(pass))
                .divide(BigDecimal.valueOf(100), 2, RoundingMode.HALF_UP);
    }

    /**
     * AI 初筛判定：达到通过分进入招聘中，未达到自动淘汰。分数为空时不做任何变更。
     */
    @Transactional(rollbackFor = Exception.class)
    public String applyAiResult(Long appId, Long positionId, Double score, Long operatorId)
    {
        if (appId == null || positionId == null || score == null) return null;
        int pass = aiPassScore(positionId);
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        if (app == null) return null;
        ApplicationStatus current = ApplicationStatus.fromCode(asInt(app.get("status")));
        if (current == null || current.isTerminal())
        {
            return score >= pass ? STATUS_PASSED : STATUS_FAILED;
        }
        if (score >= pass)
        {
            if (current == ApplicationStatus.APPLIED)
            {
                applicationStatusService.transition(appId, ApplicationStatus.IN_PROGRESS, operatorId,
                        ApplicationStatusService.SOURCE_AI, null,
                        "AI初筛 " + trim(score) + " 分，达到通过分 " + pass + " 分");
            }
            return STATUS_PASSED;
        }
        if (current == ApplicationStatus.APPLIED || current == ApplicationStatus.IN_PROGRESS)
        {
            Long candidateId = asLong(app.get("candidateId"));
            applicationStatusService.terminate(appId, ApplicationEndReason.STAGE_THRESHOLD_REJECTED,
                    operatorId, ApplicationStatusService.SOURCE_AI,
                    "AI初筛 " + trim(score) + " 分，低于通过分 " + pass + " 分");
            talStatusService.change(candidateId, TalStatusService.TAL_REJECTED,
                    List.of(TalStatusService.TAL_NEW, TalStatusService.TAL_SCREENED),
                    positionId, 4, "AI初筛未达到通过分", operatorId);
        }
        return STATUS_FAILED;
    }

    /**
     * 笔试判定：通过保持招聘中，未通过自动淘汰。候选人人才库状态仍由笔试终判维护。
     */
    @Transactional(rollbackFor = Exception.class)
    public String applyExamResult(Long candidateId, Long positionId, Long stageId, Double scoreRate,
            boolean passed, Long operatorId)
    {
        Long appId = candidateId == null || positionId == null
                ? null : applicationStatusMapper.selectAppId(candidateId, positionId);
        if (appId == null) return null;
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        if (app == null) return null;
        ApplicationStatus current = ApplicationStatus.fromCode(asInt(app.get("status")));
        if (current == null) return null;
        if (passed)
        {
            if (current == ApplicationStatus.APPLIED)
            {
                applicationStatusService.transition(appId, ApplicationStatus.IN_PROGRESS, operatorId,
                        ApplicationStatusService.SOURCE_EXAM, null,
                        "笔试 " + trim(scoreRate) + " 分，达到通过分");
            }
            return STATUS_PASSED;
        }
        if (current == ApplicationStatus.APPLIED || current == ApplicationStatus.IN_PROGRESS)
        {
            applicationStatusService.terminate(appId, ApplicationEndReason.STAGE_THRESHOLD_REJECTED,
                    operatorId, ApplicationStatusService.SOURCE_EXAM,
                    "笔试 " + trim(scoreRate) + " 分，低于通过分");
        }
        return STATUS_FAILED;
    }

    /**
     * 面试判定：AI 面试报告的总体分即本轮面试分，达到通过分记录节点通过，
     * 未达到自动淘汰并结束当轮节点。
     */
    @Transactional(rollbackFor = Exception.class)
    public String applyInterviewResult(Long candidateId, Long positionId, Long stageId, String stageName,
            Integer stageType, Long appointmentId, Double score, Long operatorId)
    {
        if (candidateId == null || positionId == null || score == null) return null;
        Integer pass = stagePassScore(positionId, stageId);
        // 未配置通过分时按默认阈值判定，避免该阶段永远停在待进行
        if (pass == null) pass = DEFAULT_INTERVIEW_PASS;
        Long appId = applicationStatusMapper.selectAppId(candidateId, positionId);
        if (appId == null) return null;
        boolean passed = score >= pass;
        completeInterviewNode(appId, stageId, stageName, stageType, appointmentId, passed,
                "AI面试评分 " + trim(score) + " / 通过分 " + pass);
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        if (app == null) return passed ? STATUS_PASSED : STATUS_FAILED;
        ApplicationStatus current = ApplicationStatus.fromCode(asInt(app.get("status")));
        if (current == null || current.isTerminal()) return passed ? STATUS_PASSED : STATUS_FAILED;
        if (passed)
        {
            if (current == ApplicationStatus.APPLIED)
            {
                applicationStatusService.transition(appId, ApplicationStatus.IN_PROGRESS, operatorId,
                        ApplicationStatusService.SOURCE_INTERVIEW, null,
                        "面试 " + trim(score) + " 分，达到通过分 " + pass + " 分");
            }
            return STATUS_PASSED;
        }
        if (current == ApplicationStatus.APPLIED || current == ApplicationStatus.IN_PROGRESS)
        {
            applicationStatusService.terminate(appId, ApplicationEndReason.STAGE_THRESHOLD_REJECTED,
                    operatorId, ApplicationStatusService.SOURCE_INTERVIEW,
                    "面试 " + trim(score) + " 分，低于通过分 " + pass + " 分");
            talStatusService.change(candidateId, TalStatusService.TAL_REJECTED,
                    List.of(TalStatusService.TAL_INTERVIEWING, TalStatusService.TAL_EXAM_PASSED,
                            TalStatusService.TAL_PENDING_OFFER),
                    positionId, 2, "面试未达到通过分", operatorId);
        }
        return STATUS_FAILED;
    }

    /**
     * 构建候选人阶段进度：AI 与每个流程阶段各自得分、通过分、通过状态。
     * 不改变数据库，仅用于列表展示与排序。
     */
    public Map<String, Object> buildProgress(List<JobPassScoreSupport.Item> items, Integer appStatus,
            Double aiScore, Map<Long, Double> examScores, Map<Long, Double> interviewScores)
    {
        return buildProgress(items, appStatus, aiScore, examScores, interviewScores, Map.of(), Map.of());
    }

    public Map<String, Object> buildProgress(List<JobPassScoreSupport.Item> items, Integer appStatus,
            Double aiScore, Map<Long, Double> examScores, Map<Long, Double> interviewScores,
            Map<Long, Double> examRawScores, Map<Long, Double> examMaxScores)
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        JobPassScoreSupport.Item aiItem = items.stream()
                .filter(item -> JobPassScoreSupport.AI_KEY.equals(item.key)).findFirst().orElse(null);
        int aiPass = aiItem == null ? JobPassScoreSupport.DEFAULT_AI_PASS : aiItem.passScore;
        Map<String, Object> aiRow = row(JobPassScoreSupport.AI_KEY, null, "AI初筛", "ai", "AI评分", 0,
                aiScore, aiPass, aiScore, aiScore == null ? null : 100.0);
        rows.add(aiRow);
        for (JobPassScoreSupport.Item item : items)
        {
            if (JobPassScoreSupport.AI_KEY.equals(item.key)) continue;
            boolean examLike = "exam".equals(item.category) || "practice".equals(item.category);
            Double score = examLike ? examScores.get(item.stageId) : interviewScores.get(item.stageId);
            Double rawScore = examLike ? examRawScores.get(item.stageId) : score;
            Double scoreMax = examLike ? examMaxScores.get(item.stageId)
                    : score == null ? null : 100.0;
            rows.add(row(item.key, item.stageId, item.name, item.category,
                    JobPassScoreSupport.categoryLabel(item.category), item.type, score, item.passScore,
                    rawScore, scoreMax));
        }

        Map<String, Object> latest = null;
        for (Map<String, Object> row : rows)
        {
            if (row.get("score") != null) latest = row;
        }
        Map<String, Object> failed = null;
        for (Map<String, Object> row : rows)
        {
            if (STATUS_FAILED.equals(row.get("status")))
            {
                failed = row;
                break;
            }
        }
        Map<String, Object> active = failed;
        if (active == null)
        {
            for (Map<String, Object> row : rows)
            {
                if (!JobPassScoreSupport.AI_KEY.equals(row.get("key"))
                        && STATUS_PENDING.equals(row.get("status")))
                {
                    active = row;
                    break;
                }
            }
        }
        boolean eliminatedByStatus = appStatus != null && appStatus == ApplicationStatus.NOT_HIRED.getCode();
        boolean eliminated = eliminatedByStatus || failed != null;
        int passedCount = 0;
        for (Map<String, Object> row : rows)
        {
            if (STATUS_PASSED.equals(row.get("status"))) passedCount++;
        }
        List<Map<String, Object>> categories = categories(rows);

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("ai", aiRow);
        result.put("stages", rows.subList(1, rows.size()));
        result.put("rows", rows);
        result.put("categories", categories);
        result.put("latest", latest);
        result.put("active", active);
        result.put("eliminated", eliminated);
        result.put("eliminatedStage", failed != null ? failed.get("name") : eliminatedByStatus ? "招聘流程" : null);
        result.put("passedCount", passedCount);
        result.put("totalStages", rows.size());
        result.put("currentScore", latest == null ? null : latest.get("score"));
        result.put("currentPassScore", latest == null ? null : latest.get("passScore"));
        result.put("currentStatus", latest == null ? STATUS_PENDING : latest.get("status"));
        result.put("currentStageName", active != null ? active.get("name")
                : latest != null ? latest.get("name") : "AI初筛");
        return result;
    }

    /** 按 AI/笔试/面试/实操归并，score 取该分类最近一次已出分记录。 */
    private List<Map<String, Object>> categories(List<Map<String, Object>> rows)
    {
        Map<String, Map<String, Object>> grouped = new LinkedHashMap<>();
        for (Map<String, Object> row : rows)
        {
            String category = String.valueOf(row.get("category"));
            Map<String, Object> group = grouped.computeIfAbsent(category, key -> {
                Map<String, Object> created = new LinkedHashMap<>();
                created.put("category", key);
                created.put("label", JobPassScoreSupport.categoryLabel(key));
                created.put("score", null);
                created.put("passScore", row.get("passScore"));
                created.put("completed", 0);
                created.put("total", 0);
                created.put("passed", true);
                return created;
            });
            group.put("total", asInt(group.get("total")) + 1);
            if (row.get("score") != null)
            {
                group.put("score", row.get("score"));
                group.put("passScore", row.get("passScore"));
                group.put("completed", asInt(group.get("completed")) + 1);
                if (!STATUS_PASSED.equals(row.get("status"))) group.put("passed", false);
            }
        }
        return new ArrayList<>(grouped.values());
    }

    private Map<String, Object> row(String key, Long stageId, String name, String category,
            String categoryLabel, int type, Double score, int passScore, Double rawScore, Double scoreMax)
    {
        String status = score == null ? STATUS_PENDING
                : score >= passScore ? STATUS_PASSED : STATUS_FAILED;
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("key", key);
        row.put("stageId", stageId);
        row.put("name", name);
        row.put("category", category);
        row.put("categoryLabel", categoryLabel);
        row.put("type", type);
        row.put("score", score);
        row.put("rawScore", rawScore);
        row.put("scoreMax", scoreMax);
        row.put("passScore", passScore);
        row.put("completed", score != null);
        row.put("passed", STATUS_PASSED.equals(status));
        row.put("status", status);
        row.put("statusLabel", STATUS_PASSED.equals(status) ? "已通过"
                : STATUS_FAILED.equals(status) ? "未通过" : "待进行");
        return row;
    }

    /** 面试节点按预约幂等收口；无流程实例或阶段时跳过。 */
    private void completeInterviewNode(Long appId, Long stageId, String stageName, Integer stageType,
            Long appointmentId, boolean passed, String note)
    {
        if (stageId == null || appointmentId == null) return;
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        Long instanceId = app == null ? null : asLong(app.get("instanceId"));
        if (instanceId == null) return;
        int nodeType = stageType != null && stageType == ProcessStageInstance.TYPE_AI_INTERVIEW
                ? ProcessStageInstance.TYPE_AI_INTERVIEW : ProcessStageInstance.TYPE_HR_INTERVIEW;
        ProcessStageInstance node = stageInstanceService.getOrCreate(instanceId, stageId, nodeType,
                stageName == null || stageName.isBlank() ? "面试" : stageName, appointmentId, null);
        if (node != null && node.getId() != null)
        {
            stageInstanceService.complete(node.getId(),
                    passed ? ProcessStageInstance.RESULT_PASS : ProcessStageInstance.RESULT_FAIL, note);
        }
    }

    private boolean missingTable(RuntimeException error)
    {
        String message = error.getMessage();
        return message != null && message.contains("t_pos_score_weight")
                && (message.contains("doesn't exist") || message.contains("does not exist")
                        || message.contains("Unknown table"));
    }

    private int asInt(Object value)
    {
        if (value == null) return 0;
        if (value instanceof Number number) return number.intValue();
        try
        {
            return Integer.parseInt(String.valueOf(value).trim());
        }
        catch (NumberFormatException ignored)
        {
            return 0;
        }
    }

    private Long asLong(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.longValue();
        try
        {
            return Long.valueOf(String.valueOf(value).trim());
        }
        catch (NumberFormatException ignored)
        {
            return null;
        }
    }

    private String trim(Double value)
    {
        if (value == null) return "—";
        return BigDecimal.valueOf(value).stripTrailingZeros().toPlainString();
    }
}
