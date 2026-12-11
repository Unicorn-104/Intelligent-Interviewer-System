package com.ruoyi.enterprise.service.impl;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.enterprise.service.TalStatusService;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.enums.ApplicationEndReason;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.enterprise.domain.ProcessStageInstance;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.InterviewReviewMapper;
import com.ruoyi.enterprise.service.ApplicationStatusService;
import com.ruoyi.enterprise.service.IInterviewReviewService;
import com.ruoyi.enterprise.service.ProcessStageInstanceService;
import com.ruoyi.system.event.InterviewFinishedEvent;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.mapper.InterviewReportMapper;

/**
 * 企业端 - HR 终审与级联流转服务实现
 *
 * <p>依据《业务功能分析》：</p>
 * <ul>
 *   <li>UC-12 步骤8：确认通过 / 调整后通过（修改五维评分重算综合分）/ 驳回淘汰</li>
 *   <li>UC-12 步骤9：终面通过 → 触发 Offer 流程（由 OfferController 提供触发入口）</li>
 *   <li>UC-15：非终面通过 → 按级联规则（t_int_cascade_rule）评分阈值判断，
 *       达标自动创建下一轮预约任务，未达标直接淘汰（UC-12 E2）</li>
 *   <li>UC-12 步骤10：驳回 → 候选人状态"已淘汰"（tal_status=3，数据库触发器写状态日志）
 *       + 发送"感谢参与"消息</li>
 * </ul>
 *
 * @author enterprise
 */
@Service
public class InterviewReviewServiceImpl implements IInterviewReviewService
{
    /** HR 审核状态（DB 设计文档 §4.3）：0-未审核，1-已确认，2-已修改 */
    private static final int HR_PENDING = 0;
    private static final int HR_CONFIRMED = 1;
    private static final int HR_ADJUSTED = 2;

    /** 候选人状态（DB 设计文档 §3.3）：3-已淘汰 */
    private static final int TAL_REJECTED = 3;

    private static final DateTimeFormatter TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    @Autowired
    private InterviewReviewMapper reviewMapper;

    @Autowired
    private DashboardMapper dashboardMapper;

    @Autowired
    private TalStatusService talStatusService;

    @Autowired
    private InterviewReportMapper reportMapper;

    @Autowired
    private ApplicationStatusService applicationStatusService;

    @Autowired
    private ApplicationStatusMapper applicationStatusMapper;

    @Autowired
    private ProcessStageInstanceService stageInstanceService;

    @Autowired
    private com.ruoyi.enterprise.service.ApplicationStageGateService stageGateService;

    @Autowired
    private ApplicationEventPublisher eventPublisher;

    @Override
    public List<Map<String, Object>> listReviews(Long userId, Integer status, String state,
            Integer pageNum, Integer pageSize)
    {
        Long companyId = resolveCompanyId(userId);
        PageUtils.startPage(pageNum, pageSize);
        return reviewMapper.selectReviewList(companyId, status, normalizeState(state));
    }

    @Override
    public Map<String, Object> getReviewDetail(Long userId, Long sessionId)
    {
        Map<String, Object> detail = reviewMapper.selectReviewDetail(sessionId);
        if (detail == null || !resolveCompanyId(userId).equals(asLong(detail.get("companyId"))))
        {
            throw new ServiceException("面试记录或评估结果不存在");
        }
        Map<String, Object> result = new LinkedHashMap<>(detail);
        Object dimensions = detail.get("dimensionScores");
        result.put("dimensionScores", dimensions == null ? null
                : normalizeDimensionKeys((Map<?, ?>) JSON.parse(String.valueOf(dimensions))));
        result.put("aiSnapshot", detail.get("aiSnapshot") == null ? null
                : JSON.parse(String.valueOf(detail.get("aiSnapshot"))));
        // 报告详情页展示整场逐字稿；批量转写未区分说话人时由 intent 标记
        result.put("transcript", reportMapper.selectTranscript(sessionId));
        return result;
    }

    @Override
    public Map<String, Object> retryReport(Long userId, Long sessionId)
    {
        Map<String, Object> session = requireSession(userId, sessionId);
        int reportStatus = session.get("reportStatus") == null ? 0
                : Integer.parseInt(String.valueOf(session.get("reportStatus")));
        if (session.get("overallScore") != null || reportStatus == 2)
        {
            throw new ServiceException("报告已生成，无需重新生成");
        }
        if (reportStatus == 1)
        {
            throw new ServiceException("报告正在生成，请稍后刷新");
        }
        // 手动重试重新计数，避免历史失败次数耗尽自动补偿配额
        reportMapper.resetReportRetry(sessionId);
        eventPublisher.publishEvent(new InterviewFinishedEvent(sessionId));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("reportStatus", "generating");
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> confirm(Long userId, Long sessionId, Boolean isFinal,
            Integer recommendation, String comment)
    {
        Map<String, Object> session = requireSession(userId, sessionId);
        requireGeneratedReport(sessionId);
        // UC-12 步骤8：确认通过（HR 结论与评语随确认一同落库）
        reviewMapper.updateHrStatus(sessionId, HR_CONFIRMED,
                recommendation == null ? 1 : recommendation, comment);
        // 本轮面试节点按 HR 结论记结果（节点结果不等同投递结果，幂等）
        boolean passed = recommendation == null || recommendation != 0;
        completeInterviewNode(session,
                passed ? ProcessStageInstance.RESULT_PASS : ProcessStageInstance.RESULT_FAIL,
                comment);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("hrStatus", HR_CONFIRMED);
        if (!passed)
        {
            result.put("message", "已确认未通过，本轮面试节点记为未通过");
            return result;
        }
        // 是否进入待发 Offer 由后端阶段判定决定，不再信任前端 isFinal
        result.putAll(advanceByStageGate(session, userId, "面试确认通过"));
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> adjust(Long userId, Long sessionId, Map<String, Object> dims,
            Integer recommendation, String comment, Boolean isFinal)
    {
        Map<String, Object> session = requireSession(userId, sessionId);
        requireGeneratedReport(sessionId);
        if (dims == null || dims.isEmpty())
        {
            throw new ServiceException("调整的五维评分不能为空");
        }
        // UC-12 步骤8：调整后通过——重算综合分（五维平均，维度权重以评分卡配置为准）
        Map<String, Object> normalizedDims = new LinkedHashMap<>();
        double total = 0;
        for (Map.Entry<String, Object> entry : dims.entrySet())
        {
            String key = normalizeDimensionKey(entry.getKey());
            if (!key.matches("\\d+"))
            {
                continue;
            }
            normalizedDims.put(key, entry.getValue());
            total += Double.parseDouble(String.valueOf(entry.getValue()));
        }
        if (normalizedDims.isEmpty())
        {
            throw new ServiceException("调整的五维评分不能为空");
        }
        double overall = round(total / normalizedDims.size());
        // 首次调整前留存 AI 原始评分，便于终审页对比，重复调整不覆盖首次快照
        reviewMapper.snapshotAiEvaluation(sessionId);
        reviewMapper.updateDimensionScores(sessionId, JSON.toJSONString(normalizedDims), overall);
        reviewMapper.updateHrStatus(sessionId, HR_ADJUSTED,
                recommendation == null ? 1 : recommendation,
                comment == null || comment.isBlank() ? "调整后通过" : comment);
        completeInterviewNode(session,
                (recommendation != null && recommendation == 0) ? ProcessStageInstance.RESULT_FAIL
                        : ProcessStageInstance.RESULT_PASS,
                comment);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("overallScore", overall);
        result.put("hrStatus", HR_ADJUSTED);
        result.put("message", "评分已调整并确认通过");
        // 调整后是否进入待发 Offer 同样由后端阶段判定决定，忽略前端 isFinal
        if (recommendation == null || recommendation != 0)
        {
            result.putAll(advanceByStageGate(session, userId, "终面调整后通过"));
        }
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> reject(Long userId, Long sessionId, String reason)
    {
        Map<String, Object> session = requireSession(userId, sessionId);
        // UC-12 步骤10：驳回淘汰——候选人状态"已淘汰"，归档来源记为面试淘汰(2)，状态日志由状态机统一写入
        reviewMapper.updateHrStatus(sessionId, HR_CONFIRMED, 0, reason);
        if (!talStatusService.change(asLong(session.get("candidateId")), TalStatusService.TAL_REJECTED, List.of(2),
                asLong(session.get("positionId")), 2, "面试未通过", userId))
            throw new ServiceException("候选人已淘汰或已录用，无法重复驳回");
        // 本轮面试节点记未通过；HR 主动淘汰经状态机进入未录用（HR_REJECTED，必须记录操作人）
        completeInterviewNode(session, ProcessStageInstance.RESULT_FAIL, reason);
        Long appId = applicationStatusMapper.selectAppId(asLong(session.get("candidateId")),
                asLong(session.get("positionId")));
        if (appId != null)
        {
            applicationStatusService.terminate(appId, ApplicationEndReason.HR_REJECTED, userId,
                    ApplicationStatusService.SOURCE_INTERVIEW, "面试未通过：" + reason);
        }
        reviewMapper.insertMessage(Long.valueOf(String.valueOf(session.get("candidateUserId"))),
                "感谢参与",
                "感谢您参与「" + session.get("positionTitle") + "」的面试。很遗憾本次未能与您携手，"
                        + "您的简历已归档至人才库，期待未来有合适机会再与您联系。");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("message", "已驳回：候选人状态已更新为已淘汰，简历已归档人才库，感谢信已发送");
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> cascade(Long userId, Long sessionId)
    {
        return cascadeInternal(requireSession(userId, sessionId), userId);
    }

    /** UC-15 级联流转核心：按级联规则阈值判断，达标创建下一轮预约，未达标淘汰 */
    private Map<String, Object> cascadeInternal(Map<String, Object> session, Long userId)
    {
        Long sessionId = Long.valueOf(String.valueOf(session.get("sessionId")));
        Object templateObj = session.get("templateId");
        Integer currentRound = session.get("round") == null ? 1
                : Integer.valueOf(String.valueOf(session.get("round")));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        if (templateObj == null)
        {
            result.put("message", "该面试未配置流程模板，无法级联");
            return result;
        }
        Long templateId = Long.valueOf(String.valueOf(templateObj));
        Integer nextRound = currentRound + 1;
        Map<String, Object> rule = reviewMapper.selectCascadeRule(templateId, nextRound);
        if (rule == null)
        {
            result.put("message", "未配置第 " + nextRound + " 轮级联规则");
            return result;
        }
        double overall = session.get("overallScore") == null ? 0
                : Double.parseDouble(String.valueOf(session.get("overallScore")));
        double threshold = Double.parseDouble(String.valueOf(rule.get("passThreshold")));
        if (overall < threshold)
        {
            Long candidateId = asLong(session.get("candidateId"));
            Long positionId = asLong(session.get("positionId"));
            // UC-12 E2：级联模式评分未达阈值，直接走淘汰流程；候选人已处于终态时不再改写。
            // 进入级联评估的候选人可能处于「面试中」或「笔试通过」，两者都允许被级联结果收口
            if (!talStatusService.change(candidateId, TalStatusService.TAL_REJECTED,
                    List.of(TalStatusService.TAL_INTERVIEWING, TalStatusService.TAL_EXAM_PASSED),
                    positionId, 2, "面试级联未达标", 0L))
            {
                result.put("message", "候选人已淘汰或已录用，本次不再重复流转状态");
                return result;
            }
            // 投递状态同步收口：经状态机进入未录用，避免 tal_status 已淘汰而候选人端进度仍停在招聘中
            Long appId = applicationStatusMapper.selectAppId(candidateId, positionId);
            if (appId != null)
            {
                applicationStatusService.terminate(appId, ApplicationEndReason.HR_REJECTED, userId,
                        ApplicationStatusService.SOURCE_INTERVIEW, "面试级联未达标");
            }
            reviewMapper.insertMessage(Long.valueOf(String.valueOf(session.get("candidateUserId"))),
                    "感谢参与",
                    "感谢您参与「" + session.get("positionTitle") + "」的面试。很遗憾本次未能与您携手，期待未来再会。");
            result.put("message", "综合评分 " + overall + " 低于级联阈值 " + threshold + "，已按淘汰流程处理（UC-12 E2）");
            return result;
        }
        // 达标：创建下一轮预约任务（建议时间为当前时间 +3 天，P7 与调度引擎对齐后由模块三排期）
        LocalDateTime nextStart = LocalDateTime.now().plusDays(3).withMinute(0).withSecond(0);
        LocalDateTime nextEnd = nextStart.plusMinutes(45);
        reviewMapper.insertCascadeAppointment(
                Long.valueOf(String.valueOf(session.get("candidateId"))),
                Long.valueOf(String.valueOf(session.get("positionId"))),
                Long.valueOf(String.valueOf(session.get("interviewerId"))),
                nextStart.format(TIME_FORMAT), nextEnd.format(TIME_FORMAT));
        reviewMapper.insertMessage(Long.valueOf(String.valueOf(session.get("candidateUserId"))),
                "下一轮面试邀请",
                "恭喜您通过本轮面试，我们已为您自动创建下一轮（第 " + nextRound + " 轮）面试预约任务，"
                        + "排期确认后将以专属链接通知您。");
        result.put("nextRound", nextRound);
        result.put("suggestedTime", nextStart.format(TIME_FORMAT));
        result.put("message", "已自动创建第 " + nextRound + " 轮面试预约任务，并通知候选人");
        return result;
    }

    /**
     * 面试通过后的状态收口：以后端阶段判定（AI + 每个流程阶段通过分）为准。
     * <ul>
     *   <li>已淘汰 / 存在未通过阶段 → 保持终止，不再推进；</li>
     *   <li>仍有未出分阶段 → 保持招聘中，按现有级联规则安排下一轮；</li>
     *   <li>全部阶段已通过 → 进入「待发 Offer」。</li>
     * </ul>
     * 前端 isFinal 不再参与判定。
     */
    private Map<String, Object> advanceByStageGate(Map<String, Object> session, Long userId, String reason)
    {
        Map<String, Object> result = new LinkedHashMap<>();
        Long appId = applicationStatusMapper.selectAppId(asLong(session.get("candidateId")),
                asLong(session.get("positionId")));
        if (appId == null)
        {
            result.put("message", "未找到对应投递记录，未推进投递状态");
            return result;
        }
        Map<String, Object> gate = stageGateService.check(appId);
        if (Boolean.TRUE.equals(gate.get("eliminated")))
        {
            result.put("message", "招聘流程已淘汰（" + gate.get("eliminatedStage") + "），不再推进投递状态");
            return result;
        }
        if (!isEmpty(gate.get("failedStages")))
        {
            result.put("message", "仍有阶段未通过，流程保持终止状态");
            return result;
        }
        if (!isEmpty(gate.get("pendingStages")))
        {
            // 还有未出分阶段：保持招聘中，按现有级联逻辑安排下一阶段
            result.put("cascade", cascadeInternal(session, userId));
            result.put("message", "本轮通过，但仍有未完成阶段，保持招聘中并安排后续面试");
            return result;
        }
        advanceToPendingOffer(session, userId, reason);
        result.put("message", "全部流程阶段已通过，候选人已进入待发 Offer，请前往 Offer 管理发送录用意向书");
        return result;
    }

    private boolean isEmpty(Object value)
    {
        return !(value instanceof List) || ((List<?>) value).isEmpty();
    }

    /** 终面通过：候选人从面试中进入「待发 Offer」，已淘汰/已录用等终态不再流转 */
    private void advanceToPendingOffer(Map<String, Object> session, Long userId, String reason)
    {
        if (!talStatusService.change(asLong(session.get("candidateId")), TalStatusService.TAL_PENDING_OFFER,
                List.of(TalStatusService.TAL_INTERVIEWING, TalStatusService.TAL_PENDING_OFFER),
                asLong(session.get("positionId")), null, reason, userId))
        {
            throw new ServiceException("候选人已淘汰或已录用，无法进入待发 Offer");
        }
        // 岗位投递经状态机：招聘中(1)→待发Offer(2)；尚未启动时先补启动，终态由状态机拦截
        Long appId = applicationStatusMapper.selectAppId(asLong(session.get("candidateId")),
                asLong(session.get("positionId")));
        if (appId != null)
        {
            Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
            Integer cur = app == null ? null : toStatusInt(app.get("status"));
            if (ApplicationStatus.fromCode(cur) == ApplicationStatus.APPLIED)
            {
                applicationStatusService.startRecruitment(appId, userId);
            }
            applicationStatusService.passToPendingOffer(appId, userId);
        }
    }

    /** 按面试预约(apt_id)幂等定位并完成本轮面试节点；节点结果不等同投递结果。 */
    private void completeInterviewNode(Map<String, Object> session, int result, String note)
    {
        Long appointmentId = asLong(session.get("appointmentId"));
        if (appointmentId == null) return;
        Long appId = applicationStatusMapper.selectAppId(asLong(session.get("candidateId")),
                asLong(session.get("positionId")));
        if (appId == null) return;
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        Object inst = app == null ? null : app.get("instanceId");
        if (inst == null) return;
        // 阶段信息从预约取，避免终审节点永远挂不到阶段上（历史预约无阶段时仍按 refId 幂等）
        Map<String, Object> stage = reviewMapper.selectAppointmentStage(appointmentId);
        Long stageId = stage == null ? null : asLong(stage.get("stageId"));
        String stageName = stage == null || stage.get("stageName") == null
                ? "HR综合面试" : String.valueOf(stage.get("stageName"));
        ProcessStageInstance node = stageInstanceService.getOrCreate(Long.valueOf(String.valueOf(inst)),
                stageId, ProcessStageInstance.TYPE_HR_INTERVIEW, stageName, appointmentId, null);
        stageInstanceService.complete(node.getId(), result, note);
    }

    private Integer toStatusInt(Object value)
    {
        if (value == null) return null;
        try { return Integer.parseInt(String.valueOf(value)); }
        catch (Exception e) { return null; }
    }

    private Map<String, Object> requireSession(Long userId, Long sessionId)
    {
        Map<String, Object> session = reviewMapper.selectSessionBase(sessionId);
        if (session == null || !resolveCompanyId(userId).equals(asLong(session.get("companyId"))))
        {
            throw new ServiceException("面试记录不存在");
        }
        return session;
    }

    /** 只有评估行已落库后才允许确认或调整，避免空报告被终审。 */
    private void requireGeneratedReport(Long sessionId)
    {
        Map<String, Object> detail = reviewMapper.selectReviewDetail(sessionId);
        if (detail == null || detail.get("overallScore") == null)
        {
            throw new ServiceException("面试报告尚未生成，请等待生成完成或重新生成");
        }
    }

    private String normalizeState(String state)
    {
        if (state == null || state.isBlank())
        {
            return null;
        }
        return switch (state.trim())
        {
            case "pending", "confirmed", "rejected" -> state.trim();
            default -> null;
        };
    }

    /** 兼容模型语义键与旧版 1-5 数字键，统一输出数字键给前端评分卡。 */
    private Map<String, Object> normalizeDimensionKeys(Map<?, ?> raw)
    {
        Map<String, Object> normalized = new LinkedHashMap<>();
        if (raw == null)
        {
            return normalized;
        }
        for (Map.Entry<?, ?> entry : raw.entrySet())
        {
            normalized.put(normalizeDimensionKey(String.valueOf(entry.getKey())), entry.getValue());
        }
        return normalized;
    }

    private String normalizeDimensionKey(String key)
    {
        if (key == null)
        {
            return "";
        }
        return switch (key.trim())
        {
            case "professional" -> "1";
            case "communication" -> "2";
            case "problemSolving" -> "3";
            case "cultureFit" -> "4";
            case "potential" -> "5";
            default -> key.trim();
        };
    }

    private Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        return companyId == null ? 1L : companyId;
    }

    private Long asLong(Object value)
    {
        return value == null ? null : Long.valueOf(String.valueOf(value));
    }

    private double round(double value)
    {
        return BigDecimal.valueOf(value).setScale(1, RoundingMode.HALF_UP).doubleValue();
    }
}
