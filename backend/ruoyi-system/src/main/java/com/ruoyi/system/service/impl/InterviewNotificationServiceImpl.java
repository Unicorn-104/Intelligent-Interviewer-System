package com.ruoyi.system.service.impl;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.EnterpriseSettingsMapper;
import com.ruoyi.system.service.IInterviewNotificationService;

/**
 * 面试通知模板渲染与站内消息下发。
 *
 * 面试通知/提醒统一写入 t_msg，面试会议入口仍由 IM 面试卡片承载。
 */
@Service
public class InterviewNotificationServiceImpl implements IInterviewNotificationService
{
    private static final Logger log = LoggerFactory.getLogger(InterviewNotificationServiceImpl.class);

    private static final String INVITE_PREFIX = "interview_invite";
    private static final String REMIND_PREFIX = "interview_remind";
    private static final String DEFAULT_INVITE_TITLE = "面试通知：${position_name} · ${interview_time}";
    private static final String DEFAULT_INVITE_CONTENT = "${candidate_name}你好，${company_name}邀请你参加「"
            + "${position_name}」${stage_name}。面试时间：${interview_time}。面试开始前 "
            + "${reminder_lead_minutes} 分钟会发送面试提醒和会议入口，请提前做好准备。";
    private static final String DEFAULT_REMIND_TITLE = "面试提醒：${position_name} · ${interview_time}";
    private static final String DEFAULT_REMIND_CONTENT = "${candidate_name}你好，你预约的「"
            + "${position_name}」线上面试将在 ${reminder_lead_minutes} 分钟后开始（${interview_time}）。"
            + "请及时进入面试间。面试链接：${meeting_url}";
    /** 历史默认文案；只校正这一条，不覆盖企业自行修改过的内容。 */
    private static final String LEGACY_REMIND_CONTENT = "${candidate_name}你好，你预约的「"
            + "${position_name}」线上面试将于 ${interview_time} 开始，请提前 10 分钟进入面试间完成设备检测。"
            + "面试链接：${meeting_url}";

    private static final Pattern UNRESOLVED = Pattern.compile("\\$\\{[^}]+}");

    @Autowired
    private EnterpriseSettingsMapper settingsMapper;

    @Autowired
    private ConferenceMapper conferenceMapper;

    @Value("${ruoyi.interview.invite-lead-minutes:5}")
    private long inviteLeadMinutes;

    @Override
    public void ensureDefaultTemplates(Long companyId)
    {
        if (companyId == null)
        {
            return;
        }
        Map<String, Object> invite = settingsMapper.selectCompanyTemplateByCodePrefix(companyId, INVITE_PREFIX);
        if (invite == null || invite.isEmpty())
        {
            settingsMapper.insertTemplate(companyId, INVITE_PREFIX + "_c" + companyId,
                    DEFAULT_INVITE_TITLE, DEFAULT_INVITE_CONTENT, 1);
        }
        Map<String, Object> remind = settingsMapper.selectCompanyTemplateByCodePrefix(companyId, REMIND_PREFIX);
        if (remind == null || remind.isEmpty())
        {
            settingsMapper.insertTemplate(companyId, REMIND_PREFIX + "_c" + companyId,
                    DEFAULT_REMIND_TITLE, DEFAULT_REMIND_CONTENT, 1);
        }
        else if (LEGACY_REMIND_CONTENT.equals(str(remind.get("content"))))
        {
            // 5 分钟提醒上线后，旧版本内置的「提前 10 分钟」默认文案不再适用。
            settingsMapper.updateTemplateContent(longOf(remind.get("id")), companyId, DEFAULT_REMIND_CONTENT);
        }
    }

    @Override
    public boolean sendScheduledNotice(Long appointmentId)
    {
        try
        {
            Map<String, Object> row = conferenceMapper.selectAppointmentForAutomation(appointmentId);
            if (row == null || row.isEmpty() || row.get("appointmentStatus") == null
                    || !active(intOf(row.get("appointmentStatus"))))
            {
                return false;
            }
            Long receiverId = longOf(row.get("candidateUserId"));
            Long companyId = longOf(row.get("companyId"));
            if (receiverId == null || companyId == null)
            {
                return false;
            }
            ensureDefaultTemplates(companyId);
            Map<String, Object> template = settingsMapper.selectEnabledTemplateByCodePrefix(companyId, INVITE_PREFIX);
            if (template == null || template.isEmpty())
            {
                return false;
            }
            Map<String, String> values = values(row, null, inviteLeadMinutes);
            String title = render(str(template.get("title")), values, "面试通知");
            String content = render(str(template.get("content")), values, "");
            if (StringUtils.isEmpty(content))
            {
                return false;
            }
            conferenceMapper.insertSystemMessage(receiverId, clip(title, 200), clip(content, 2000));
            return true;
        }
        catch (Exception e)
        {
            log.warn("面试通知发送失败，appointmentId={}", appointmentId, e);
            return false;
        }
    }

    @Override
    public boolean sendReminder(Map<String, Object> appointment, String meetingUrl, long leadMinutes)
    {
        try
        {
            if (appointment == null || appointment.isEmpty())
            {
                return false;
            }
            Long receiverId = longOf(appointment.get("candidateUserId"));
            Long companyId = longOf(appointment.get("companyId"));
            if (receiverId == null || companyId == null)
            {
                return false;
            }
            ensureDefaultTemplates(companyId);
            Map<String, Object> template = settingsMapper.selectEnabledTemplateByCodePrefix(companyId, REMIND_PREFIX);
            if (template == null || template.isEmpty())
            {
                return false;
            }
            Map<String, String> values = values(appointment, meetingUrl, leadMinutes);
            String title = render(str(template.get("title")), values, "面试提醒");
            String content = render(str(template.get("content")), values, "");
            if (StringUtils.isEmpty(content))
            {
                return false;
            }
            conferenceMapper.insertSystemMessage(receiverId, clip(title, 200), clip(content, 2000));
            return true;
        }
        catch (Exception e)
        {
            log.warn("面试提醒发送失败，appointmentId={}", appointment.get("appointmentId"), e);
            return false;
        }
    }

    private Map<String, String> values(Map<String, Object> row, String meetingUrl, long leadMinutes)
    {
        Map<String, String> values = new LinkedHashMap<>();
        values.put("candidate_name", first(row.get("candidateName"), "候选人"));
        values.put("company_name", first(row.get("companyName"), "企业"));
        values.put("position_name", first(row.get("positionTitle"), "应聘岗位"));
        values.put("stage_name", first(row.get("stageName"), "面试"));
        values.put("interview_time", first(row.get("startText"), ""));
        values.put("meeting_url", StringUtils.isEmpty(meetingUrl) ? "" : meetingUrl);
        values.put("reminder_lead_minutes", String.valueOf(Math.max(1, leadMinutes)));
        return values;
    }

    private String render(String template, Map<String, String> values, String fallback)
    {
        if (StringUtils.isEmpty(template))
        {
            return fallback;
        }
        String text = template;
        for (Map.Entry<String, String> entry : values.entrySet())
        {
            text = text.replace("${" + entry.getKey() + "}", entry.getValue());
        }
        // 未配置的变量不把 ${xxx} 原样发给求职者。
        return UNRESOLVED.matcher(text).replaceAll("").trim();
    }

    private boolean active(int status)
    {
        return status == 0 || status == 1;
    }

    private String first(Object value, String fallback)
    {
        String text = str(value);
        return StringUtils.isEmpty(text) ? fallback : text;
    }

    private String str(Object value)
    {
        return value == null ? null : String.valueOf(value);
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
            return value == null ? 0 : Integer.parseInt(String.valueOf(value));
        }
        catch (NumberFormatException e)
        {
            return 0;
        }
    }

    private String clip(String value, int max)
    {
        if (value == null || value.length() <= max)
        {
            return value;
        }
        return value.substring(0, max);
    }
}
