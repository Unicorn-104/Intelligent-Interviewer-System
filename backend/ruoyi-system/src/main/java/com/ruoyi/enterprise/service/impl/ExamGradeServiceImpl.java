package com.ruoyi.enterprise.service.impl;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.domain.ProcessStageInstance;
import com.ruoyi.enterprise.ai.agent.exam.ExamReportGenerator;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ExamGradeMapper;
import com.ruoyi.enterprise.service.IExamGradeService;
import com.ruoyi.enterprise.service.IInterviewScheduleService;
import com.ruoyi.enterprise.service.JobStageDecisionService;
import com.ruoyi.enterprise.service.ProcessStageInstanceService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.system.mapper.DashboardMapper;

/**
 * 企业端 - 笔试判分与成绩报告服务实现
 *
 * <p>判分口径：单选按字母比对；多选按去重排序后的字母集合比对；判断题兼容
 * "对/错"与"A/B"两种取值（A→对、B→错）；未作答判 0 分。客观题得分回填
 * t_exam_answer（ean_is_correct/ean_score），汇总写 t_exam_result 与
 * t_exam_record（erc_total_score/erc_pass_status）。</p>
 * <p>流转：全部为客观题时交卷即终判（erc_status=4）；含主观题时先置
 * "待主观题评分"（erc_pass_status=2），人工录入主观分后终判。通过→
 * t_tal.tal_status=2（待面试）并按 esd_auto_flow_json 配置调用面试邀约 Service
 * 自动创建预约（未配置或时段冲突则提示人工安排）；未通过→tal_status=3
 * （已淘汰）归档人才库（状态日志由数据库触发器写入）。</p>
 *
 * @author enterprise
 */
@Service
public class ExamGradeServiceImpl implements IExamGradeService
{
    private static final DateTimeFormatter TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    /** 笔试终判允许的当前状态：已淘汰(3)/已录用(4)为终态不可被改写 */
    private static final List<Integer> EXAM_ALLOWED_FROM = List.of(0, 1, 2, 5, 6, 7, 8, 9);

    @Autowired
    private ExamGradeMapper gradeMapper;

    @Autowired
    private TalStatusService talStatusService;

    @Autowired
    private DashboardMapper dashboardMapper;

    @Autowired
    private IInterviewScheduleService scheduleService;

    @Autowired
    private ApplicationStatusMapper applicationStatusMapper;

    @Autowired
    private ProcessStageInstanceService processStageInstanceService;

    @Autowired
    private JobStageDecisionService stageDecisionService;

    @Autowired
    private ExamReportGenerator examReportGenerator;

    // ==================== 交卷自动判分 ====================

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> gradeOnSubmit(Long recordId)
    {
        Map<String, Object> ctx = gradeMapper.selectRecordForGrade(recordId);
        if (ctx == null)
        {
            throw new ServiceException("考试记录不存在");
        }
        if (asInt(ctx.get("status"), 0) != 2)
        {
            throw new ServiceException("记录未处于已交卷状态，无法判分");
        }
        Long operatorUserId = asLong(ctx.get("candidateUserId"));
        return gradeRecord(ctx, operatorUserId == null ? 0L : operatorUserId, null, false);
    }

    // ==================== 主观题人工评分 ====================

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> gradeSubjective(Long userId, Long recordId,
            List<Map<String, Object>> scores, String comment)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> ctx = gradeMapper.selectRecordForCompany(recordId, companyId);
        if (ctx == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        if (asInt(ctx.get("passStatus"), -1) != 2)
        {
            throw new ServiceException("该记录不处于待主观题评分状态");
        }
        Map<Long, BigDecimal> given = new LinkedHashMap<>();
        if (scores != null)
        {
            for (Map<String, Object> item : scores)
            {
                Long questionId = asLong(item.get("questionId"));
                BigDecimal score = asDecimal(item.get("score"));
                if (questionId != null)
                {
                    given.put(questionId, score == null ? BigDecimal.ZERO : score);
                }
            }
        }
        List<Map<String, Object>> answers = gradeMapper.selectGradingAnswers(recordId);
        boolean hasSubjective = false;
        for (Map<String, Object> answer : answers)
        {
            if (isObjective(answer))
            {
                continue;
            }
            hasSubjective = true;
            BigDecimal max = asDecimal(answer.get("maxScore"));
            BigDecimal score = given.get(asLong(answer.get("questionId")));
            if (score == null)
            {
                score = BigDecimal.ZERO;
            }
            if (score.compareTo(BigDecimal.ZERO) < 0)
            {
                score = BigDecimal.ZERO;
            }
            if (max != null && score.compareTo(max) > 0)
            {
                score = max;
            }
            gradeMapper.updateAnswerScore(asLong(answer.get("eanId")), score.setScale(2, RoundingMode.HALF_UP));
        }
        if (!hasSubjective)
        {
            throw new ServiceException("该试卷不含主观题，无需人工评分");
        }
        return gradeRecord(ctx, userId, comment, true);
    }

    // ==================== 成绩报告 ====================

    @Override
    public List<Map<String, Object>> listResults(Long userId, Long positionId,
            Integer passStatus, Integer pageNum, Integer pageSize)
    {
        Long companyId = resolveCompanyId(userId);
        PageUtils.startPage(pageNum, pageSize);
        return gradeMapper.selectResultList(companyId, positionId, passStatus);
    }

    @Override
    public Map<String, Object> getResult(Long userId, Long recordId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> ctx = gradeMapper.selectRecordForCompany(recordId, companyId);
        if (ctx == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        List<Map<String, Object>> answers = gradeMapper.selectResultAnswers(recordId);
        for (Map<String, Object> answer : answers)
        {
            answer.put("options", parseJson(answer.get("optionsJson")));
            answer.remove("optionsJson");
        }
        Map<String, Object> result = new LinkedHashMap<>(ctx);
        result.put("answers", answers);
        result.put("violations", gradeMapper.selectViolations(recordId));
        Map<String, Object> ai = examReportGenerator.view(recordId);
        result.put("aiStatus", ai.get("aiStatus"));
        result.put("aiError", ai.get("aiError"));
        result.put("aiGeneratedAt", ai.get("aiGeneratedAt"));
        result.put("aiReport", ai.get("aiReport"));
        return result;
    }

    @Override
    public Map<String, Object> getAiReport(Long userId, Long recordId)
    {
        Long companyId = resolveCompanyId(userId);
        if (gradeMapper.selectRecordForCompany(recordId, companyId) == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        return examReportGenerator.view(recordId);
    }

    @Override
    public Map<String, Object> generateAiReport(Long userId, Long recordId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> ctx = gradeMapper.selectRecordForCompany(recordId, companyId);
        if (ctx == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        if (asInt(ctx.get("status"), 0) != 4 || asInt(ctx.get("passStatus"), -1) == 2)
        {
            throw new ServiceException("笔试尚未完成评分，暂不能生成报告");
        }
        examReportGenerator.generateAsync(recordId);
        return examReportGenerator.view(recordId);
    }

    // ==================== 判分核心 ====================

    /**
     * 重算并落库：客观题逐题判分回填，主观题取已录得分。
     *
     * @param finalize false=交卷触发（含主观题时仅置待评分），true=主观分录入后终判
     */
    private Map<String, Object> gradeRecord(Map<String, Object> ctx, Long operatorUserId,
            String commentOverride, boolean finalize)
    {
        Long recordId = asLong(ctx.get("recordId"));
        List<Map<String, Object>> answers = gradeMapper.selectGradingAnswers(recordId);
        BigDecimal objective = BigDecimal.ZERO;
        BigDecimal subjective = BigDecimal.ZERO;
        int subjectiveCount = 0;
        for (Map<String, Object> answer : answers)
        {
            int type = asInt(answer.get("type"), 0);
            BigDecimal max = asDecimal(answer.get("maxScore"));
            if (max == null)
            {
                max = BigDecimal.ZERO;
            }
            if (isObjective(answer))
            {
                boolean correct = matches(type, asString(answer.get("content")),
                        asString(answer.get("stdAnswer")));
                BigDecimal score = correct ? max : BigDecimal.ZERO;
                gradeMapper.updateAnswerGrade(asLong(answer.get("eanId")), correct ? 1 : 0,
                        score.setScale(2, RoundingMode.HALF_UP));
                objective = objective.add(score);
            }
            else
            {
                subjectiveCount++;
                BigDecimal score = asDecimal(answer.get("score"));
                if (score != null)
                {
                    subjective = subjective.add(score);
                }
            }
        }
        BigDecimal total = objective.add(subjective).setScale(2, RoundingMode.HALF_UP);
        // 通过分优先取岗位阶段配置（百分制），按试卷满分换算为绝对分；未配置时沿用试卷阈值
        BigDecimal threshold = stageDecisionService.examPassThreshold(
                asLong(ctx.get("positionId")), asLong(ctx.get("stageId")),
                asDecimal(ctx.get("paperTotalScore")), asDecimal(ctx.get("passThreshold")));
        int passStatus;
        int recordStatus;
        if (subjectiveCount > 0 && !finalize)
        {
            passStatus = 2;
            recordStatus = 2;
        }
        else
        {
            boolean pass = threshold == null || total.compareTo(threshold) >= 0;
            passStatus = pass ? 1 : 0;
            recordStatus = 4;
        }
        // 以数据库原状态判断是否首次终判：交卷自动终判与主观题终判都只流转一次
        boolean firstFinalize = passStatus != 2 && asInt(ctx.get("status"), 4) != 4;
        gradeMapper.updateRecordScored(recordId, total, passStatus, recordStatus);
        // 笔试终判：写入本轮节点结果，并按岗位笔试通过分推进或淘汰投递；
        // 人才库状态仍由 buildComment 的首次终判流转维护，重判不重复推进。
        if (passStatus != 2 && ctx.get("positionId") != null)
        {
            int nodeResult = passStatus == 1 ? ProcessStageInstance.RESULT_PASS : ProcessStageInstance.RESULT_FAIL;
            String note = "笔试终判：总分 " + total.stripTrailingZeros().toPlainString()
                    + " / 阈值 " + (threshold == null ? "-" : threshold.stripTrailingZeros().toPlainString());
            completeExamNode(recordId, asLong(ctx.get("talId")), asLong(ctx.get("positionId")),
                    asLong(ctx.get("stageId")), nodeResult, note, operatorUserId);
            // 首次终判才按阶段通过分收口投递状态；重判只更新成绩，避免状态反复
            if (firstFinalize)
            {
                BigDecimal paperTotal = asDecimal(ctx.get("paperTotalScore"));
                Double scoreRate = paperTotal != null && paperTotal.compareTo(BigDecimal.ZERO) > 0
                        ? total.multiply(BigDecimal.valueOf(100))
                                .divide(paperTotal, 2, RoundingMode.HALF_UP).doubleValue()
                        : null;
                stageDecisionService.applyExamResult(asLong(ctx.get("talId")),
                        asLong(ctx.get("positionId")), asLong(ctx.get("stageId")),
                        scoreRate, passStatus == 1, operatorUserId);
            }
        }

        String comment = buildComment(ctx, commentOverride, objective, subjective,
                total, threshold, passStatus, operatorUserId, firstFinalize);
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("recordId", recordId);
        params.put("objectiveScore", objective.setScale(2, RoundingMode.HALF_UP));
        params.put("subjectiveScore", subjective.setScale(2, RoundingMode.HALF_UP));
        params.put("totalScore", total);
        params.put("passStatus", passStatus);
        params.put("comment", comment);
        gradeMapper.upsertResult(params);
        // 终判后异步生成 AI 笔试报告；待主观题评分阶段不生成，避免基于不完整分数出报告
        if (passStatus != 2)
        {
            scheduleAiReport(recordId);
        }

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordId", recordId);
        result.put("objectiveScore", params.get("objectiveScore"));
        result.put("subjectiveScore", params.get("subjectiveScore"));
        result.put("totalScore", total);
        result.put("passThreshold", threshold);
        result.put("passStatus", passStatus);
        result.put("status", recordStatus);
        result.put("comment", comment);
        return result;
    }

    /** 终判时执行人才库流转并组装报告评语 */
    private String buildComment(Map<String, Object> ctx, String commentOverride,
            BigDecimal objective, BigDecimal subjective, BigDecimal total,
            BigDecimal threshold, int passStatus, Long operatorUserId, boolean advanceTalent)
    {
        StringBuilder sb = new StringBuilder();
        if (StringUtils.isNotEmpty(commentOverride))
        {
            sb.append(commentOverride.trim()).append("；");
        }
        if (passStatus == 2)
        {
            sb.append("客观题得分 ").append(objective.stripTrailingZeros().toPlainString())
              .append("，待主观题评分");
            return sb.toString();
        }
        Long talId = asLong(ctx.get("talId"));
        if (!advanceTalent)
        {
            sb.append("该考试已终判，本次仅更新成绩，不重复流转候选人状态");
            return sb.toString();
        }
        if (passStatus == 1)
        {
            // 已淘汰/已录用的候选人不会被笔试结果改写状态
            boolean advanced = talStatusService.change(talId, TalStatusService.TAL_EXAM_PASSED,
                    EXAM_ALLOWED_FROM, asLong(ctx.get("positionId")), null, asLong(ctx.get("recordId")),
                    "笔试通过", operatorUserId);
            sb.append("总分 ").append(total.stripTrailingZeros().toPlainString())
              .append(" ≥ 阈值 ").append(threshold == null ? "-" : threshold.stripTrailingZeros().toPlainString())
              .append(advanced ? "，笔试通过；" : "，笔试通过（候选人已淘汰或已录用，状态未变更）");
            if (advanced) sb.append(autoInvite(ctx, operatorUserId));
        }
        else
        {
            // 未通过淘汰：归档来源记为笔试淘汰(1)
            boolean advanced = talStatusService.change(talId, TalStatusService.TAL_EXAM_FAILED,
                    EXAM_ALLOWED_FROM, asLong(ctx.get("positionId")), 1, asLong(ctx.get("recordId")),
                    "笔试未通过", operatorUserId);
            sb.append("总分 ").append(total.stripTrailingZeros().toPlainString())
              .append(" < 阈值 ").append(threshold == null ? "-" : threshold.stripTrailingZeros().toPlainString())
              .append(advanced ? "，未通过，已归档人才库" : "，未通过（候选人已淘汰或已录用，状态未变更）");
        }
        return sb.toString();
    }

    /** 通过自动邀约：读取考试安排 esd_auto_flow_json，复用面试邀约 Service */
    private String autoInvite(Map<String, Object> ctx, Long operatorUserId)
    {
        Object raw = parseJson(ctx.get("autoFlow"));
        Long interviewerId = raw instanceof Map ? asLong(((Map<?, ?>) raw).get("interviewerId")) : null;
        if (interviewerId == null)
        {
            return "请在面试安排中心手动邀约面试";
        }
        // 从自动流转配置读取招聘阶段；旧配置未指定阶段时沿用单次邀约的可空语义。
        Long stageId = raw instanceof Map ? asLong(((Map<?, ?>) raw).get("stageId")) : null;
        int days = raw instanceof Map ? asInt(((Map<?, ?>) raw).get("startAfterDays"), 3) : 3;
        int duration = raw instanceof Map ? asInt(((Map<?, ?>) raw).get("durationMin"), 45) : 45;
        LocalDateTime start = LocalDateTime.now().plusDays(Math.max(days, 0))
                .withMinute(0).withSecond(0).withNano(0);
        try
        {
            Map<String, Object> invite = scheduleService.invite(operatorUserId,
                    asLong(ctx.get("talId")), asLong(ctx.get("positionId")),
                    stageId, interviewerId,
                    start.format(TIME_FORMAT), duration);
            return "已自动创建面试邀约 #" + invite.get("appointmentId")
                    + "（建议时间 " + invite.get("startTime") + "）";
        }
        catch (ServiceException e)
        {
            return "自动邀约失败：" + e.getMessage() + "，请手动安排";
        }
    }

    /** 事务提交后再触发生成，避免异步线程读到未提交的成绩行 */
    private void scheduleAiReport(Long recordId)
    {
        if (TransactionSynchronizationManager.isSynchronizationActive())
        {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization()
            {
                @Override
                public void afterCommit()
                {
                    examReportGenerator.generateAsync(recordId);
                }
            });
            return;
        }
        examReportGenerator.generateAsync(recordId);
    }

    // ==================== 节点收口 ====================
    /** 终判收口本轮笔试节点：按 refId=recordId 幂等 complete；无流程实例则跳过 */
    private void completeExamNode(Long recordId, Long talId, Long positionId, Long stageId, int result,
            String note, Long operatorId)
    {
        if (recordId == null || talId == null || positionId == null || stageId == null)
        {
            throw new ServiceException("笔试阶段信息缺失，无法更新流程节点");
        }
        Long appId = applicationStatusMapper.selectAppId(talId, positionId);
        if (appId == null)
        {
            throw new ServiceException("投递记录不存在，无法更新笔试流程节点");
        }
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        Long instanceId = app == null ? null : asLong(app.get("instanceId"));
        if (instanceId == null)
        {
            throw new ServiceException("投递流程实例缺失，无法更新笔试流程节点");
        }
        ProcessStageInstance node = processStageInstanceService.getOrCreateExamStageNode(
                instanceId, stageId, "在线笔试", recordId, operatorId);
        if (node != null && node.getResult() != null
                && node.getResult() == ProcessStageInstance.RESULT_PASS)
        {
            return;
        }
        if (node != null && node.getId() != null)
        {
            processStageInstanceService.complete(node.getId(), result, note);
        }
    }

    // ==================== 客观题比对 ====================

    /**
     * 客观题口径：内置 1-3 恒为客观题；自定义题型（6）是否客观题取决于是否配置了选项。
     */
    private boolean isObjective(Map<String, Object> answer)
    {
        if (asInt(answer.get("type"), 0) <= 3)
        {
            return true;
        }
        Object raw = answer.get("optionsJson");
        String json = raw == null ? "" : raw.toString().trim();
        return !json.isEmpty() && !"[]".equals(json) && !"null".equals(json);
    }

    private boolean matches(int type, String content, String std)
    {
        String c = normalize(content);
        String s = normalize(std);
        if (c.isEmpty() || s.isEmpty())
        {
            return false;
        }
        if (type == 2 || type > 3 && letterCount(s) > 1)
        {
            c = sortLetters(c);
            s = sortLetters(s);
        }
        else if (type == 3)
        {
            c = mapJudge(c);
            s = mapJudge(s);
        }
        return c.equals(s);
    }

    /** 选项字母个数：用于识别自定义选择题是单选还是多选 */
    private int letterCount(String value)
    {
        int count = 0;
        for (char ch : value.toCharArray())
        {
            if (ch >= 'A' && ch <= 'Z')
            {
                count++;
            }
        }
        return count;
    }

    private String normalize(String value)
    {
        return value == null ? "" : value.trim().toUpperCase();
    }

    /** 多选：去重并排序字母，"ba" 与 "AB" 等价 */
    private String sortLetters(String value)
    {
        TreeSet<Character> set = new TreeSet<>();
        for (char ch : value.toCharArray())
        {
            if (ch != ',')
            {
                set.add(ch);
            }
        }
        StringBuilder sb = new StringBuilder();
        for (Character ch : set)
        {
            sb.append(ch);
        }
        return sb.toString();
    }

    /** 判断：A→对、B→错，其余原样 */
    private String mapJudge(String value)
    {
        if ("A".equals(value))
        {
            return "对";
        }
        if ("B".equals(value))
        {
            return "错";
        }
        return value;
    }

    // ==================== 工具 ====================

    private Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("当前账号未绑定企业");
        }
        return companyId;
    }

    private Object parseJson(Object value)
    {
        if (value == null || StringUtils.isEmpty(String.valueOf(value)))
        {
            return null;
        }
        try
        {
            return JSON.parse(String.valueOf(value));
        }
        catch (Exception e)
        {
            return value;
        }
    }

    private Long asLong(Object v)
    {
        if (v == null)
        {
            return null;
        }
        if (v instanceof Number)
        {
            return ((Number) v).longValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : Long.valueOf(s);
    }

    private int asInt(Object v, int defaultValue)
    {
        if (v == null)
        {
            return defaultValue;
        }
        if (v instanceof Number)
        {
            return ((Number) v).intValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? defaultValue : Integer.parseInt(s);
    }

    private BigDecimal asDecimal(Object v)
    {
        if (v == null)
        {
            return null;
        }
        if (v instanceof BigDecimal)
        {
            return (BigDecimal) v;
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : new BigDecimal(s);
    }

    private String asString(Object v)
    {
        return v == null ? null : String.valueOf(v).trim();
    }
}
