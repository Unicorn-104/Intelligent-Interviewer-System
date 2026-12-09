package com.ruoyi.system.service.impl;

import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.service.IConferenceService;
import com.ruoyi.system.service.IInterviewAutomationService;
import com.ruoyi.system.service.IInterviewEntryService;

/**
 * 招聘者从首页/面试日程点击「开始面试」时的服务端入口。
 *
 * 与旧的手工发邀请不同：这里不再向聊天发送额外消息；若自动流程尚未生成场次，
 * 会复用自动邀约逻辑创建场次、发提醒和面试卡片，再把会议上下文交给客户端。
 */
@Service
public class InterviewEntryServiceImpl implements IInterviewEntryService
{
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    @Autowired
    private ConferenceMapper conferenceMapper;

    @Autowired
    private IConferenceService conferenceService;

    @Autowired
    private IInterviewAutomationService interviewAutomationService;

    @Value("${ruoyi.interview.entry-lead-minutes:5}")
    private long entryLeadMinutes;

    @Value("${ruoyi.interview.zone:Asia/Shanghai}")
    private String interviewZoneId;

    @Override
    public Map<String, Object> enterAppointment(Long userId, Long appointmentId)
    {
        if (userId == null || appointmentId == null)
        {
            throw new ServiceException("面试信息不完整");
        }
        Map<String, Object> row = conferenceMapper.selectAppointmentForAutomation(appointmentId);
        if (row == null || row.isEmpty())
        {
            throw new ServiceException("面试预约不存在");
        }
        Long companyId = longOf(row.get("companyId"));
        Long userCompanyId = conferenceMapper.selectCompanyIdByUser(userId);
        if (userCompanyId == null && SecurityUtils.isAdmin(userId))
        {
            userCompanyId = companyId;
        }
        if (companyId == null || !companyId.equals(userCompanyId))
        {
            throw new ServiceException("无权进入该面试");
        }
        int appointmentStatus = intOf(row.get("appointmentStatus"));
        if (appointmentStatus != 0 && appointmentStatus != 1)
        {
            throw new ServiceException("面试已取消或已完成，无法进入");
        }
        LocalDateTime start = parse(row.get("startAtText"));
        LocalDateTime end = parse(row.get("endAtText"));
        LocalDateTime now = LocalDateTime.now(ZoneId.of(interviewZoneId));
        if (start == null)
        {
            throw new ServiceException("面试时间异常，无法进入");
        }
        if (now.isBefore(start.minusMinutes(Math.max(0, entryLeadMinutes))))
        {
            throw new ServiceException("面试开始前 " + entryLeadMinutes + " 分钟才能进入");
        }
        if (end != null && now.isAfter(end))
        {
            throw new ServiceException("面试已结束");
        }
        Long primary = longOf(row.get("interviewerId"));
        List<Long> assigned = conferenceMapper.selectAppointmentInterviewerIds(appointmentId);
        if (assigned != null && !assigned.isEmpty() && !assigned.contains(userId) && !userId.equals(primary))
        {
            throw new ServiceException("无权进入该面试");
        }

        Long sessionId = longOf(row.get("sessionId"));
        int autoStatus = intOf(row.get("autoStatus"));
        if (autoStatus == 1 && sessionId != null)
        {
            return conferenceService.getSessionContext(userId, sessionId);
        }
        if (autoStatus == 2 || autoStatus == 3 || autoStatus == 4)
        {
            throw new ServiceException("面试已结束或不可进入");
        }

        // 自动任务尚未发出提醒/卡片，或场次缺失：复用自动邀约流程补齐，再返回场次。
        Map<String, Object> link = interviewAutomationService.invite(appointmentId);
        Long inviteSessionId = link == null ? null : longOf(link.get("sessionId"));
        if (inviteSessionId == null)
        {
            throw new ServiceException("面试场次尚未准备好，请稍后重试");
        }
        return conferenceService.getSessionContext(userId, inviteSessionId);
    }

    private LocalDateTime parse(Object value)
    {
        if (value == null)
        {
            return null;
        }
        try
        {
            return LocalDateTime.parse(String.valueOf(value), TIME);
        }
        catch (Exception e)
        {
            return null;
        }
    }

    private Long longOf(Object value)
    {
        if (value instanceof Number number)
        {
            return number.longValue();
        }
        try
        {
            return value == null ? null : Long.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException e)
        {
            return null;
        }
    }

    private int intOf(Object value)
    {
        if (value instanceof Number number)
        {
            return number.intValue();
        }
        try
        {
            return value == null ? -1 : Integer.parseInt(String.valueOf(value));
        }
        catch (NumberFormatException e)
        {
            return -1;
        }
    }
}
