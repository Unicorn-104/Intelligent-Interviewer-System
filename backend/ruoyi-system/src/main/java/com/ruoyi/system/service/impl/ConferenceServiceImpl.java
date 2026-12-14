package com.ruoyi.system.service.impl;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.sql.Timestamp;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Date;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import java.time.DateTimeException;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.core.redis.RedisCache;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.domain.ProcessStageInstance;
import com.ruoyi.enterprise.mapper.ScreeningMapper;
import com.ruoyi.enterprise.service.ITalentPoolService;
import com.ruoyi.enterprise.service.ProcessStageInstanceService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.system.asr.AsrConfigResolver;
import com.ruoyi.system.event.InterviewFinishedEvent;
import com.ruoyi.system.event.InterviewSessionCreatedEvent;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.InterviewReportMapper;
import com.ruoyi.system.service.IConferenceService;
import com.ruoyi.system.service.ILiveKitEgressService;
import com.ruoyi.system.service.storage.RecordingSource;
import com.ruoyi.system.service.storage.RecordingStorageService;

/**
 * 视频会议（面试链路）服务层实现
 *
 * 并发锁顺序约定：候选人(t_tal) -> 场次(t_int_session) -> 预约(t_sch_appointment) -> 面试官时段。
 * 新增路径必须复用对应的 lock 方法并保持该顺序，禁止在持有场次锁后反向更新候选人，避免死锁。
 *
 * @author ruoyi
 */
@Service
public class ConferenceServiceImpl implements IConferenceService
{
    /** 对话角色：AI面试官 */
    private static final int ROLE_AI = 1;
    /** 对话角色：候选人 */
    private static final int ROLE_CANDIDATE = 3;

    /** 参与者角色（t_int_participant_state.pst_role）：面试官/HR */
    private static final int ROLE_INTERVIEWER = 1;
    /** 参与者角色：候选人 */
    private static final int ROLE_CANDIDATE_PARTICIPANT = 2;

    /** 未指定时长时的默认面试时长（分钟） */
    private static final int DEFAULT_INTERVIEW_MINUTES = 45;
    /** 面试时长上限（分钟），避免异常时长把日历/预约时间拉得不可控 */
    private static final int MAX_INTERVIEW_MINUTES = 480;
    /** 面试模式：1-纯AI，2-AI+单面试官，3-AI+多面试官，4-无AI纯人工 */
    private static final int MODE_AI_ONLY = 1;
    private static final int MODE_AI_ONE = 2;
    private static final int MODE_AI_MULTI = 3;
    private static final int MODE_HUMAN_ONLY = 4;
    /** 默认面试模式：AI + 单面试官 */
    private static final int DEFAULT_INTERVIEW_MODE = MODE_AI_ONE;

    /** 录制回放 / 下载签名地址有效期（秒） */
    private static final int RECORDING_URL_TTL_SECONDS = 600;
    /** 录制签名域分隔串，避免与其它业务复用同一 token 密钥时签名可互相替换 */
    private static final String RECORDING_SIGN_DOMAIN = "recording-playback";
    /** 面试问题参考提示：无提纲时按岗位技能生成的提示条数上限 */
    private static final int MAX_QUESTION_HINTS = 6;
    /** 单场面试面试官人数上限，避免一次请求写入过多面试官关联 */
    private static final int MAX_INTERVIEWERS = 20;
    /** 非主面试官允许兜底开启面试的宽限期（毫秒）：预约开始时间后 5 分钟 */
    private static final long START_GRACE_MS = 5 * 60 * 1000L;

    /** 录制码率估算值（Kbps），用于把录制时长换算成存储占用 */
    private static final int RECORDING_BITRATE_KBPS = 1500;
    /** 默认保留天数 / 存储上限（GB） */
    private static final int DEFAULT_KEEP_DAYS = 90;
    private static final int DEFAULT_MAX_STORAGE_GB = 500;

    /** Egress 录制文件在容器内的输出根目录（对应宿主 D:/ruoyi/uploadPath/upload/recording） */
    private static final String EGRESS_OUTPUT_ROOT = "/out";

    /** 录制回放签名密钥，复用登录令牌密钥，配合固定域分隔串防止跨业务复用 */
    @Value("${token.secret}")
    private String tokenSecret;

    @Autowired
    private ConferenceMapper conferenceMapper;

    /** 查看候选人简历/生成面试参考提示时复用人才库既有简历查询能力 */
    @Autowired
    private ITalentPoolService talentPoolService;

    @Autowired
    private TalStatusService talStatusService;

    @Autowired
    private RedisCache redisCache;

    @Autowired
    private ILiveKitEgressService liveKitEgressService;

    @Autowired
    private RecordingStorageService recordingStorage;

    @Autowired
    private AsrConfigResolver asrConfig;

    /** 面试邀约 / 冲突通知通过站内消息投递给主面试官与面试官 */
    @Autowired
    private com.ruoyi.system.service.IImService imService;

    /** 候选人允许提前进入面试的分钟数（默认 5 分钟） */
    @Value("${ruoyi.interview.early-join-minutes:5}")
    private int earlyJoinMinutes;

    /** 面试时间基准时区：入口窗口与自动化任务统一使用该时区 */
    @Value("${ruoyi.interview.zone:Asia/Shanghai}")
    private String interviewZoneId;

    /** 面试预约口径的投递状态推进（旧「已约面」直接更新已废弃，保留字段仅为兼容） */
    @Autowired
    private ScreeningMapper screeningMapper;

    /** 投递状态机：发起第一场正式面试时把「已投递」推进为「招聘中」 */
    @Autowired
    private com.ruoyi.enterprise.service.ApplicationStatusService applicationStatusService;

    @Autowired
    private com.ruoyi.enterprise.mapper.ApplicationStatusMapper applicationStatusMapper;

    /** 阶段节点实例：发起面试时按已通过轮次过滤可选阶段 */
    @Autowired
    private ProcessStageInstanceService processStageInstanceService;

    /** 面试正常结束后发布事件，事务提交后异步生成报告 */
    @Autowired
    private ApplicationEventPublisher eventPublisher;

    /** 候选人报告只读查询 */
    @Autowired
    private InterviewReportMapper interviewReportMapper;

    @Override
    public Map<String, Object> getCurrentSession(Long userId)
    {
        Map<String, Object> ctx = conferenceMapper.selectCurrentSession(userId);
        if (ctx == null || ctx.isEmpty())
        {
            return new LinkedHashMap<>();
        }
        ctx.put("role", userId.equals(toLong(ctx.get("candidateUserId"))) ? "CANDIDATE" : "HR");
        conferenceMapper.ensureMeetingState(toLong(ctx.get("sessionId")));
        decorateInterviewers(ctx, toLong(ctx.get("sessionId")));
        String windowReason = joinWindowReason(ctx);
        ctx.put("joinWindowStart", windowStartText(ctx));
        ctx.put("joinWindowEnd", ctx.get("appointmentEndAt"));
        ctx.put("canRejoin", toInt(ctx.get("status")) <= 1 && windowReason == null);
        return ctx;
    }

    @Override
    public List<Map<String, Object>> listCandidateSchedule(Long userId, String from, String to)
    {
        LocalDate startDate = parseScheduleDate(from, LocalDate.now().withDayOfMonth(1));
        LocalDate endDate = parseScheduleDate(to, startDate.plusMonths(1));
        if (!startDate.isBefore(endDate))
        {
            throw new ServiceException("面试日程日期范围无效");
        }
        if (startDate.plusMonths(3).isBefore(endDate))
        {
            throw new ServiceException("面试日程查询范围不能超过 3 个月");
        }

        Map<String, Object> params = new HashMap<>();
        params.put("userId", userId);
        params.put("from", startDate + " 00:00:00");
        params.put("to", endDate + " 00:00:00");
        return conferenceMapper.selectCandidateSchedule(params);
    }

    @Override
    public Map<String, Object> getSessionContext(Long userId, Long sessionId)
    {
        return requireAccess(userId, sessionId);
    }

    @Override
    public Map<String, Object> verifyRoomToken(String token)
    {
        Map<String, Object> result = new LinkedHashMap<>();
        Map<String, Object> ctx = StringUtils.isEmpty(token) ? null : conferenceMapper.selectSessionByRoomToken(token);
        if (ctx == null || ctx.isEmpty())
        {
            result.put("valid", false);
            result.put("reason", "invalid");
            return result;
        }
        int status = toInt(ctx.get("status"));
        int mode = toInt(ctx.get("mode"));
        String windowReason = joinWindowReason(ctx);
        boolean valid = status <= 1 && windowReason == null;
        result.put("valid", valid);
        result.put("status", status);
        result.put("reason", valid ? null : (status >= 2 ? "finished" : windowReason));
        result.put("mode", mode);
        result.put("modeName", modeName(mode));
        result.put("companyName", ctx.get("companyName"));
        result.put("positionTitle", ctx.get("positionTitle"));
        // 匿名链接不返回候选人姓名，面试官姓名脱敏，避免向未登录访问者泄露 PII
        result.put("interviewerName", maskName(str(ctx.get("interviewerName"))));
        result.put("appointmentStartAt", ctx.get("appointmentStartAt"));
        result.put("appointmentEndAt", ctx.get("appointmentEndAt"));
        result.put("joinWindowStart", windowStartText(ctx));
        result.put("joinWindowEnd", ctx.get("appointmentEndAt"));
        result.put("canJoin", valid);
        result.put("joinReason", windowReason);
        result.put("joinReasonText", joinReasonText(windowReason, status));
        result.put("expiresTip", valid ? "面试结束前均可通过本链接进入" : joinReasonText(windowReason, status));
        return result;
    }

    @Override
    public Map<String, Object> joinByRoomToken(Long userId, String token)
    {
        Map<String, Object> ctx = StringUtils.isEmpty(token) ? null : conferenceMapper.selectSessionByRoomToken(token);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("会议链接无效或已失效");
        }
        if (toInt(ctx.get("status")) >= 2)
        {
            throw new ServiceException("本场面试已结束");
        }
        // 时间窗与预约状态只约束候选人；HR 仍可通过链接提前进入准备，避免影响人工面试。
        if (userId.equals(toLong(ctx.get("candidateUserId"))))
        {
            String windowReason = joinWindowReason(ctx);
            if ("too_early".equals(windowReason))
            {
                throw new ServiceException("面试尚未开始，可在开始前 " + earlyJoinMinutes + " 分钟进入");
            }
            if ("expired".equals(windowReason))
            {
                throw new ServiceException("面试已结束，无法进入");
            }
            if ("cancelled".equals(windowReason))
            {
                throw new ServiceException("该面试安排已取消，无法进入");
            }
            if ("completed".equals(windowReason))
            {
                throw new ServiceException("该面试安排已完成，无法进入");
            }
        }
        return requireAccess(userId, toLong(ctx.get("sessionId")));
    }

    @Override
    @Transactional
    public Map<String, Object> createRoomLink(Long userId, Long peerUserId, Long positionId, Long stageId,
            Integer durationMinutes, Integer mode, List<Long> interviewerIds, String startTime)
    {
        return createRoomLink(userId, peerUserId, positionId, stageId, durationMinutes, mode, interviewerIds,
                startTime, null);
    }

    @Override
    @Transactional
    public Map<String, Object> createRoomLink(Long userId, Long peerUserId, Long positionId, Long stageId,
            Integer durationMinutes, Integer mode, List<Long> interviewerIds, String startTime, Long appointmentId)
    {
        if (peerUserId == null)
        {
            throw new ServiceException("请选择要面试的候选人");
        }
        if (peerUserId.equals(userId))
        {
            throw new ServiceException("不能给本人发起面试");
        }
        Long companyId = resolveCompanyId(userId);
        // 候选人必须属于当前企业，避免拿到其他企业候选人时越权发起面试
        Map<String, Object> talent = conferenceMapper.selectTalentByUserId(peerUserId, companyId);
        if (talent == null || talent.isEmpty())
        {
            throw new ServiceException("该联系人不是本企业候选人，无法发起视频面试");
        }
        Long candidateId = toLong(talent.get("candidateId"));

        if (positionId == null)
        {
            throw new ServiceException("请选择面试岗位");
        }
        Long positionCompanyId = conferenceMapper.selectPositionCompanyId(positionId);
        if (positionCompanyId == null || !positionCompanyId.equals(companyId))
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        // 已进入终态（已录用/未录用）的投递不允许再发起面试
        if (conferenceMapper.countSchedulableApplication(candidateId, positionId) == 0)
        {
            throw new ServiceException("该投递已进入终态（已录用或未录用），无法发起面试");
        }
        // 面试阶段可空；传了就必须属于该岗位的流程模板，且不能是已通过的轮次
        Map<String, Object> stage = findStage(positionId, companyId, stageId);
        if (stage != null && isPassedStage(candidateId, positionId, toLong(stage.get("stageId"))))
        {
            throw new ServiceException("该面试阶段已通过，无需重复发起");
        }

        // 面试方式只接受 1~4；非法值直接报错，避免静默回落成「AI + 单面试官」与前端所选不一致
        if (mode != null && (mode < MODE_AI_ONLY || mode > MODE_HUMAN_ONLY))
        {
            throw new ServiceException("面试方式不合法");
        }
        int interviewMode = mode == null ? DEFAULT_INTERVIEW_MODE : mode;
        // 面试时长：不传用默认值；传了必须在合理区间内，避免 0 或超大值写入预约时间
        if (durationMinutes != null && (durationMinutes < 1 || durationMinutes > MAX_INTERVIEW_MINUTES))
        {
            throw new ServiceException("面试时长需在 1~" + MAX_INTERVIEW_MINUTES + " 分钟之间");
        }
        int duration = durationMinutes == null ? DEFAULT_INTERVIEW_MINUTES : durationMinutes;
        // 新建邀约时按 HR 选定的开始时间写入；从已有预约开始时沿用预约原时间，
        // 允许预约开始时间已经到达或刚刚过去，避免把当前预约误报为重复安排。
        Timestamp appointmentStart = appointmentId == null ? parseInterviewStart(startTime) : null;
        Timestamp appointmentEnd = appointmentStart == null
                ? null : new Timestamp(appointmentStart.getTime() + duration * 60_000L);
        List<Long> selected = normalizeInterviewers(interviewerIds);

        // 锁候选人，串行化同一候选人的并发发起请求，避免同时插入多个活跃场次
        if (conferenceMapper.lockCandidateForUpdate(candidateId) == null)
        {
            throw new ServiceException("候选人不存在，无法发起面试");
        }
        // 开始已有预约时，只允许复用本次明确指定的预约；若还有另一条有效预约，仍然拦截。
        Map<String, Object> active = conferenceMapper.selectActiveAppointment(candidateId, positionId, companyId);
        if (active != null && (appointmentId == null
                || !appointmentId.equals(toLong(active.get("appointmentId")))))
        {
            throw new ServiceException("该候选人在「" + active.get("positionTitle") + "」还有未开始的面试安排（"
                    + active.get("startTime") + "），请先改期或取消后再发起");
        }

        if (appointmentId == null)
        {
            if (selected.size() > 1 && interviewMode == MODE_AI_ONE) interviewMode = MODE_AI_MULTI;
            validateInterviewerCount(interviewMode, selected.size());
            validateInterviewerScope(userId, selected);
        }

        Map<String, Object> appointment;
        if (appointmentId != null)
        {
            appointment = conferenceMapper.selectAppointmentForConference(appointmentId, candidateId, positionId,
                    companyId);
            if (appointment == null || appointment.isEmpty())
            {
                throw new ServiceException("面试安排不存在、已取消或无权访问");
            }
            if (appointment.get("sessionId") != null)
            {
                int sessionStatus = toInt(appointment.get("sessionStatus"));
                if (sessionStatus >= 2)
                {
                    throw new ServiceException("该面试安排已有已结束场次，请重新安排面试");
                }
            }
        }
        else
        {
            // 场次通过 ses_appointment_id 强制关联预约记录（该列 NOT NULL 且唯一）
            // 纯AI 无面试官时，面试官字段回落到发起人，仅用于满足非空约束与发起人权限
            Long sessionInterviewerId = selected.isEmpty() ? userId : selected.get(0);
            appointment = new HashMap<>();
            appointment.put("candidateId", candidateId);
            appointment.put("positionId", positionId);
            appointment.put("interviewerId", sessionInterviewerId);
            appointment.put("durationMinutes", duration);
            appointment.put("startTime", appointmentStart);
            appointment.put("endTime", appointmentEnd);
            putStage(appointment, stage);
            conferenceMapper.insertAppointment(appointment);
        }

        // 从已有预约开始时，预约上已保存的多人名单是权威来源；调用方额外传入的 ID 做并集。
        // 纯AI 模式没有人工面试官，忽略预约名单，避免自动邀约时被「纯AI无需面试官」校验拦截。
        if (appointmentId != null && interviewMode != MODE_AI_ONLY)
        {
            LinkedHashSet<Long> merged = new LinkedHashSet<>(
                    conferenceMapper.selectAppointmentInterviewerIds(appointmentId));
            merged.addAll(selected);
            selected = normalizeInterviewers(new ArrayList<>(merged));
        }
        // 阶段预约已指派多位面试官时自动采用「AI + 多面试官」模式，避免旧客户端仍传 mode=2 被误拦。
        if (selected.size() > 1 && interviewMode == MODE_AI_ONE)
        {
            interviewMode = MODE_AI_MULTI;
        }
        validateInterviewerCount(interviewMode, selected.size());
        validateInterviewerScope(userId, selected);

        Long existingSessionId = toLong(appointment.get("sessionId"));
        boolean newSession = existingSessionId == null;
        Long sessionInterviewerId = selected.isEmpty()
                ? (toLong(appointment.get("interviewerId")) == null ? userId : toLong(appointment.get("interviewerId")))
                : selected.get(0);
        Map<String, Object> session = new HashMap<>();
        session.put("appointmentId", toLong(appointment.get("appointmentId")));
        session.put("candidateId", candidateId);
        session.put("positionId", positionId);
        session.put("interviewerId", sessionInterviewerId);
        session.put("mode", interviewMode);
        // 流程轮次与所选阶段顺序保持一致，未选阶段时按第一轮处理；已有预约沿用原阶段轮次
        Object round = appointment.get("stageOrder");
        session.put("cascadeRound", round == null
                ? (stage == null || stage.get("sortOrder") == null ? 1 : toInt(stage.get("sortOrder")))
                : toInt(round));
        if (!newSession)
        {
            session.put("sessionId", existingSessionId);
        }
        if (newSession)
        {
            conferenceMapper.insertSession(session);
            if (appointmentId != null)
            {
                // 手工从预约发起面试：视为已邀约，避免定时任务重复建场并重复发送
                conferenceMapper.markAutomationStatus(appointmentId, 1, null, 0);
            }
        }

        // 能否发起面试只看「所选岗位」的投递状态（上方 countSchedulableApplication），
        // 候选人全局人才状态已在其他岗位进入终态时不再阻断本岗位面试，仅不再回退推进
        talStatusService.change(candidateId, TalStatusService.TAL_INTERVIEWING,
                List.of(TalStatusService.TAL_NEW, TalStatusService.TAL_SCREENED, TalStatusService.TAL_INTERVIEWING,
                        TalStatusService.TAL_EXAM_PASSED),
                positionId, null, "发起视频面试", userId);
        // HR 发起第一场正式面试：若投递仍为「已投递(0)」，经状态机进入「招聘中(1)」；
        // 多轮/改期/补面/重新发起全程保持招聘中，不再写旧的「已约面」状态码。
        Long appId = applicationStatusMapper.selectAppId(candidateId, positionId);
        if (appId != null)
        {
            Map<String, Object> appRow = applicationStatusMapper.selectApplicationById(appId);
            Object st = appRow == null ? null : appRow.get("status");
            if (st != null && Integer.parseInt(String.valueOf(st)) == 0)
            {
                applicationStatusService.startRecruitment(appId, userId);
            }
        }

        Long sessionId = toLong(session.get("sessionId"));
        String roomId = StringUtils.isEmpty(String.valueOf(appointment.get("roomId")))
                || "null".equals(String.valueOf(appointment.get("roomId")))
                ? "INTERVIEW-" + sessionId : String.valueOf(appointment.get("roomId"));
        String roomToken = StringUtils.isEmpty(String.valueOf(appointment.get("roomToken")))
                || "null".equals(String.valueOf(appointment.get("roomToken")))
                ? "" : String.valueOf(appointment.get("roomToken"));
        if (roomToken.isEmpty())
        {
            roomToken = randomToken();
            saveRoomToken(sessionId, roomId, roomToken);
        }

        // 每位被指派面试官：仅写入场次面试官关联（首位为主面试官），预约统一复用主预约，
        // 避免同一时间给同一候选人生成多条重复行程
        if (!selected.isEmpty())
        {
            // 场次首次创建时写入完整名单；已有场次只补齐新增面试官，不覆盖既有主面试官。
            Set<Long> assigned = new LinkedHashSet<>();
            for (Map<String, Object> item : conferenceMapper.selectSessionInterviewers(sessionId))
            {
                Long assignedId = toLong(item.get("userId"));
                if (assignedId != null) assigned.add(assignedId);
            }
            for (int i = 0; i < selected.size(); i++)
            {
                Long interviewerId = selected.get(i);
                if (interviewerId == null || assigned.contains(interviewerId)) continue;
                Map<String, Object> link = new HashMap<>();
                link.put("sessionId", sessionId);
                link.put("userId", interviewerId);
                link.put("isPrimary", newSession && i == 0 ? 1 : 0);
                conferenceMapper.insertSessionInterviewer(link);
                assigned.add(interviewerId);
            }
        }

        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("roomId", roomId);
        result.put("roomToken", roomToken);
        result.put("token", roomToken);
        result.put("companyName", ctx.get("companyName"));
        result.put("positionTitle", ctx.get("positionTitle"));
        result.put("candidateName", ctx.get("candidateName"));
        result.put("appointmentStartAt", ctx.get("appointmentStartAt"));
        result.put("appointmentEndAt", ctx.get("appointmentEndAt"));
        result.put("durationMinutes", ctx.get("durationMinutes"));
        result.put("mode", ctx.get("mode"));
        result.put("status", ctx.get("status"));
        result.put("interviewers", conferenceMapper.selectSessionInterviewers(sessionId));
        if (newSession && !selected.isEmpty())
        {
            notifyInterviewEntryCards(userId, sessionId, selected, ctx, roomToken);
        }
        // 纯AI 面试没有人工面试官，建场后异步生成面试题目
        if (interviewMode == MODE_AI_ONLY && eventPublisher != null)
        {
            eventPublisher.publishEvent(new InterviewSessionCreatedEvent(sessionId));
        }
        return result;
    }

    /** 解析 HR 选定的面试开始时间；为空时按当前时间，格式非法或早于当前时间直接拒绝 */
    private Timestamp parseInterviewStart(String startTime)
    {
        if (StringUtils.isEmpty(startTime))
        {
            return new Timestamp(System.currentTimeMillis());
        }
        String normalized = startTime.trim().replace('T', ' ');
        if (normalized.length() == 16)
        {
            normalized = normalized + ":00";
        }
        Timestamp start;
        try
        {
            start = Timestamp.valueOf(normalized);
        }
        catch (IllegalArgumentException e)
        {
            throw new ServiceException("面试开始时间格式不正确");
        }
        if (start.before(new Timestamp(System.currentTimeMillis())))
        {
            throw new ServiceException("面试开始时间不能早于当前时间");
        }
        return start;
    }

    @Override
    public List<Map<String, Object>> listInterviewers(Long userId)
    {
        Map<String, Object> params = new HashMap<>();
        params.put("companyId", resolveCompanyId(userId));
        params.put("userId", userId);
        return conferenceMapper.selectCompanyEmployees(params);
    }

    @Override
    public Map<String, Object> joinInterviewer(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if (!"HR".equals(ctx.get("role")))
        {
            throw new ServiceException("仅面试官可加入本次面试");
        }
        // 兼容旧场次：尚无关联记录时补写一条，按 ses_interviewer_id 判定主面试官
        if (!isAssignedInterviewer(userId, sessionId))
        {
            Map<String, Object> link = new HashMap<>();
            link.put("sessionId", sessionId);
            link.put("userId", userId);
            link.put("isPrimary", userId.equals(toLong(ctx.get("interviewerId"))) ? 1 : 0);
            conferenceMapper.insertSessionInterviewer(link);
        }
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("userId", userId);
        params.put("mutedAv", 0);
        conferenceMapper.markSessionInterviewerJoined(params);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("joined", true);
        result.put("interviewers", conferenceMapper.selectSessionInterviewers(sessionId));
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> transferPrimary(Long userId, Long sessionId, Long targetUserId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if (!isPrimaryInterviewer(ctx, userId, sessionId))
        {
            throw new ServiceException("仅主面试官可移交主持人");
        }
        if (targetUserId == null || targetUserId.equals(userId))
        {
            throw new ServiceException("请选择另一位面试官作为移交对象");
        }
        if (!isAssignedInterviewer(targetUserId, sessionId))
        {
            throw new ServiceException("该用户不是本场次面试官");
        }
        conferenceMapper.clearSessionInterviewerPrimary(sessionId);
        Map<String, Object> link = new HashMap<>();
        link.put("sessionId", sessionId);
        link.put("userId", targetUserId);
        link.put("isPrimary", 1);
        conferenceMapper.insertSessionInterviewer(link);
        conferenceMapper.updateSessionPrimaryInterviewer(sessionId, targetUserId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("primaryInterviewerId", targetUserId);
        result.put("interviewers", conferenceMapper.selectSessionInterviewers(sessionId));
        return result;
    }

    /**
     * 面试官ID去重、剔除空值并校验人数上限
     */
    private List<Long> normalizeInterviewers(List<Long> interviewerIds)
    {
        LinkedHashSet<Long> set = new LinkedHashSet<>();
        if (interviewerIds != null)
        {
            for (Long id : interviewerIds)
            {
                if (id != null)
                {
                    set.add(id);
                }
            }
        }
        if (set.size() > MAX_INTERVIEWERS)
        {
            throw new ServiceException("单场面试最多选择" + MAX_INTERVIEWERS + "位面试官");
        }
        return new ArrayList<>(set);
    }

    /**
     * 按面试模式校验面试官人数（模式严格联动人数）
     */
    private void validateInterviewerCount(int mode, int count)
    {
        switch (mode)
        {
            case MODE_AI_ONLY:
                if (count != 0)
                {
                    throw new ServiceException("纯AI面试无需选择面试官");
                }
                break;
            case MODE_AI_ONE:
                if (count != 1)
                {
                    throw new ServiceException("AI + 单面试官模式需选择 1 位面试官");
                }
                break;
            case MODE_AI_MULTI:
                if (count < 2)
                {
                    throw new ServiceException("AI + 多面试官模式需选择至少 2 位面试官");
                }
                break;
            case MODE_HUMAN_ONLY:
                if (count < 1)
                {
                    throw new ServiceException("无AI纯人工模式需选择至少 1 位面试官");
                }
                break;
            default:
                break;
        }
    }

    /**
     * 校验所选面试官均属于发起人所在企业（与面试官选择器数据源保持一致）
     */
    private void validateInterviewerScope(Long userId, List<Long> selected)
    {
        if (selected.isEmpty())
        {
            return;
        }
        LinkedHashSet<Long> allowed = new LinkedHashSet<>();
        for (Map<String, Object> item : listInterviewers(userId))
        {
            allowed.add(toLong(item.get("userId")));
        }
        for (Long interviewerId : selected)
        {
            if (!allowed.contains(interviewerId))
            {
                throw new ServiceException("所选面试官不属于当前企业，无法指派");
            }
        }
    }

    /**
     * 当前用户收到的面试邀约通知（消息中心「面试预约通知」系统会话）
     */
    @Override
    public List<Map<String, Object>> listInterviewerNotices(Long userId)
    {
        return conferenceMapper.selectInterviewerNotices(userId);
    }

    /**
     * 面试官回应邀约：接受（1）或拒绝（2）被指派。
     * 接受前先检测本人已确认的其他面试是否与本场时间重叠，冲突时不写入接受状态，
     * 由前端提示面试官是否通知主面试官改期或换人。
     */
    @Override
    public Map<String, Object> respondInterviewNotice(Long userId, Long sessionId, boolean accept)
    {
        if (!isAssignedInterviewer(userId, sessionId))
        {
            throw new ServiceException("您不是本场次面试官，无法回应邀约");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("conflict", false);
        if (accept)
        {
            List<Map<String, Object>> conflicts = conferenceMapper.selectInterviewerConflicts(sessionId, userId);
            if (!conflicts.isEmpty())
            {
                result.put("conflict", true);
                result.put("conflicts", conflicts);
                return result;
            }
        }
        int acceptStatus = accept ? 1 : 2;
        conferenceMapper.updateInterviewerAcceptStatus(sessionId, userId, acceptStatus);
        result.put("acceptStatus", acceptStatus);
        return result;
    }

    /**
     * 面试官把时间冲突反馈给主面试官（主面试官据此改期或更换面试官）
     */
    @Override
    public Map<String, Object> notifyPrimaryConflict(Long userId, Long sessionId, String remark)
    {
        if (!isAssignedInterviewer(userId, sessionId))
        {
            throw new ServiceException("您不是本场次面试官，无法提交冲突反馈");
        }
        Long primaryId = conferenceMapper.selectPrimaryInterviewerId(sessionId);
        if (primaryId == null)
        {
            throw new ServiceException("本场面试暂未指定主面试官，无法通知");
        }
        if (primaryId.equals(userId))
        {
            throw new ServiceException("您是本场主面试官，请直接改期或更换面试官");
        }
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        StringBuilder text = new StringBuilder();
        text.append("【面试时间冲突】面试官 ").append(interviewerName(sessionId, userId))
                .append(" 反馈「").append(ctx.get("positionTitle")).append("」的面试（")
                .append(ctx.get("appointmentStartAt")).append("，候选人：")
                .append(ctx.get("candidateName")).append("）与其已有安排冲突，请改期或更换面试官。");
        for (Map<String, Object> conflict : conferenceMapper.selectInterviewerConflicts(sessionId, userId))
        {
            text.append("\n冲突场次：").append(conflict.get("positionTitle"))
                    .append("（").append(conflict.get("startTime")).append("-")
                    .append(conflict.get("endTime")).append("）");
        }
        if (!StringUtils.isEmpty(remark))
        {
            text.append("\n说明：").append(remark.trim());
        }
        sendNotice(userId, primaryId, text.toString());
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("primaryInterviewerId", primaryId);
        result.put("message", "已通知主面试官处理时间冲突");
        return result;
    }

    /**
     * 主面试官更换本场面试官：按提交名单增删，新加入的面试官重新收到担任面试官的确认邀约
     */
    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> replaceSessionInterviewers(Long userId, Long sessionId, List<Long> interviewerIds)
    {
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        if (!canManageSchedule(userId, ctx, sessionId))
        {
            throw new ServiceException("仅主面试官或本企业 HR 可更换面试官");
        }
        if (toInt(ctx.get("status")) >= 2)
        {
            throw new ServiceException("本场面试已结束，无法更换面试官");
        }
        List<Long> selected = normalizeInterviewers(interviewerIds);
        validateInterviewerCount(toInt(ctx.get("mode")), selected.size());
        validateInterviewerScope(userId, selected);

        LinkedHashSet<Long> keeping = new LinkedHashSet<>(selected);
        for (Map<String, Object> item : conferenceMapper.selectSessionInterviewers(sessionId))
        {
            Long oldId = toLong(item.get("userId"));
            if (oldId != null && !keeping.contains(oldId))
            {
                conferenceMapper.deleteSessionInterviewer(sessionId, oldId);
            }
        }
        List<Long> added = new ArrayList<>();
        for (int i = 0; i < selected.size(); i++)
        {
            Long id = selected.get(i);
            if (!isAssignedInterviewer(id, sessionId))
            {
                added.add(id);
            }
            Map<String, Object> link = new HashMap<>();
            link.put("sessionId", sessionId);
            link.put("userId", id);
            link.put("isPrimary", i == 0 ? 1 : 0);
            conferenceMapper.insertSessionInterviewer(link);
        }
        // 纯 AI 模式没有面试官，只需清空名单
        if (!selected.isEmpty())
        {
            conferenceMapper.updateSessionPrimaryInterviewer(sessionId, selected.get(0));
            conferenceMapper.updateAppointmentInterviewer(toLong(ctx.get("appointmentId")), selected.get(0));
            for (Long id : selected)
            {
                if (!id.equals(selected.get(0)))
                {
                    sendNotice(userId, id, interviewNoticeText(ctx));
                }
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("message", added.isEmpty() ? "面试官已更新" : "已更换面试官并发送确认邀约");
        result.put("interviewers", conferenceMapper.selectSessionInterviewers(sessionId));
        return result;
    }

    /**
     * 主面试官改期后重新通知面试官确认新时间（重置接受状态）
     */
    @Override
    public Map<String, Object> remindSessionInterviewers(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        if (!canManageSchedule(userId, ctx, sessionId))
        {
            throw new ServiceException("仅主面试官或本企业 HR 可通知面试官");
        }
        if (toInt(ctx.get("status")) >= 2)
        {
            throw new ServiceException("本场面试已结束，无法通知面试官");
        }
        conferenceMapper.resetInterviewerAcceptStatus(sessionId, userId);
        int notified = 0;
        for (Map<String, Object> item : conferenceMapper.selectSessionInterviewers(sessionId))
        {
            Long id = toLong(item.get("userId"));
            if (id != null && !id.equals(userId))
            {
                sendNotice(userId, id, interviewNoticeText(ctx));
                notified++;
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("notified", notified);
        result.put("message", notified == 0 ? "本场没有其他面试官需要通知" : "已通知 " + notified + " 位面试官确认面试时间");
        return result;
    }

    /** 场次创建后给发起人以外的已指派面试官发送可直接入会的入口卡片。 */
    private void notifyInterviewEntryCards(Long senderId, Long sessionId, List<Long> selected,
            Map<String, Object> ctx, String roomToken)
    {
        if (imService == null) return;
        String text = "【面试邀请·" + ctx.get("positionTitle") + "】"
                + ctx.get("companyName") + " 候选人：" + ctx.get("candidateName")
                + "，面试已开始。请点击链接进入：/conference-join?token=" + roomToken;
        for (Long interviewerId : selected)
        {
            if (interviewerId != null && !interviewerId.equals(senderId))
            {
                try
                {
                    sendNotice(senderId, interviewerId, text);
                }
                catch (Exception ignored)
                {
                    // 入口卡片失败不阻断面试场次创建，面试官仍可从日程进入。
                }
            }
        }
    }

    /** 面试官确认邀约的提示文案（含岗位、候选人、时间） */
    private String interviewNoticeText(Map<String, Object> ctx)
    {
        return "【面试邀约】您被安排为「" + ctx.get("positionTitle") + "」的面试官，候选人："
                + ctx.get("candidateName") + "，时间：" + ctx.get("appointmentStartAt")
                + "，请在消息中心「面试预约通知」中确认是否担任面试官。";
    }

    /** 以当前用户身份给指定用户发送一条站内文本消息 */
    private void sendNotice(Long senderId, Long receiverId, String text)
    {
        if (imService == null || receiverId == null) return;
        com.ruoyi.system.domain.ImMessage message = new com.ruoyi.system.domain.ImMessage();
        message.setType(1);
        message.setContent(text.length() > 1000 ? text.substring(0, 1000) : text);
        imService.sendMessage(message, senderId, receiverId);
    }

    /** 场次内某面试官的展示名称 */
    private String interviewerName(Long sessionId, Long userId)
    {
        for (Map<String, Object> item : conferenceMapper.selectSessionInterviewers(sessionId))
        {
            if (userId.equals(toLong(item.get("userId"))))
            {
                return String.valueOf(item.get("userName"));
            }
        }
        return "该面试官";
    }

    /** 是否可管理本场面试安排：主面试官本人或该场次所属企业的 HR */
    private boolean canManageSchedule(Long userId, Map<String, Object> ctx, Long sessionId)
    {
        if (isPrimaryInterviewer(ctx, userId, sessionId))
        {
            return true;
        }
        Long companyId = conferenceMapper.selectCompanyIdByUser(userId);
        return companyId != null && companyId.equals(toLong(ctx.get("companyId")));
    }

    @Override
    public List<Map<String, Object>> listCandidatePositions(Long userId, Long peerUserId)
    {
        if (peerUserId == null)
        {
            return new ArrayList<>();
        }
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> params = new HashMap<>();
        params.put("peerUserId", peerUserId);
        params.put("companyId", companyId);
        List<Map<String, Object>> positions = conferenceMapper.selectCandidatePositionsByPeer(params);
        // 附带每个岗位流程模板的阶段列表，供发起面试时选择阶段并按阶段带出默认设置；
        // 已通过的轮次从可选项中剔除，避免对已完成阶段重复发起面试
        for (Map<String, Object> position : positions)
        {
            Map<String, Object> stageParams = new HashMap<>();
            stageParams.put("positionId", position.get("positionId"));
            stageParams.put("companyId", companyId);
            List<Map<String, Object>> stages = conferenceMapper.selectStagesByPosition(stageParams);
            Set<Long> passed = passedStageIds(position.get("instanceId"));
            if (!passed.isEmpty())
            {
                stages = stages.stream()
                        .filter(stage -> !passed.contains(toLong(stage.get("stageId"))))
                        .toList();
            }
            position.put("stages", stages);
        }
        return positions;
    }

    /** 投递流程实例中已通过（result=1）的节点阶段ID；无实例或节点未绑阶段时返回空集 */
    private Set<Long> passedStageIds(Object instanceIdValue)
    {
        Set<Long> passed = new LinkedHashSet<>();
        Long instanceId = toLong(instanceIdValue);
        if (instanceId == null)
        {
            return passed;
        }
        for (ProcessStageInstance node : processStageInstanceService.listNodes(instanceId))
        {
            if (node.getStageId() != null && node.getResult() != null
                    && node.getResult() == ProcessStageInstance.RESULT_PASS)
            {
                passed.add(node.getStageId());
            }
        }
        return passed;
    }

    @Override
    public Map<String, Object> getWaitingRoom(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        List<Map<String, Object>> participants = conferenceMapper.selectParticipantStates(sessionId);
        Map<String, Object> self = null;
        Map<String, Object> peer = null;
        for (Map<String, Object> item : participants)
        {
            if (userId.equals(toLong(item.get("userId"))))
            {
                self = item;
            }
            else
            {
                peer = item;
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("sessionStatus", ctx.get("status"));
        result.put("role", ctx.get("role"));
        result.put("self", self == null ? new LinkedHashMap<>() : self);
        result.put("peer", peer == null ? new LinkedHashMap<>() : peer);
        result.put("peerReady", peer != null && toInt(peer.get("ready")) == 1);
        result.put("peerName", peer == null ? null : peer.get("userName"));
        result.put("selfReady", self != null && toInt(self.get("ready")) == 1);
        result.put("participants", participants);
        return result;
    }

    @Override
    public Map<String, Object> reportParticipantState(Long userId, Long sessionId, Map<String, Object> body)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("userId", userId);
        params.put("role", "CANDIDATE".equals(ctx.get("role")) ? ROLE_CANDIDATE_PARTICIPANT : ROLE_INTERVIEWER);
        params.put("camStatus", toInt(body.get("camStatus")));
        params.put("micStatus", toInt(body.get("micStatus")));
        params.put("speakerStatus", toInt(body.get("speakerStatus")));
        params.put("netStatus", toInt(body.get("netStatus")));
        params.put("rttMs", body.get("rttMs") == null ? null : toInt(body.get("rttMs")));
        params.put("bandwidthKbps", body.get("bandwidthKbps") == null ? null : toInt(body.get("bandwidthKbps")));
        params.put("riskFlag", toInt(body.get("riskFlag")));
        params.put("ready", toInt(body.get("ready")));
        Object devices = body.get("deviceIds");
        if (devices != null)
        {
            params.put("deviceJson", JSON.toJSONString(devices));
        }
        conferenceMapper.upsertParticipantState(params);
        return getWaitingRoom(userId, sessionId);
    }

    @Override
    public Map<String, Object> reportEnvironmentCheck(Long userId, Long sessionId, Map<String, Object> body)
    {
        requireAccess(userId, sessionId);
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("camStatus", toInt(body.get("camStatus")));
        params.put("micStatus", toInt(body.get("micStatus")));
        params.put("speakerStatus", toInt(body.get("speakerStatus")));
        params.put("netStatus", toInt(body.get("netStatus")));
        params.put("rttMs", body.get("rttMs") == null ? null : toInt(body.get("rttMs")));
        params.put("bandwidthKbps", body.get("bandwidthKbps") == null ? null : toInt(body.get("bandwidthKbps")));
        params.put("riskFlag", toInt(body.get("riskFlag")));
        Object devices = body.get("deviceIds");
        if (devices != null)
        {
            params.put("deviceJson", JSON.toJSONString(devices));
        }
        conferenceMapper.updateEnvironmentCheck(params);
        return meetingState(sessionId);
    }

    @Override
    public Map<String, Object> submitConsent(Long userId, Long sessionId, Integer consent)
    {
        requireParticipant(userId, sessionId, true);
        if (consent == null || (consent != 1 && consent != 2))
        {
            throw new ServiceException("同意状态仅支持 1-同意 / 2-拒绝");
        }
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("consent", consent);
        conferenceMapper.updateConsent(params);
        return getSessionContext(userId, sessionId);
    }

    @Override
    @Transactional
    public Map<String, Object> startSession(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        assertCandidateWindow(ctx);
        if (toInt(ctx.get("consent")) != 1)
        {
            throw new ServiceException("候选人尚未同意面试录制告知");
        }
        if ("HR".equals(ctx.get("role")))
        {
            // 主面试官可随时开启；非主面试官须等到预约开始时间 5 分钟后兜底开启
            assertPrimaryOrGrace(ctx, userId, sessionId, "开启");
        }
        // 与结束/异常终止共用场次行锁，锁后重新判断状态，避免并发状态迁移覆盖
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> latest = conferenceMapper.selectSessionContext(sessionId);
        int status = toInt(latest.get("status"));
        if (status == 2 || status == 3)
        {
            throw new ServiceException("本场面试已结束，无法开始");
        }
        if (status == 0 && conferenceMapper.startSession(sessionId) != 1)
        {
            throw new ServiceException("面试状态已变化，请刷新后重试");
        }
        // 纯AI 面试开考时兜底补题：建场时的异步出题失败或场次由其他入口创建时仍能拿到题目
        if (toInt(latest.get("mode")) == MODE_AI_ONLY && eventPublisher != null)
        {
            eventPublisher.publishEvent(new InterviewSessionCreatedEvent(sessionId));
        }
        return getSessionContext(userId, sessionId);
    }

    @Override
    public Map<String, Object> getProgress(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        assertCandidateStarted(ctx);
        Map<String, Object> state = meetingState(sessionId);
        // 题目总数实时统计：异步自动出题晚于会议状态创建时也能正确显示
        int total = conferenceMapper.countOutlineQuestions(sessionId);
        int answered = toInt(state.get("answeredCount"));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sessionId", sessionId);
        result.put("sessionStatus", state.get("sessionStatus"));
        result.put("totalQuestionNo", total);
        result.put("answeredCount", answered);
        result.put("currentQuestionNo", total > 0 ? Math.min(answered + 1, total) : answered + 1);
        result.put("elapsedSeconds", state.get("elapsedSeconds"));
        result.put("remainingSeconds", state.get("remainingSeconds"));
        result.put("takeover", state.get("takeover"));
        result.put("takeoverReason", state.get("takeoverReason"));
        if (total > 0 && answered < total)
        {
            Map<String, Object> params = new HashMap<>();
            params.put("sessionId", sessionId);
            params.put("offset", answered);
            result.put("question", conferenceMapper.selectOutlineAt(params));
        }
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> submitAnswer(Long userId, Long sessionId, Map<String, Object> body)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, true);
        assertCandidateStarted(ctx);
        String content = str(body.get("content"));
        if (StringUtils.isEmpty(content))
        {
            throw new ServiceException("作答内容不能为空");
        }
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("order", conferenceMapper.selectNextDialogueOrder(sessionId));
        params.put("role", ROLE_CANDIDATE);
        params.put("type", body.get("answerType") == null ? 1 : toInt(body.get("answerType")));
        params.put("content", content);
        conferenceMapper.insertDialogue(params);
        conferenceMapper.incrementAnswered(sessionId);
        return getProgress(userId, sessionId);
    }

    @Override
    public Map<String, Object> updateMedia(Long userId, Long sessionId, Map<String, Object> body)
    {
        requireAccess(userId, sessionId);
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("micEnabled", toSwitch(body.get("microphoneEnabled")));
        params.put("camEnabled", toSwitch(body.get("cameraEnabled")));
        params.put("speakerVolume", body.get("speakerVolume") == null ? null : toInt(body.get("speakerVolume")));
        Object devices = body.get("deviceIds");
        if (devices != null)
        {
            params.put("deviceJson", JSON.toJSONString(devices));
        }
        conferenceMapper.updateMediaState(params);
        return meetingState(sessionId);
    }

    @Override
    public Map<String, Object> heartbeat(Long userId, Long sessionId)
    {
        requireAccess(userId, sessionId);
        conferenceMapper.touchHeartbeat(sessionId);
        Map<String, Object> state = meetingState(sessionId);
        state.put("serverTime", DateUtils.parseDateToStr(DateUtils.YYYY_MM_DD_HH_MM_SS, DateUtils.getNowDate()));
        return state;
    }

    @Override
    public List<Map<String, Object>> getCaptions(Long userId, Long sessionId, Long afterSequence, Integer limit)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        // 实时字幕仅参与者可见；场次结束后允许同企业观察者补读
        if ("OBSERVER".equals(ctx.get("role")) && toInt(ctx.get("status")) < 2)
        {
            throw new ServiceException("无权查看实时字幕");
        }
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("afterSequence", afterSequence == null ? 0L : afterSequence);
        params.put("limit", normalizeLimit(limit, 50));
        return conferenceMapper.selectCaptions(params);
    }

    @Override
    public Map<String, Object> getAsrStatus(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        int mode = toInt(ctx.get("mode"));
        int status = toInt(ctx.get("status"));
        boolean aiInterview = mode >= MODE_AI_ONLY && mode <= MODE_AI_MULTI;
        String reason = null;
        if (!aiInterview)
        {
            reason = "该面试未启用 AI 实时字幕";
        }
        else if (status >= 2)
        {
            reason = "面试已结束";
        }
        else if (!asrConfig.isReady())
        {
            reason = asrConfig.unavailableReason();
        }
        Map<String, Object> result = new HashMap<>();
        result.put("enabled", reason == null);
        result.put("reason", reason);
        result.put("mode", mode);
        result.put("aiInterview", aiInterview);
        result.put("provider", asrConfig.provider());
        result.put("sampleRate", 16000);
        result.put("channels", 1);
        result.put("format", "pcm16le");
        return result;
    }

    @Override
    public Map<String, Object> issueAsrTicket(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        int mode = toInt(ctx.get("mode"));
        int status = toInt(ctx.get("status"));
        if (mode < MODE_AI_ONLY || mode > MODE_AI_MULTI)
        {
            throw new ServiceException("该面试未启用 AI 实时字幕");
        }
        if (status >= 2)
        {
            throw new ServiceException("面试已结束，无法开启实时字幕");
        }
        if (!asrConfig.isReady())
        {
            throw new ServiceException(asrConfig.unavailableReason());
        }
        String role = String.valueOf(ctx.get("role"));
        if (!"CANDIDATE".equals(role) && !"HR".equals(role))
        {
            throw new ServiceException("当前角色不可发送语音字幕");
        }
        String ticket = UUID.randomUUID().toString().replace("-", "");
        Map<String, Object> payload = new HashMap<>();
        payload.put("sessionId", sessionId);
        payload.put("userId", userId);
        payload.put("role", role);
        redisCache.setCacheObject(ASR_TICKET_CACHE_PREFIX + ticket, JSON.toJSONString(payload), 60,
                TimeUnit.SECONDS);

        Map<String, Object> result = new HashMap<>();
        result.put("ticket", ticket);
        result.put("wsPath", "/ws/conference-asr");
        result.put("expiresInSeconds", 60);
        result.put("sampleRate", 16000);
        result.put("channels", 1);
        result.put("format", "pcm16le");
        result.put("provider", asrConfig.provider());
        return result;
    }

    @Override
    @Transactional
    public int appendAsrCaption(Long sessionId, String role, String content)
    {
        if (StringUtils.isEmpty(content))
        {
            return 0;
        }
        String text = content.trim();
        if (text.length() > 2000)
        {
            text = text.substring(0, 2000);
        }
        if (text.length() == 0)
        {
            return 0;
        }
        // 同一场次的两位发言人可能并发写入，锁定场次行后再取下一个序号，避免序号冲突
        conferenceMapper.lockSessionForUpdate(sessionId);
        Integer nextOrder = conferenceMapper.selectNextDialogueOrder(sessionId);
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("order", nextOrder == null ? 1 : nextOrder);
        params.put("role", "HR".equals(role) ? 2 : ROLE_CANDIDATE);
        params.put("type", 1);
        params.put("content", text);
        params.put("intent", "asr");
        conferenceMapper.insertDialogue(params);
        Object id = params.get("id");
        return id == null ? 0 : toInt(id);
    }

    @Override
    public List<Map<String, Object>> getCopilot(Long userId, Long sessionId, Integer afterSequence, Integer limit)
    {
        requireAccess(userId, sessionId);
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("afterSequence", afterSequence == null ? 0 : afterSequence);
        params.put("limit", normalizeLimit(limit, 20));
        return conferenceMapper.selectCopilot(params);
    }

    @Override
    public List<Map<String, Object>> getQuestionHints(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        List<Map<String, Object>> hints = new ArrayList<>();
        List<Map<String, Object>> outline = conferenceMapper.selectOutlineQuestions(sessionId);
        if (outline != null && !outline.isEmpty())
        {
            outline.forEach(item -> item.put("source", "outline"));
            hints.addAll(outline);
        }
        else
        {
            // 本场次暂无面试提纲时，优先按候选人简历生成个性化提问，其次按岗位技能生成
            Long candidateId = toLong(ctx.get("candidateId"));
            if (candidateId != null)
            {
                Map<String, Object> resume = talentPoolService.getTalentResume(userId, candidateId);
                appendProjectHints(hints, resume == null ? null : resume.get("projectList"));
                appendSkillHints(hints, resume == null ? null : resume.get("skills"), "简历技能考察");
            }
            if (hints.isEmpty())
            {
                appendSkillHints(hints, ctx.get("positionSkills"), "岗位技能考察");
            }
        }
        return applyHintPreference(hints, userId, toLong(ctx.get("companyId")));
    }

    /** 面试官采纳 / 忽略某条参考提示，用于偏好学习 */
    @Override
    public Map<String, Object> handleHintFeedback(Long userId, Long sessionId, Map<String, Object> body)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        if (!"HR".equals(ctx.get("role")))
        {
            throw new ServiceException("仅面试官可反馈问题提示");
        }
        String hintKey = str(body.get("hintKey"));
        String action = str(body.get("action"));
        if (StringUtils.isEmpty(hintKey))
        {
            throw new ServiceException("提示标识不能为空");
        }
        if (!"adopt".equals(action) && !"ignore".equals(action))
        {
            throw new ServiceException("反馈动作仅支持 adopt / ignore");
        }
        Long companyId = toLong(ctx.get("companyId"));
        if (companyId == null)
        {
            companyId = resolveCompanyId(userId);
        }
        Map<String, Object> params = new HashMap<>();
        params.put("userId", userId);
        params.put("companyId", companyId);
        params.put("hintKey", hintKey);
        if ("adopt".equals(action))
        {
            conferenceMapper.upsertHintUsed(params);
        }
        else
        {
            conferenceMapper.upsertHintIgnored(params);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("hintKey", hintKey);
        result.put("action", action);
        return result;
    }

    @Override
    public Map<String, Object> handleCopilot(Long userId, Long sessionId, Long id, String action, String content)
    {
        requireParticipant(userId, sessionId, false);
        Map<String, Object> item = conferenceMapper.selectCopilotById(id);
        if (item == null || item.isEmpty() || !sessionId.equals(toLong(item.get("sessionId"))))
        {
            throw new ServiceException("提词器建议不存在");
        }
        int status;
        String adopted = null;
        if ("adopt".equals(action))
        {
            status = 1;
        }
        else if ("edit".equals(action))
        {
            if (StringUtils.isEmpty(content))
            {
                throw new ServiceException("请填写编辑后的内容");
            }
            status = 2;
            adopted = content;
        }
        else if ("ignore".equals(action))
        {
            status = 3;
        }
        else
        {
            throw new ServiceException("不支持的处理动作：" + action);
        }
        Map<String, Object> params = new HashMap<>();
        params.put("id", id);
        params.put("status", status);
        params.put("adoptedContent", adopted);
        conferenceMapper.handleCopilot(params);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("id", id);
        result.put("status", status);
        result.put("adoptedContent", adopted);
        return result;
    }

    @Override
    public Map<String, Object> takeover(Long userId, Long sessionId, String action, String reason)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if (!"HR".equals(ctx.get("role")))
        {
            throw new ServiceException("仅面试官可执行接管操作");
        }
        if (!"start".equals(action) && !"end".equals(action))
        {
            throw new ServiceException("接管动作仅支持 start / end");
        }
        int takeover = "start".equals(action) ? 1 : 0;
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("takeover", takeover);
        params.put("reason", reason);
        conferenceMapper.updateTakeover(params);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("takeover", takeover);
        result.put("reason", reason);
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> finishSession(Long userId, Long sessionId, String endReason)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if ("HR".equals(ctx.get("role")))
        {
            assertPrimaryOrGrace(ctx, userId, sessionId, "结束");
        }
        // 与开始/异常终止共用场次行锁，锁后重新判断状态，避免终态被并发覆盖
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> latest = conferenceMapper.selectSessionContext(sessionId);
        int status = toInt(latest.get("status"));
        if (status == 3)
        {
            throw new ServiceException("本场面试已异常终止，无法正常结束");
        }
        if (status != 2)
        {
            // 会议结束时收敛仍在进行的录制（停止 Egress 并回填状态），避免录制记录永远停在「录制中」
            settleActiveRecording(latest, sessionId, false);
            Map<String, Object> params = new HashMap<>();
            params.put("sessionId", sessionId);
            params.put("status", 2);
            if (conferenceMapper.finishSession(params) != 1)
            {
                throw new ServiceException("面试状态已变化，请刷新后重试");
            }
            // 事务提交后异步生成报告；重复结束不重复触发，补偿任务负责遗漏场次
            eventPublisher.publishEvent(new InterviewFinishedEvent(sessionId));
        }
        Map<String, Object> result = buildSessionResult(sessionId);
        result.put("endReason", StringUtils.isEmpty(endReason) ? "normal" : endReason);
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> abortSession(Long userId, Long sessionId, String reason)
    {
        requireParticipant(userId, sessionId, false);
        // 与开始/结束共用场次行锁，锁后重新判断状态，避免终态被并发覆盖
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> abortCtx = conferenceMapper.selectSessionContext(sessionId);
        int status = toInt(abortCtx.get("status"));
        if (status == 2)
        {
            throw new ServiceException("本场面试已正常结束，无法异常终止");
        }
        if (status != 3)
        {
            settleActiveRecording(abortCtx, sessionId, true);
            if (conferenceMapper.abortSession(sessionId) != 1)
            {
                throw new ServiceException("面试状态已变化，请刷新后重试");
            }
            Map<String, Object> params = new HashMap<>();
            params.put("sessionId", sessionId);
            // 已持有场次行锁，与 ASR 字幕共用同一把锁，避免对话序号并发冲突
            params.put("order", conferenceMapper.selectNextDialogueOrder(sessionId));
            params.put("role", ROLE_AI);
            params.put("type", 3);
            params.put("intent", "abnormal_termination");
            params.put("content", "【系统】面试异常终止（" + ("offline".equals(reason) ? "断网超过 30 秒" : "超过 2 分钟未检测到有效语音")
                    + "），已标记异常终止并通知 HR 人工复核。");
            conferenceMapper.insertDialogue(params);
        }
        Map<String, Object> result = buildSessionResult(sessionId);
        result.put("abortReason", StringUtils.isEmpty(reason) ? "silence" : reason);
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> finishBySystem(Long sessionId, String endReason)
    {
        // 无用户上下文：定时任务在预约结束后收口纯AI场次，与 finishSession 共用行锁与报告事件
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> latest = conferenceMapper.selectSessionContext(sessionId);
        if (latest == null || latest.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        int status = toInt(latest.get("status"));
        if (status == 0 || status == 1)
        {
            settleActiveRecording(latest, sessionId, false);
            Map<String, Object> params = new HashMap<>();
            params.put("sessionId", sessionId);
            params.put("status", 2);
            if (conferenceMapper.finishSession(params) != 1)
            {
                throw new ServiceException("面试状态已变化，请刷新后重试");
            }
            eventPublisher.publishEvent(new InterviewFinishedEvent(sessionId));
        }
        Map<String, Object> result = buildSessionResult(sessionId);
        result.put("endReason", StringUtils.isEmpty(endReason) ? "auto_finish" : endReason);
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void abortByAppointment(Long appointmentId, String reason)
    {
        Long sessionId = conferenceMapper.selectActiveSessionIdByAppointment(appointmentId);
        if (sessionId == null)
        {
            return;
        }
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        int status = toInt(ctx.get("status"));
        if (status != 0 && status != 1)
        {
            return;
        }
        settleActiveRecording(ctx, sessionId, true);
        if (conferenceMapper.abortSession(sessionId) != 1)
        {
            return;
        }
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("order", conferenceMapper.selectNextDialogueOrder(sessionId));
        params.put("role", ROLE_AI);
        params.put("type", 3);
        params.put("intent", "appointment_invalid");
        params.put("content", "【系统】面试安排已取消或失效，场次已终止。");
        conferenceMapper.insertDialogue(params);
    }

    @Override
    public Map<String, Object> getSessionResult(Long userId, Long sessionId)
    {
        requireAccess(userId, sessionId);
        return buildSessionResult(sessionId);
    }

    @Override
    public Map<String, Object> getSessionReport(Long userId, Long sessionId)
    {
        requireAccess(userId, sessionId);
        Map<String, Object> result = buildSessionResult(sessionId);
        if (!"ready".equals(result.get("reportStatus")))
        {
            return result;
        }
        Map<String, Object> report = interviewReportMapper.selectCandidateReport(sessionId);
        if (report == null)
        {
            // 评估行缺失（历史脏数据）时退回「生成中」，由补偿任务收敛
            result.put("reportStatus", "generating");
            return result;
        }
        result.put("overallScore", report.get("overallScore"));
        result.put("dimensionScores", candidateDimensionScores(report.get("dimensionScores")));
        result.put("summary", report.get("summary"));
        result.put("recommendation", report.get("recommendation"));
        result.put("readyAt", report.get("readyAt"));
        return result;
    }

    @Override
    public List<Map<String, Object>> getPreviousSessionReviews(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireAccess(userId, sessionId);
        Long candidateId = toLong(ctx.get("candidateId"));
        Long positionId = toLong(ctx.get("positionId"));
        if (candidateId == null || positionId == null)
        {
            return new ArrayList<>();
        }
        List<Map<String, Object>> reviews = conferenceMapper.selectPreviousSessionReviews(sessionId, candidateId, positionId);
        // 往轮评估摘要属于企业内部资料，候选人仅返回时间与分数，避免泄露 AI 结论与建议
        if (!"CANDIDATE".equals(ctx.get("role")))
        {
            return reviews;
        }
        List<Map<String, Object>> masked = new ArrayList<>();
        for (Map<String, Object> item : reviews)
        {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("sessionId", item.get("sessionId"));
            row.put("startAt", item.get("startAt"));
            row.put("overallScore", item.get("overallScore"));
            masked.add(row);
        }
        return masked;
    }

    /** 候选人视图只暴露五维分数，剔除模型引用原文证据 */
    private Map<String, Object> candidateDimensionScores(Object raw)
    {
        Map<String, Object> scores = new LinkedHashMap<>();
        if (raw == null)
        {
            return scores;
        }
        com.alibaba.fastjson2.JSONObject dimensions = JSON.parseObject(String.valueOf(raw));
        for (String key : dimensions.keySet())
        {
            Object value = dimensions.get(key);
            if (value instanceof Map<?, ?> dimension)
            {
                scores.put(key, dimension.get("score") == null ? 0 : dimension.get("score"));
            }
            else
            {
                scores.put(key, value == null ? 0 : value);
            }
        }
        return scores;
    }

    @Override
    public List<Map<String, Object>> listRecordings(Long userId, Map<String, Object> query)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> params = new HashMap<>();
        params.put("companyId", companyId);
        params.put("recordingId", query.get("recordingId") == null ? null : toLong(query.get("recordingId")));
        params.put("sessionId", query.get("sessionId") == null ? null : toLong(query.get("sessionId")));
        params.put("candidateId", query.get("candidateId") == null ? null : toLong(query.get("candidateId")));
        params.put("candidateUserId", query.get("candidateUserId") == null ? null : toLong(query.get("candidateUserId")));
        params.put("candidate", str(query.get("candidate")));
        params.put("from", str(query.get("from")));
        params.put("to", str(query.get("to")));
        List<Map<String, Object>> rows = conferenceMapper.selectRecordingList(params);
        // 录制文件禁止匿名直连，列表统一下发短时签名地址；无文件时置空，避免暴露磁盘路径
        for (Map<String, Object> row : rows)
        {
            row.put("recUrl", buildRecordingPlaybackUrl(toLong(row.get("recordingId")), userId));
        }
        return rows;
    }

    @Override
    public Map<String, Object> getStorageUsage(Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> policy = storagePolicy(companyId);
        int maxGb = toInt(policy.get("maxStorageGb"));
        Map<String, Object> totals = conferenceMapper.selectRecordingStorageTotal(companyId);
        long seconds = toLong(totals == null ? null : totals.get("totalSeconds"));
        long bytes = toLong(totals == null ? null : totals.get("totalBytes"));
        long estSeconds = toLong(totals == null ? null : totals.get("estSeconds"));
        // 逐场次统计：有真实字节数的按字节算，仅有历史时长的按码率估算，避免只认一种口径导致整体失真
        double usedGb = bytes / 1024.0 / 1024 / 1024
                + estSeconds * (double) RECORDING_BITRATE_KBPS * 1000 / 8 / 1024 / 1024 / 1024;
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("usedGb", Math.round(usedGb * 10000) / 10000.0);
        result.put("maxGb", maxGb);
        result.put("usedSeconds", seconds);
        result.put("usedBytes", bytes);
        result.put("keepDays", policy.get("keepDays"));
        result.put("percent", maxGb > 0 ? Math.round(usedGb * 1000 / maxGb) / 10.0 : 0);
        return result;
    }

    @Override
    public Map<String, Object> getRecordingDetail(Long userId, Long recordingId)
    {
        requireRecordingAccess(userId, recordingId);
        Map<String, Object> detail = conferenceMapper.selectRecordingDetail(recordingId);
        if (detail == null || detail.isEmpty())
        {
            throw new ServiceException("录制记录不存在");
        }
        // 回放地址改为短时签名地址，字段名保持 recUrl 不变，前端无需调整
        detail.put("recUrl", buildRecordingPlaybackUrl(recordingId, userId));
        Long sessionId = toLong(detail.get("sessionId"));
        // 时间轴以本条录制的起点为基准，避免一场面试多次录制时时间点相互错位
        Map<String, Object> timelineParams = new HashMap<>();
        timelineParams.put("sessionId", sessionId);
        timelineParams.put("startAt", str(detail.get("startAt")));
        List<Map<String, Object>> timeline = conferenceMapper.selectRecordingTimeline(timelineParams);
        List<Map<String, Object>> chapters = new ArrayList<>();
        List<Map<String, Object>> qa = new ArrayList<>();
        for (Map<String, Object> item : timeline)
        {
            Map<String, Object> point = new LinkedHashMap<>();
            point.put("second", item.get("second"));
            point.put("title", item.get("content"));
            point.put("role", item.get("role"));
            if (toInt(item.get("role")) == ROLE_CANDIDATE)
            {
                qa.add(point);
            }
            else
            {
                chapters.add(point);
            }
        }
        detail.put("chapters", chapters);
        detail.put("qa", qa);
        // 面试官列表：优先取场次面试官关联表，旧场次无关联记录时回落到主面试官
        List<Map<String, Object>> interviewers = conferenceMapper.selectSessionInterviewers(sessionId);
        if (interviewers.isEmpty() && StringUtils.isNotEmpty(str(detail.get("primaryInterviewerName"))))
        {
            Map<String, Object> primary = new LinkedHashMap<>();
            primary.put("userName", detail.get("primaryInterviewerName"));
            primary.put("isPrimary", 1);
            interviewers = new ArrayList<>();
            interviewers.add(primary);
        }
        detail.put("interviewers", interviewers);
        return detail;
    }

    @Override
    public Map<String, Object> updateRecordingAccess(Long userId, Long recordingId, Integer validDays, Integer level)
    {
        Map<String, Object> ctx = requireRecordingAccess(userId, recordingId);
        Long sessionId = toLong(ctx.get("sessionId"));
        // 访问级别只允许本场面试官 / 企业管理员调整，避免任意同企业账号批量放开候选人可见
        boolean operator = userId.equals(toLong(ctx.get("interviewerId")))
                || isAssignedInterviewer(userId, sessionId)
                || conferenceMapper.countCompanyAdmin(userId, toLong(ctx.get("companyId"))) > 0;
        if (!operator)
        {
            throw new ServiceException("无权修改录制访问级别");
        }
        if (validDays == null || validDays <= 0)
        {
            throw new ServiceException("访问有效期必须大于 0 天");
        }
        if (level == null || level < 1 || level > 3)
        {
            throw new ServiceException("权限级别仅支持 1-仅HR/面试官，2-含管理员，3-候选人可见");
        }
        Map<String, Object> params = new HashMap<>();
        params.put("recordingId", recordingId);
        params.put("validDays", validDays);
        params.put("level", level);
        conferenceMapper.updateRecordingAccess(params);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordingId", recordingId);
        result.put("validDays", validDays);
        result.put("level", level);
        return result;
    }

    @Override
    public Map<String, Object> prepareRecordingDownload(Long userId, Long recordingId)
    {
        Map<String, Object> ctx = requireRecordingAccess(userId, recordingId);
        if (StringUtils.isEmpty(str(ctx.get("recUrl"))))
        {
            throw new ServiceException("该录制暂无文件，无法下载");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("url", buildRecordingPlaybackUrl(recordingId, userId));
        result.put("fileName", str(ctx.get("code")) + ".mp4");
        result.put("expiresInSeconds", RECORDING_URL_TTL_SECONDS);
        return result;
    }

    @Override
    public String buildRecordingPlaybackUrl(Long recordingId, Long userId)
    {
        if (recordingId == null || userId == null)
        {
            return null;
        }
        Map<String, Object> ctx = conferenceMapper.selectRecordingAccessContext(recordingId);
        if (ctx == null || ctx.isEmpty() || StringUtils.isEmpty(str(ctx.get("recUrl"))))
        {
            return null;
        }
        long exp = System.currentTimeMillis() / 1000 + RECORDING_URL_TTL_SECONDS;
        String sig = signRecording(recordingId, userId, exp);
        return "/system/conference/recordings/" + recordingId + "/stream?exp=" + exp
                + "&uid=" + userId + "&sig=" + sig;
    }

    @Override
    public RecordingSource resolveRecordingSource(Long recordingId, long exp, Long uid, String sig)
    {
        if (recordingId == null || uid == null || StringUtils.isEmpty(sig))
        {
            throw new ServiceException("下载地址无效");
        }
        if (exp < System.currentTimeMillis() / 1000)
        {
            throw new ServiceException("下载地址已过期，请重新获取");
        }
        byte[] expected = signRecording(recordingId, uid, exp).getBytes(StandardCharsets.UTF_8);
        if (!MessageDigest.isEqual(expected, sig.getBytes(StandardCharsets.UTF_8)))
        {
            throw new ServiceException("下载地址无效");
        }
        Map<String, Object> ctx = conferenceMapper.selectRecordingAccessContext(recordingId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("录制记录不存在");
        }
        if (toInt(ctx.get("status")) != 1)
        {
            throw new ServiceException("录制文件尚未就绪");
        }
        assertRecordingNotExpired(ctx);
        String reference = str(ctx.get("recUrl"));
        if (StringUtils.isEmpty(reference))
        {
            throw new ServiceException("该录制暂无文件，无法播放");
        }
        return recordingStorage.open(reference);
    }

    private String signRecording(Long recordingId, Long userId, long exp)
    {
        try
        {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(tokenSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            String payload = RECORDING_SIGN_DOMAIN + "|" + recordingId + "|" + userId + "|" + exp;
            return Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(mac.doFinal(payload.getBytes(StandardCharsets.UTF_8)));
        }
        catch (Exception ex)
        {
            throw new ServiceException("生成回放地址失败");
        }
    }

    @Override
    public Map<String, Object> getStoragePolicy(Long userId)
    {
        return storagePolicy(resolveCompanyId(userId));
    }

    @Override
    public Map<String, Object> saveStoragePolicy(Long userId, Integer keepDays, Integer maxStorageGb)
    {
        Long companyId = resolveCompanyId(userId);
        // 存储策略影响企业级保留与配额，仅企业管理员可修改
        if (conferenceMapper.countCompanyAdmin(userId, companyId) <= 0)
        {
            throw new ServiceException("仅企业管理员可修改存储策略");
        }
        if (keepDays == null || keepDays <= 0)
        {
            throw new ServiceException("保留天数必须大于 0");
        }
        if (maxStorageGb == null || maxStorageGb <= 0)
        {
            throw new ServiceException("存储上限必须大于 0");
        }
        Map<String, Object> params = new HashMap<>();
        params.put("companyId", companyId);
        params.put("keepDays", keepDays);
        params.put("maxStorageGb", maxStorageGb);
        conferenceMapper.upsertStoragePolicy(params);
        return storagePolicy(companyId);
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> startRecording(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if ("HR".equals(ctx.get("role")))
        {
            // 录制为主面试官独占操作；非主面试官沿用预约时间 5 分钟宽限兜底规则
            assertPrimaryOrGrace(ctx, userId, sessionId, "开始录制");
        }
        // 与开始/结束/异常终止共用场次行锁：锁后重新校验状态，串行化同一场次的并发起录
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> latest = conferenceMapper.selectSessionContext(sessionId);
        if (toInt(latest.get("status")) != 1)
        {
            throw new ServiceException("面试尚未开始，无法录制");
        }
        // 同一场次同时只允许一个录制任务：重复点击直接复用进行中的录制
        Map<String, Object> active = conferenceMapper.selectActiveRecording(sessionId);
        if (active != null && !active.isEmpty())
        {
            return active;
        }
        String room = StringUtils.isEmpty(str(latest.get("roomId"))) ? "INTERVIEW-" + sessionId : str(latest.get("roomId"));
        int seq = toInt(conferenceMapper.selectNextRecordingSeq(sessionId));
        // 编号格式：REC-<yyyyMMdd>-<场次ID补3位>-<场次内序号2位>，每次录制都是新的编号与文件
        String code = "REC-" + DateUtils.dateTime() + "-" + String.format("%03d", sessionId)
                + "-" + String.format("%02d", seq);
        String fileName = code + ".mp4";
        String datePath = DateUtils.datePath();
        RecordingStorageService.Target target = recordingStorage.createTarget(
                toLong(ctx.get("companyId")), datePath, fileName);

        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("code", code);
        params.put("seq", seq);
        params.put("url", target.reference());
        params.put("storage", target.storage());
        params.put("objectKey", target.objectKey());
        params.put("accessLevel", 1);
        conferenceMapper.insertRecording(params);
        Long recordingId = toLong(params.get("recordingId"));

        // 起录接口或数据库更新失败时回滚事务并补偿停止已启动的 Egress，避免留下无记录的录制任务
        String egressId = null;
        try
        {
            // S3 模式让 Egress 直接上传 MinIO；本地模式继续写 /out 共享目录
            egressId = liveKitEgressService.startRoomRecording(room, target.egressPath(), target.egressS3());
            Map<String, Object> egressParams = new HashMap<>();
            egressParams.put("recordingId", recordingId);
            egressParams.put("egressId", egressId);
            if (conferenceMapper.updateRecordingEgressId(egressParams) != 1)
            {
                throw new ServiceException("录制任务信息保存失败，请重试");
            }
        }
        catch (RuntimeException e)
        {
            stopEgressQuietly(egressId);
            throw e;
        }
        // 事务提交失败时同样补偿停止 Egress，避免数据库回滚后仍有录制任务在运行
        String startedEgressId = egressId;
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization()
        {
            @Override
            public void afterCompletion(int status)
            {
                if (status != STATUS_COMMITTED)
                {
                    stopEgressQuietly(startedEgressId);
                }
            }
        });

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordingId", recordingId);
        result.put("code", code);
        result.put("seq", seq);
        result.put("status", 0);
        result.put("egressId", egressId);
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> stopRecording(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = requireParticipant(userId, sessionId, false);
        if ("HR".equals(ctx.get("role")))
        {
            assertPrimaryOrGrace(ctx, userId, sessionId, "停止录制");
        }
        // 与起录、会议结束、异常终止共用场次行锁，避免并发停止同一录制
        conferenceMapper.lockSessionForUpdate(sessionId);
        Map<String, Object> active = conferenceMapper.selectActiveRecording(sessionId);
        if (active == null || active.isEmpty())
        {
            throw new ServiceException("当前没有进行中的录制");
        }
        // 先落库再停 Egress：落库失败时 Egress 仍在运行，事务回滚后可直接重试；
        // 若 Webhook 已先收敛该录制，则更新 0 行，此时 Egress 也已结束，无需重复停止。
        Map<String, Object> params = new HashMap<>();
        params.put("recordingId", toLong(active.get("recordingId")));
        params.put("keepDays", toInt(storagePolicy(toLong(ctx.get("companyId"))).get("keepDays")));
        if (conferenceMapper.finishRecordingByRecordingId(params) == 1)
        {
            String egressId = str(active.get("egressId"));
            if (StringUtils.isNotEmpty(egressId))
            {
                liveKitEgressService.stopEgress(egressId);
            }
        }

        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordingId", params.get("recordingId"));
        result.put("code", active.get("code"));
        result.put("status", 1);
        return result;
    }

    @Override
    public void handleLiveKitWebhook(Map<String, Object> payload)
    {
        if (payload == null || !"egress_ended".equals(str(payload.get("event"))))
        {
            return;
        }
        Object rawInfo = payload.get("egressInfo") != null ? payload.get("egressInfo") : payload.get("egress_info");
        Map<String, Object> info = valueAsMap(rawInfo);
        if (info == null)
        {
            return;
        }
        String egressId = str(info.get("egressId") != null ? info.get("egressId") : info.get("egress_id"));
        if (StringUtils.isEmpty(egressId))
        {
            return;
        }
        String status = str(info.get("status"));
        Map<String, Object> params = new HashMap<>();
        params.put("egressId", egressId);
        params.put("status", "EGRESS_FAILED".equals(status) || "EGRESS_ABORTED".equals(status) ? 2 : 1);
        Map<String, Object> recording = conferenceMapper.selectRecordingByEgressId(egressId);
        boolean objectStorage = recording != null && "s3".equals(str(recording.get("storage")));
        Map<String, Object> file = resolveEgressFile(info);
        if (file != null)
        {
            Long sizeBytes = toLong(file.get("size"));
            Long durationNanos = toLong(file.get("duration"));
            params.put("sizeBytes", sizeBytes != null && sizeBytes > 0 ? sizeBytes : null);
            params.put("durationSec", durationNanos != null && durationNanos > 0
                    ? Integer.valueOf((int) (durationNanos / 1_000_000_000L)) : null);
            // S3 录制的 rcd_url 已在启动录制时写入，不能被 Egress 的容器内 filename 覆盖
            if (!objectStorage)
            {
                params.put("recUrl", resolveEgressUrl(str(file.get("filename"))));
            }
        }
        // Egress 的 S3 Webhook 偶尔不带 size；对象已上传时用 HEAD 回填，保证存储用量准确
        if (params.get("sizeBytes") == null && objectStorage)
        {
            try
            {
                long size = recordingStorage.length(str(recording.get("recUrl")));
                if (size > 0)
                {
                    params.put("sizeBytes", size);
                }
            }
            catch (ServiceException ignored)
            {
                // 上传尚未完成时保持为空，后续报告/播放会继续确认对象
            }
        }
        // 保留天数跟随企业存储策略，缺少企业信息时回落到全局默认
        Long companyId = conferenceMapper.selectCompanyIdByEgressId(egressId);
        params.put("keepDays", companyId == null ? DEFAULT_KEEP_DAYS
                : toInt(storagePolicy(companyId).get("keepDays")));
        conferenceMapper.finishRecordingByEgressId(params);
    }

    /**
     * 从 EgressInfo 中取出真正承载文件信息的对象：新版为 file_results[0].file，旧版为 file
     */
    private static Map<String, Object> resolveEgressFile(Map<String, Object> info)
    {
        Map<String, Object> direct = valueAsMap(info.get("file"));
        if (direct != null && (direct.containsKey("size") || direct.containsKey("filename")))
        {
            return direct;
        }
        Object results = info.get("fileResults") != null ? info.get("fileResults") : info.get("file_results");
        if (results instanceof List && !((List<?>) results).isEmpty())
        {
            Map<String, Object> item = valueAsMap(((List<?>) results).get(0));
            if (item != null)
            {
                Map<String, Object> nested = valueAsMap(item.get("file"));
                return nested == null ? item : nested;
            }
        }
        return direct;
    }

    /**
     * Egress 容器内输出路径（/out/...）映射为可被浏览器访问的静态资源地址
     */
    private static String resolveEgressUrl(String filename)
    {
        if (StringUtils.isEmpty(filename) || !filename.startsWith(EGRESS_OUTPUT_ROOT + "/"))
        {
            return null;
        }
        return Constants.RESOURCE_PREFIX + "/upload/recording" + filename.substring(EGRESS_OUTPUT_ROOT.length());
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> valueAsMap(Object value)
    {
        return value instanceof Map ? (Map<String, Object>) value : null;
    }

    /** 补偿停止 Egress：失败不覆盖原始异常，避免补偿动作影响主流程错误信息 */
    private void stopEgressQuietly(String egressId)
    {
        if (StringUtils.isEmpty(egressId))
        {
            return;
        }
        try
        {
            liveKitEgressService.stopEgress(egressId);
        }
        catch (Exception ignored)
        {
        }
    }

    /**
     * 场次结束时收敛仍在进行的录制：先停 Egress，再按正常 / 异常回填录制状态
     */
    private void settleActiveRecording(Map<String, Object> ctx, Long sessionId, boolean aborted)
    {
        Map<String, Object> active = conferenceMapper.selectActiveRecording(sessionId);
        if (active == null || active.isEmpty())
        {
            return;
        }
        String egressId = str(active.get("egressId"));
        // 先落库再停 Egress：数据库异常时不提前停止录制，事务回滚后仍保留可重试状态；
        // 更新 0 行说明 Webhook 已收敛该录制，Egress 也已结束，无需重复停止。
        if (aborted)
        {
            if (conferenceMapper.abortRecordingBySession(sessionId) == 1)
            {
                stopEgressQuietly(egressId);
            }
            return;
        }
        Map<String, Object> params = new HashMap<>();
        params.put("recordingId", toLong(active.get("recordingId")));
        params.put("keepDays", toInt(storagePolicy(ctx == null ? null : toLong(ctx.get("companyId"))).get("keepDays")));
        if (conferenceMapper.finishRecordingByRecordingId(params) == 1)
        {
            stopEgressQuietly(egressId);
        }
    }

    /**
     * 校验当前用户是否为该场次参与者（候选人 / 面试官），并确保会议状态记录存在
     *
     * @param candidateOnly 是否仅允许候选人
     */
    private Map<String, Object> requireParticipant(Long userId, Long sessionId, boolean candidateOnly)
    {
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        boolean isCandidate = userId.equals(toLong(ctx.get("candidateUserId")));
        boolean isInterviewer = userId.equals(toLong(ctx.get("interviewerId"))) || isAssignedInterviewer(userId, sessionId);
        if (!isCandidate && !isInterviewer)
        {
            throw new ServiceException("无权访问该面试场次");
        }
        if (candidateOnly && !isCandidate)
        {
            throw new ServiceException("该操作仅限候选人执行");
        }
        ctx.put("role", isCandidate ? "CANDIDATE" : "HR");
        conferenceMapper.ensureMeetingState(sessionId);
        decorateInterviewers(ctx, sessionId);
        return ctx;
    }

    /**
     * 校验当前用户对该场次的访问权限：候选人、任一被指派面试官，或同企业观察者（OBSERVER）。
     * 用于只读 / 本人状态类接口，观察者不可执行面试官控制类操作。
     */
    private Map<String, Object> requireAccess(Long userId, Long sessionId)
    {
        Map<String, Object> ctx = conferenceMapper.selectSessionContext(sessionId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("面试场次不存在");
        }
        String role = resolveRole(userId, sessionId, ctx);
        if (role == null)
        {
            throw new ServiceException("无权访问该面试场次");
        }
        ctx.put("role", role);
        conferenceMapper.ensureMeetingState(sessionId);
        decorateInterviewers(ctx, sessionId);
        // 面试详情左栏：岗位技能标签与候选人真实流程记录，无数据时返回空列表由前端展示空态
        ctx.put("positionSkills", conferenceMapper.selectPositionSkills(toLong(ctx.get("positionId"))));
        ctx.put("flowHistory", conferenceMapper.selectCandidateFlowHistory(toLong(ctx.get("candidateId"))));
        return ctx;
    }

    /**
     * 解析用户在该场次中的角色：CANDIDATE / HR / OBSERVER，无权限返回 null
     */
    private String resolveRole(Long userId, Long sessionId, Map<String, Object> ctx)
    {
        if (userId.equals(toLong(ctx.get("candidateUserId"))))
        {
            return "CANDIDATE";
        }
        if (userId.equals(toLong(ctx.get("interviewerId"))) || isAssignedInterviewer(userId, sessionId))
        {
            return "HR";
        }
        Long sessionCompanyId = toLong(ctx.get("companyId"));
        // 未绑定企业的账号直接视为无权限，不能因默认企业回落而旁听其它企业面试
        Long userCompanyId = conferenceMapper.selectCompanyIdByUser(userId);
        if (sessionCompanyId != null && sessionCompanyId.equals(userCompanyId))
        {
            return "OBSERVER";
        }
        return null;
    }

    /**
     * 该用户是否为场次被指派面试官（关联表）
     */
    private boolean isAssignedInterviewer(Long userId, Long sessionId)
    {
        for (Map<String, Object> item : conferenceMapper.selectSessionInterviewers(sessionId))
        {
            if (userId.equals(toLong(item.get("userId"))))
            {
                return true;
            }
        }
        return false;
    }

    /**
     * 该用户是否为场次主面试官（无关联记录时回落到 ses_interviewer_id）
     */
    private boolean isPrimaryInterviewer(Map<String, Object> ctx, Long userId, Long sessionId)
    {
        Long primaryId = conferenceMapper.selectPrimaryInterviewerId(sessionId);
        if (primaryId == null)
        {
            primaryId = toLong(ctx.get("interviewerId"));
        }
        return userId.equals(primaryId);
    }

    /**
     * 主面试官可随时操作；非主面试官仅当已过预约开始时间 5 分钟后方可兜底操作
     */
    private void assertPrimaryOrGrace(Map<String, Object> ctx, Long userId, Long sessionId, String action)
    {
        if (isPrimaryInterviewer(ctx, userId, sessionId))
        {
            return;
        }
        java.util.Date startAt = DateUtils.parseDate(ctx.get("appointmentStartAt"));
        if (startAt == null || System.currentTimeMillis() < startAt.getTime() + START_GRACE_MS)
        {
            throw new ServiceException("仅主面试官可" + action + "本次面试，请等待主面试官操作，或于预约时间 5 分钟后重试");
        }
    }

    /**
     * 为场次上下文补充面试官列表与主面试官ID（供前端渲染与权限判断）
     */
    private void decorateInterviewers(Map<String, Object> ctx, Long sessionId)
    {
        List<Map<String, Object>> interviewers = conferenceMapper.selectSessionInterviewers(sessionId);
        ctx.put("interviewers", interviewers);
        Long primaryId = null;
        for (Map<String, Object> item : interviewers)
        {
            if (toInt(item.get("isPrimary")) == 1)
            {
                primaryId = toLong(item.get("userId"));
                break;
            }
        }
        // 纯AI 面试无人工面试官，session_interviewer 为空时主面试官不应回落到发起人
        if (primaryId == null && toInt(ctx.get("mode")) != MODE_AI_ONLY)
        {
            primaryId = toLong(ctx.get("interviewerId"));
        }
        ctx.put("primaryInterviewerId", primaryId);
    }

    /**
     * 录制访问校验：同企业、面试官，或候选人且访问级别为 3
     */
    private Map<String, Object> requireRecordingAccess(Long userId, Long recordingId)
    {
        Map<String, Object> ctx = recordingId == null ? null : conferenceMapper.selectRecordingAccessContext(recordingId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("录制记录不存在");
        }
        Long userCompanyId = conferenceMapper.selectCompanyIdByUser(userId);
        boolean allowed = userId.equals(toLong(ctx.get("interviewerId")))
                || (userCompanyId != null && userCompanyId.equals(toLong(ctx.get("companyId"))))
                || (userId.equals(toLong(ctx.get("candidateUserId"))) && toInt(ctx.get("accessLevel")) == 3);
        if (!allowed)
        {
            throw new ServiceException("无权访问该录制文件");
        }
        // 先判权限再判有效期，避免向无权账号泄露录制是否存在
        assertRecordingNotExpired(ctx);
        return ctx;
    }

    /**
     * 会议状态（含剩余时长换算）
     */
    private Map<String, Object> meetingState(Long sessionId)
    {
        Map<String, Object> state = conferenceMapper.selectMeetingState(sessionId);
        if (state == null)
        {
            state = new LinkedHashMap<>();
        }
        int duration = toInt(state.get("durationSeconds"));
        int elapsed = toInt(state.get("elapsedSeconds"));
        state.put("remainingSeconds", Math.max(duration - elapsed, 0));
        return state;
    }

    /**
     * 面试结果
     */
    private Map<String, Object> buildSessionResult(Long sessionId)
    {
        Map<String, Object> result = conferenceMapper.selectSessionResult(sessionId);
        if (result == null)
        {
            result = new LinkedHashMap<>();
        }
        // 与面试进度一致，题目总数按提纲实时统计
        int total = conferenceMapper.countOutlineQuestions(sessionId);
        int answered = toInt(result.get("answeredCount"));
        result.put("totalQuestionNo", total);
        result.put("completionRate", total > 0 ? Math.round(answered * 1000.0 / total) / 10.0 : 0);
        // 状态机：0未触发 1生成中 2成功 3失败；历史数据无状态字段时回落到「评估行是否存在」
        int reportStatusValue = toInt(result.get("reportStatusValue"));
        String reportStatus = switch (reportStatusValue)
        {
            case 2 -> "ready";
            case 3 -> "failed";
            case 1 -> "generating";
            default -> toInt(result.get("reportGenerated")) > 0 ? "ready" : "generating";
        };
        result.put("reportStatus", reportStatus);
        return result;
    }

    /** 校验所选阶段属于该岗位的流程模板；未选阶段返回 null */
    private Map<String, Object> findStage(Long positionId, Long companyId, Long stageId)
    {
        if (stageId == null)
        {
            return null;
        }
        Map<String, Object> params = new HashMap<>();
        params.put("positionId", positionId);
        params.put("companyId", companyId);
        for (Map<String, Object> item : conferenceMapper.selectStagesByPosition(params))
        {
            if (stageId.equals(toLong(item.get("stageId"))))
            {
                return item;
            }
        }
        throw new ServiceException("所选面试阶段与岗位不匹配");
    }

    /** 指定阶段在该投递的流程实例中是否已通过 */
    private boolean isPassedStage(Long candidateId, Long positionId, Long stageId)
    {
        if (stageId == null)
        {
            return false;
        }
        Long appId = applicationStatusMapper.selectAppId(candidateId, positionId);
        if (appId == null)
        {
            return false;
        }
        Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
        return app != null && passedStageIds(app.get("instanceId")).contains(stageId);
    }

    /** 把阶段信息写入预约记录，落库到 apt_stage_id / apt_stage_name / apt_stage_type / apt_stage_order */
    private void putStage(Map<String, Object> target, Map<String, Object> stage)
    {
        target.put("stageId", stage == null ? null : toLong(stage.get("stageId")));
        target.put("stageName", stage == null ? null : stage.get("name"));
        target.put("stageType", stage == null || stage.get("type") == null ? null : toInt(stage.get("type")));
        target.put("stageOrder", stage == null || stage.get("sortOrder") == null ? null : toInt(stage.get("sortOrder")));
    }

    /**
     * 当前用户归属企业；未绑定企业时拒绝访问，禁止回落到默认企业造成跨租户越权
     */
    private Long resolveCompanyId(Long userId)
    {
        Long companyId = conferenceMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("当前账号未绑定企业");
        }
        return companyId;
    }

    /** 录制超过保留期限后所有入口统一拒绝 */
    private void assertRecordingNotExpired(Map<String, Object> ctx)
    {
        Object expiresAt = ctx == null ? null : ctx.get("expiresAt");
        if (expiresAt instanceof Date date && date.before(new Date()))
        {
            throw new ServiceException("录制已超过保留期限");
        }
    }

    /** 姓名脱敏：保留首字符，其余以 * 代替 */
    private String maskName(String name)
    {
        if (StringUtils.isEmpty(name))
        {
            return name;
        }
        return name.charAt(0) + "**";
    }

    private LocalDate parseScheduleDate(String value, LocalDate fallback)
    {
        if (StringUtils.isEmpty(value))
        {
            return fallback;
        }
        try
        {
            return LocalDate.parse(value);
        }
        catch (DateTimeException ex)
        {
            throw new ServiceException("面试日程日期格式应为 yyyy-MM-dd");
        }
    }

    /**
     * 存储策略（企业级优先，缺省用全局默认）
     */
    private Map<String, Object> storagePolicy(Long companyId)
    {
        Map<String, Object> policy = conferenceMapper.selectStoragePolicy(companyId);
        if (policy == null || policy.isEmpty())
        {
            policy = new LinkedHashMap<>();
            policy.put("keepDays", DEFAULT_KEEP_DAYS);
            policy.put("maxStorageGb", DEFAULT_MAX_STORAGE_GB);
        }
        else
        {
            policy.put("keepDays", toInt(policy.get("keepDays")));
            policy.put("maxStorageGb", toInt(policy.get("maxStorageGb")));
        }
        return policy;
    }

    /**
     * 为场次写入房间号与会议链接令牌
     */
    private void saveRoomToken(Long sessionId, String roomId, String roomToken)
    {
        Map<String, Object> params = new HashMap<>();
        params.put("sessionId", sessionId);
        params.put("roomId", roomId);
        params.put("roomToken", roomToken);
        conferenceMapper.updateSessionRoomToken(params);
    }

    /**
     * 32 位随机会议链接令牌
     */
    private static String randomToken()
    {
        return UUID.randomUUID().toString().replace("-", "");
    }

    private int normalizeLimit(Integer limit, int defaultValue)
    {
        if (limit == null || limit <= 0)
        {
            return defaultValue;
        }
        return Math.min(limit, 200);
    }

    /**
     * 按面试官历史采纳 / 忽略记录排序参考提示：常采纳的前置，常忽略的后置，最多返回 6 条。
     * 无历史记录时保持原有顺序。
     */
    private List<Map<String, Object>> applyHintPreference(List<Map<String, Object>> hints, Long userId, Long companyId)
    {
        if (hints == null || hints.isEmpty())
        {
            return hints;
        }
        Map<String, int[]> prefs = new HashMap<>();
        if (userId != null && companyId != null)
        {
            List<Map<String, Object>> rows = conferenceMapper.selectHintPreferences(userId, companyId);
            if (rows != null)
            {
                for (Map<String, Object> row : rows)
                {
                    String key = str(row.get("hintKey"));
                    if (StringUtils.isEmpty(key))
                    {
                        continue;
                    }
                    prefs.put(key, new int[] { toInt(row.get("usedCount")), toInt(row.get("ignoredCount")) });
                }
            }
        }
        for (Map<String, Object> hint : hints)
        {
            int[] counts = prefs.get(str(hint.get("topic")));
            hint.put("usedCount", counts == null ? 0 : counts[0]);
            hint.put("ignoredCount", counts == null ? 0 : counts[1]);
        }
        hints.sort((a, b) -> hintScore(b) - hintScore(a));
        return hints.size() > MAX_QUESTION_HINTS ? new ArrayList<>(hints.subList(0, MAX_QUESTION_HINTS)) : hints;
    }

    private static int hintScore(Map<String, Object> hint)
    {
        return toIntStatic(hint.get("usedCount")) - toIntStatic(hint.get("ignoredCount")) * 2;
    }

    private static int toIntStatic(Object value)
    {
        return value instanceof Number ? ((Number) value).intValue() : 0;
    }

    /** 面试参考提示：由候选人项目经历生成（最多 2 条，避免挤占技能提示） */
    private void appendProjectHints(List<Map<String, Object>> hints, Object projects)
    {
        if (!(projects instanceof List<?>))
        {
            return;
        }
        int count = 0;
        for (Object item : (List<?>) projects)
        {
            if (count >= 2 || hints.size() >= MAX_QUESTION_HINTS)
            {
                break;
            }
            if (!(item instanceof Map<?, ?>))
            {
                continue;
            }
            String name = str(((Map<?, ?>) item).get("name"));
            if (StringUtils.isEmpty(name))
            {
                continue;
            }
            Map<String, Object> hint = new LinkedHashMap<>();
            hint.put("topic", "项目经历 · " + name);
            hint.put("hint", "请候选人介绍该项目的业务背景、本人承担的具体工作，以及可量化的最终结果。");
            hint.put("source", "resume");
            hints.add(hint);
            count++;
        }
    }

    /** 面试参考提示：由技能列表生成 */
    private void appendSkillHints(List<Map<String, Object>> hints, Object skills, String topicPrefix)
    {
        if (!(skills instanceof List<?>))
        {
            return;
        }
        for (Object item : (List<?>) skills)
        {
            if (hints.size() >= MAX_QUESTION_HINTS)
            {
                break;
            }
            String name = item instanceof Map<?, ?> ? str(((Map<?, ?>) item).get("name")) : str(item);
            if (StringUtils.isEmpty(name))
            {
                continue;
            }
            Map<String, Object> hint = new LinkedHashMap<>();
            hint.put("topic", topicPrefix + " · " + name);
            hint.put("hint", "请候选人说明在 " + name + " 上的实际使用场景、掌握程度与遇到的问题。");
            hint.put("source", "skill");
            hints.add(hint);
        }
    }

    private static String str(Object value)
    {
        return value == null ? null : value.toString();
    }

    private static Long toLong(Object value)
    {
        if (value == null)
        {
            return null;
        }
        return value instanceof Number ? ((Number) value).longValue() : Long.valueOf(value.toString());
    }

    private static int toInt(Object value)
    {
        if (value == null)
        {
            return 0;
        }
        return value instanceof Number ? ((Number) value).intValue() : Integer.parseInt(value.toString());
    }

    /**
     * 候选人按链接进入的时间窗判定；返回 null 表示窗口内可进入。
     * 旧数据缺少预约起止时间时不做时间限制，保持原有「结束前均可进入」的行为。
     */
    private String joinWindowReason(Map<String, Object> ctx)
    {
        int appointmentStatus = toInt(ctx.get("appointmentStatus"));
        if (appointmentStatus == 2)
        {
            return "cancelled";
        }
        if (appointmentStatus == 3)
        {
            return "completed";
        }
        Long startMillis = appointmentMillis(ctx, "appointmentStartText", "appointmentStart");
        Long endMillis = appointmentMillis(ctx, "appointmentEndText", "appointmentEnd");
        if (startMillis == null || endMillis == null)
        {
            return null;
        }
        long now = System.currentTimeMillis();
        if (now < startMillis - earlyJoinMinutes * 60_000L)
        {
            return "too_early";
        }
        if (now >= endMillis)
        {
            return "expired";
        }
        return null;
    }

    /**
     * 候选人尚未开始的场次必须在入口时间窗内：防止绕过邀约链接、直接用场次 ID 调用场次接口提前进入。
     * 已开始的场次放行，保证退出重入与超时重连不受影响。
     */
    void assertCandidateWindow(Map<String, Object> ctx)
    {
        if (!"CANDIDATE".equals(ctx.get("role")) || toInt(ctx.get("status")) >= 1)
        {
            return;
        }
        String reason = joinWindowReason(ctx);
        if (reason != null)
        {
            throw new ServiceException(joinReasonText(reason, toInt(ctx.get("status"))));
        }
    }

    /** 候选人未开始时不允许读取题目或提交作答，避免提前拿题、刷题推进 */
    void assertCandidateStarted(Map<String, Object> ctx)
    {
        if ("CANDIDATE".equals(ctx.get("role")) && toInt(ctx.get("status")) < 1)
        {
            throw new ServiceException("面试尚未开始");
        }
    }

    /**
     * 预约时间毫秒。优先解析数据库返回的墙上时间文本并按配置时区换算，
     * 避免 JVM 默认时区与数据库时区不一致导致窗口整体偏移；旧查询缺失时回落到 JDBC 时间。
     */
    private Long appointmentMillis(Map<String, Object> ctx, String textKey, String timestampKey)
    {
        String text = str(ctx.get(textKey));
        if (StringUtils.isNotEmpty(text))
        {
            try
            {
                return LocalDateTime.parse(text, DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss"))
                        .atZone(interviewZone()).toInstant().toEpochMilli();
            }
            catch (DateTimeException ignored)
            {
                // 文本格式异常时回落到 JDBC 时间
            }
        }
        Timestamp time = toTimestamp(ctx.get(timestampKey));
        return time == null ? null : time.getTime();
    }

    /** 窗口开始时间文案（预约开始时间 - 允许提前分钟数） */
    private String windowStartText(Map<String, Object> ctx)
    {
        Long startMillis = appointmentMillis(ctx, "appointmentStartText", "appointmentStart");
        if (startMillis == null)
        {
            return null;
        }
        return DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm").withZone(interviewZone())
                .format(Instant.ofEpochMilli(startMillis - earlyJoinMinutes * 60_000L));
    }

    /** 面试时间基准时区：入口窗口与自动化任务统一使用 */
    private ZoneId interviewZone()
    {
        return ZoneId.of(StringUtils.isEmpty(interviewZoneId) ? "Asia/Shanghai" : interviewZoneId);
    }

    /** 进入失败原因文案 */
    private String joinReasonText(String reason, int sessionStatus)
    {
        if (sessionStatus >= 2)
        {
            return "本场面试已结束";
        }
        if ("cancelled".equals(reason))
        {
            return "该面试安排已取消";
        }
        if ("completed".equals(reason))
        {
            return "该面试安排已完成";
        }
        if ("too_early".equals(reason))
        {
            return "面试尚未开始，可在开始前 " + earlyJoinMinutes + " 分钟进入";
        }
        if ("expired".equals(reason))
        {
            return "面试已结束，无法进入";
        }
        return "面试结束前均可通过本链接进入";
    }

    private static Timestamp toTimestamp(Object value)
    {
        if (value instanceof Timestamp)
        {
            return (Timestamp) value;
        }
        if (value instanceof Date)
        {
            return new Timestamp(((Date) value).getTime());
        }
        if (value instanceof java.time.LocalDateTime)
        {
            return Timestamp.valueOf((java.time.LocalDateTime) value);
        }
        if (value == null || String.valueOf(value).isEmpty())
        {
            return null;
        }
        try
        {
            return Timestamp.valueOf(String.valueOf(value));
        }
        catch (IllegalArgumentException e)
        {
            return null;
        }
    }

    /**
     * 面试方式展示名（用于邀请链接页区分纯 AI / 含人工面试官）
     */
    private String modeName(int mode)
    {
        switch (mode)
        {
            case MODE_AI_ONLY:
                return "纯AI面试";
            case MODE_AI_ONE:
                return "AI+单面试官";
            case MODE_AI_MULTI:
                return "AI+多面试官";
            case MODE_HUMAN_ONLY:
                return "无AI纯人工";
            default:
                return "AI面试";
        }
    }

    /**
     * 布尔开关转 0/1，空值返回 null（不更新该字段）
     */
    private static Integer toSwitch(Object value)
    {
        if (value == null)
        {
            return null;
        }
        if (value instanceof Boolean)
        {
            return ((Boolean) value) ? 1 : 0;
        }
        return toInt(value);
    }
}
