package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.EnterpriseSettingsMapper;

@ExtendWith(MockitoExtension.class)
class InterviewNotificationServiceImplTest
{
    @Mock private EnterpriseSettingsMapper settingsMapper;
    @Mock private ConferenceMapper conferenceMapper;
    @InjectMocks private InterviewNotificationServiceImpl service;

    private Map<String, Object> row()
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("appointmentId", 7L);
        row.put("appointmentStatus", 0);
        row.put("candidateUserId", 12L);
        row.put("candidateName", "若依");
        row.put("companyId", 1L);
        row.put("companyName", "示例企业");
        row.put("positionTitle", "Flutter 工程师");
        row.put("stageName", "技术面试");
        row.put("startText", "2026-12-09 20:00");
        return row;
    }

    @Test
    void createsBothDefaultTemplatesWhenCompanyHasNone()
    {
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_invite")).thenReturn(null);
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_remind")).thenReturn(null);

        service.ensureDefaultTemplates(1L);

        ArgumentCaptor<String> codes = ArgumentCaptor.forClass(String.class);
        ArgumentCaptor<String> contents = ArgumentCaptor.forClass(String.class);
        verify(settingsMapper, org.mockito.Mockito.times(2))
                .insertTemplate(eq(1L), codes.capture(), anyString(), contents.capture(), eq(1));
        assertTrue(codes.getAllValues().contains("interview_invite_c1"));
        assertTrue(codes.getAllValues().contains("interview_remind_c1"));
        assertTrue(contents.getAllValues().stream()
                .anyMatch(value -> value.contains("${reminder_lead_minutes}")));
        assertTrue(contents.getAllValues().stream()
                .noneMatch(value -> value.contains("提前 10 分钟")));
    }

    @Test
    void upgradesLegacyTenMinuteReminderWithoutTouchingInvite()
    {
        Map<String, Object> invite = new LinkedHashMap<>();
        invite.put("id", 3L);
        invite.put("content", "custom invite");
        Map<String, Object> remind = new LinkedHashMap<>();
        remind.put("id", 1L);
        remind.put("content", "${candidate_name}你好，你预约的「${position_name}」线上面试将于 ${interview_time} 开始，"
                + "请提前 10 分钟进入面试间完成设备检测。面试链接：${meeting_url}");
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_invite")).thenReturn(invite);
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_remind")).thenReturn(remind);

        service.ensureDefaultTemplates(1L);

        verify(settingsMapper).updateTemplateContent(eq(1L), eq(1L),
                org.mockito.ArgumentMatchers.argThat(value -> value.contains("${reminder_lead_minutes}")
                        && !value.contains("提前 10 分钟")));
    }

    @Test
    void sendsRenderedInviteNoticeToCandidateInbox()
    {
        Map<String, Object> invite = new LinkedHashMap<>();
        invite.put("id", 3L);
        invite.put("content", "custom invite");
        Map<String, Object> remind = new LinkedHashMap<>();
        remind.put("id", 1L);
        remind.put("content", "custom remind");
        Map<String, Object> enabled = new LinkedHashMap<>();
        enabled.put("title", "面试通知：${position_name} · ${interview_time}");
        enabled.put("content", "${candidate_name}你好，${company_name}邀请你参加「${position_name}」${stage_name}。"
                + "面试时间：${interview_time}。");
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(row());
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_invite")).thenReturn(invite);
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_remind")).thenReturn(remind);
        when(settingsMapper.selectEnabledTemplateByCodePrefix(1L, "interview_invite")).thenReturn(enabled);

        assertTrue(service.sendScheduledNotice(7L));

        ArgumentCaptor<String> title = ArgumentCaptor.forClass(String.class);
        ArgumentCaptor<String> content = ArgumentCaptor.forClass(String.class);
        verify(conferenceMapper).insertSystemMessage(eq(12L), title.capture(), content.capture());
        assertEquals("面试通知：Flutter 工程师 · 2026-12-09 20:00", title.getValue());
        assertTrue(content.getValue().contains("若依你好，示例企业邀请你参加「Flutter 工程师」技术面试"));
        assertTrue(content.getValue().contains("2026-12-09 20:00"));
        assertFalse(content.getValue().contains("${"));
    }

    @Test
    void skipsNoticeWhenAppointmentIsMissingOrInactive()
    {
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(null);
        assertFalse(service.sendScheduledNotice(7L));

        Map<String, Object> cancelled = row();
        cancelled.put("appointmentStatus", 2);
        when(conferenceMapper.selectAppointmentForAutomation(8L)).thenReturn(cancelled);
        assertFalse(service.sendScheduledNotice(8L));

        verify(conferenceMapper, never()).insertSystemMessage(org.mockito.ArgumentMatchers.anyLong(),
                anyString(), anyString());
    }

    @Test
    void rendersReminderWithMeetingUrlAndLeadMinutes()
    {
        Map<String, Object> appointment = row();
        Map<String, Object> template = new LinkedHashMap<>();
        template.put("title", "面试提醒：${position_name} · ${interview_time}");
        template.put("content", "${candidate_name}你好，你预约的「${position_name}」将在 ${reminder_lead_minutes} 分钟后开始。"
                + "面试链接：${meeting_url}");
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_invite")).thenReturn(Map.of("id", 3L));
        when(settingsMapper.selectCompanyTemplateByCodePrefix(1L, "interview_remind"))
                .thenReturn(Map.of("id", 1L));
        when(settingsMapper.selectEnabledTemplateByCodePrefix(1L, "interview_remind")).thenReturn(template);

        assertTrue(service.sendReminder(appointment, "https://meeting.example.com/join", 5));

        ArgumentCaptor<String> content = ArgumentCaptor.forClass(String.class);
        verify(conferenceMapper).insertSystemMessage(eq(12L), contains("面试提醒"), content.capture());
        assertTrue(content.getValue().contains("5 分钟后开始"));
        assertTrue(content.getValue().contains("https://meeting.example.com/join"));
    }
}
