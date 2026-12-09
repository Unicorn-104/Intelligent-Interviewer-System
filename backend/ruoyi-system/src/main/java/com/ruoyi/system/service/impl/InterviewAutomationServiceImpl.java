package com.ruoyi.system.service.impl;

import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.system.domain.ImMessage;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.service.IConferenceService;
import com.ruoyi.system.service.IInterviewAutomationService;
import com.ruoyi.system.service.IInterviewNotificationService;
import com.ruoyi.system.service.IImService;

/**
 * 企业端面试流程自动化服务实现
 *
 * 与 AppointmentRemindScheduler 的邮件提醒互不改写状态字段：
 * 邮件使用 apt_notified，自动化使用 apt_auto_status / apt_auto_lock_at / apt_auto_attempt。
 *
 * @author ruoyi
 */
@Service
public class InterviewAutomationServiceImpl implements IInterviewAutomationService
{
    private static final Logger log = LoggerFactory.getLogger(InterviewAutomationServiceImpl.class);

    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    /** 自动化状态：未处理 / 邀约已发送 / 已收口 / 未参加 / 已失效 / 异常 */
    private static final int AUTO_PENDING = 0;
    private static final int AUTO_INVITED = 1;
    private static final int AUTO_CLOSED = 2;
    private static final int AUTO_NO_SHOW = 3;
    private static final int AUTO_INVALID = 4;
    private static final int AUTO_ERROR = 5;

    /** 面试模式：纯AI */
    private static final int MODE_AI_ONLY = 1;
    private static final int MODE_AI_ONE = 2;
    private static final int MODE_AI_MULTI = 3;
    private static final int MODE_HUMAN_ONLY = 4;

    @Autowired
    private ConferenceMapper conferenceMapper;

    @Autowired
    private IConferenceService conferenceService;

    @Autowired
    private IImService imService;

    @Autowired
    private IInterviewNotificationService interviewNotificationService;

    @Value("${ruoyi.interview.invite-lead-minutes:5}")
    private long inviteLeadMinutes;

    @Value("${ruoyi.interview.auto-finish-grace-minutes:5}")
    private long autoFinishGraceMinutes;

    @Value("${ruoyi.interview.automation-retry-minutes:10}")
    private long retryMinutes;

    @Value("${ruoyi.interview.automation-batch-size:50}")
    private int batchSize;

    @Value("${ruoyi.interview.automation-max-attempts:5}")
    private int maxAttempts;

    @Value("${ruoyi.interview.candidate-app-url:http://localhost:8080}")
    private String candidateAppUrl;

    /** 面试自动化时间基准时区，与入口时间窗保持一致 */
    @Value("${ruoyi.interview.zone:Asia/Shanghai}")
    private String interviewZoneId;

    @Override
    public void releaseStaleLocks()
    {
        conferenceMapper.releaseStaleAutomationLocks(lockBefore());
    }

    @Override
    public List<Long> findInviteCandidates()
    {
        String windowEnd = TIME.format(nowInZone().plusMinutes(inviteLeadMinutes));
        List<Map<String, Object>> rows = conferenceMapper.selectInviteCandidates(windowEnd, lockBefore(), batchSize);
        List<Long> ids = new ArrayList<>();
        for (Map<String, Object> row : rows)
        {
            Long id = longOf(row.get("appointmentId"));
            if (id != null)
            {
                ids.add(id);
            }
        }
        return ids;
    }

    @Override
    public boolean claim(Long appointmentId)
    {
        return appointmentId != null && conferenceMapper.claimAutomation(appointmentId, lockBefore(), maxAttempts) == 1;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> invite(Long appointmentId)
    {
        Map<String, Object> row = conferenceMapper.selectAppointmentForAutomation(appointmentId);
        if (row == null || row.isEmpty())
        {
            conferenceMapper.markAutomationStatus(appointmentId, AUTO_INVALID, "预约不存在或已失效", null);
            return Collections.emptyMap();
        }
        Long interviewerId = longOf(row.get("interviewerId"));
        Long candidateUserId = longOf(row.get("candidateUserId"));
        if (interviewerId == null)
        {
            conferenceMapper.markAutomationStatus(appointmentId, AUTO_ERROR, "预约缺少主面试官，无法自动邀约", null);
            return Collections.emptyMap();
        }
        if (candidateUserId == null)
        {
            conferenceMapper.markAutomationStatus(appointmentId, AUTO_ERROR, "预约候选人缺少账号，无法自动邀约", null);
            return Collections.emptyMap();
        }
        List<Long> interviewerIds = conferenceMapper.selectAppointmentInterviewerIds(appointmentId);
        if (interviewerIds == null || interviewerIds.isEmpty())
        {
            interviewerIds = new ArrayList<>();
            interviewerIds.add(interviewerId);
        }
        int mode = resolveMode(intOf(row.get("stageType")), interviewerIds.size());
        if (row.get("appointmentStageType") == null)
        {
            log.warn("面试预约未固化阶段类型，回退使用流程阶段类型，appointmentId={}", appointmentId);
        }
        // 纯AI 模式没有人工面试官，保持名单为空；其余模式以预约名单为准
        List<Long> selected = mode == MODE_AI_ONLY ? new ArrayList<>() : interviewerIds;
        Map<String, Object> link = conferenceService.createRoomLink(interviewerId, candidateUserId,
                longOf(row.get("positionId")), longOf(row.get("stageId")), null, mode, selected, null,
                appointmentId);
        String token = str(link.get("token"));
        if (StringUtils.isEmpty(token))
        {
            throw new IllegalStateException("会议链接生成失败");
        }
        String inviteUrl = trimTrailingSlash(candidateAppUrl) + "/conference-join?token=" + token;
        // 先按企业模板发站内提醒，再发带会议入口的 IM 卡片；模板停用/缺失不阻断卡片。
        interviewNotificationService.sendReminder(row, inviteUrl, inviteLeadMinutes);
        ImMessage message = new ImMessage();
        message.setContent(buildInviteContent(row, inviteUrl));
        // 发起人与候选人建立会话并发送邀约；消息失败时整笔回滚，由下一轮重试复用同一场次
        imService.sendMessage(message, interviewerId, candidateUserId);
        conferenceMapper.saveAppointmentMeetingUrl(appointmentId, inviteUrl);
        conferenceMapper.markAutomationStatus(appointmentId, AUTO_INVITED, null, AUTO_PENDING);
        return link;
    }

    @Override
    public void recordFailure(Long appointmentId, String error)
    {
        if (appointmentId == null)
        {
            return;
        }
        conferenceMapper.recordAutomationError(appointmentId, truncate(error), maxAttempts);
    }

    @Override
    public int closeExpiredAiSessions()
    {
        String endBefore = TIME.format(nowInZone().minusMinutes(autoFinishGraceMinutes));
        List<Map<String, Object>> rows = conferenceMapper.selectExpiredAiSessions(endBefore, batchSize);
        int closed = 0;
        for (Map<String, Object> row : rows)
        {
            Long sessionId = longOf(row.get("sessionId"));
            Long appointmentId = longOf(row.get("appointmentId"));
            if (sessionId == null)
            {
                continue;
            }
            try
            {
                conferenceService.finishBySystem(sessionId, "预约结束自动收口");
                if (appointmentId != null)
                {
                    conferenceMapper.markAutomationStatus(appointmentId, AUTO_CLOSED, null, null);
                }
                closed++;
            }
            catch (Exception e)
            {
                log.warn("纯AI场次自动收口失败，sessionId={}", sessionId, e);
            }
        }
        return closed;
    }

    @Override
    public int markNoShow()
    {
        String endBefore = TIME.format(nowInZone().minusMinutes(autoFinishGraceMinutes));
        List<Map<String, Object>> rows = conferenceMapper.selectNoShowAppointments(endBefore, batchSize);
        int marked = 0;
        for (Map<String, Object> row : rows)
        {
            Long appointmentId = longOf(row.get("appointmentId"));
            if (appointmentId == null
                    || conferenceMapper.markAutomationStatus(appointmentId, AUTO_NO_SHOW, null, AUTO_INVITED) != 1)
            {
                continue;
            }
            Long interviewerId = longOf(row.get("interviewerId"));
            if (interviewerId != null)
            {
                String title = "面试未参加提醒";
                String content = "候选人在预约时间 " + str(row.get("startText")) + " 未进入「"
                        + str(row.get("positionTitle")) + "」面试，请人工跟进。";
                conferenceMapper.insertSystemMessage(interviewerId, title, content);
            }
            marked++;
        }
        return marked;
    }

    @Override
    public void invalidate(Long appointmentId, String reason)
    {
        if (appointmentId == null)
        {
            return;
        }
        conferenceMapper.markAutomationStatus(appointmentId, AUTO_INVALID, truncate(reason), null);
        try
        {
            // 终止未结束场次，避免取消后的旧链接仍可进入
            conferenceService.abortByAppointment(appointmentId, reason);
        }
        catch (Exception e)
        {
            log.warn("终止预约关联场次失败，appointmentId={}", appointmentId, e);
        }
    }

    /**
     * 按阶段类型推导面试模式：4-纯AI，2-AI+单面试官，3-无AI纯人工；
     * 未识别阶段时按面试官人数回落到 AI+单面试官 / AI+多面试官。
     */
    private int resolveMode(int stageType, int interviewerCount)
    {
        if (stageType == 4)
        {
            return MODE_AI_ONLY;
        }
        if (stageType == 2)
        {
            return interviewerCount > 1 ? MODE_AI_MULTI : MODE_AI_ONE;
        }
        if (stageType == 3)
        {
            return MODE_HUMAN_ONLY;
        }
        return interviewerCount > 1 ? MODE_AI_MULTI : MODE_AI_ONE;
    }

    private String buildInviteContent(Map<String, Object> row, String inviteUrl)
    {
        StringBuilder content = new StringBuilder("【面试邀请");
        String stageName = str(row.get("stageName"));
        if (StringUtils.isNotEmpty(stageName))
        {
            content.append("·").append(stageName);
        }
        content.append("】");
        String companyName = str(row.get("companyName"));
        if (StringUtils.isNotEmpty(companyName))
        {
            content.append(companyName).append(" ");
        }
        String positionTitle = str(row.get("positionTitle"));
        if (StringUtils.isNotEmpty(positionTitle))
        {
            content.append(positionTitle).append(" ");
        }
        content.append("视频面试");
        String startText = str(row.get("startText"));
        if (StringUtils.isNotEmpty(startText))
        {
            content.append("，时间：").append(startText);
        }
        content.append("，请点击链接进入：").append(inviteUrl);
        return content.toString();
    }

    private String lockBefore()
    {
        return TIME.format(nowInZone().minusMinutes(retryMinutes));
    }

    private LocalDateTime nowInZone()
    {
        return LocalDateTime.now(ZoneId.of(StringUtils.isEmpty(interviewZoneId) ? "Asia/Shanghai" : interviewZoneId));
    }

    private String trimTrailingSlash(String url)
    {
        if (StringUtils.isEmpty(url))
        {
            return "";
        }
        return url.endsWith("/") ? url.substring(0, url.length() - 1) : url;
    }

    private String truncate(String error)
    {
        if (error == null)
        {
            return null;
        }
        return error.length() > 255 ? error.substring(0, 255) : error;
    }

    private String str(Object value)
    {
        return value == null ? "" : String.valueOf(value);
    }

    private int intOf(Object value)
    {
        if (value instanceof Number)
        {
            return ((Number) value).intValue();
        }
        if (value == null)
        {
            return 0;
        }
        try
        {
            return Integer.parseInt(String.valueOf(value));
        }
        catch (NumberFormatException e)
        {
            return 0;
        }
    }

    private Long longOf(Object value)
    {
        if (value instanceof Number)
        {
            return ((Number) value).longValue();
        }
        if (value == null)
        {
            return null;
        }
        try
        {
            return Long.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException e)
        {
            return null;
        }
    }
}
