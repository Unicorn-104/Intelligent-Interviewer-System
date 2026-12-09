package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.lenient;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.service.IConferenceService;
import com.ruoyi.system.service.IInterviewAutomationService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;

@ExtendWith(MockitoExtension.class)
class InterviewEntryServiceImplTest
{
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final ZoneId ZONE = ZoneId.of("Asia/Shanghai");

    @Mock private ConferenceMapper conferenceMapper;
    @Mock private IConferenceService conferenceService;
    @Mock private IInterviewAutomationService automationService;
    @InjectMocks private InterviewEntryServiceImpl service;

    @BeforeEach
    void setup()
    {
        ReflectionTestUtils.setField(service, "entryLeadMinutes", 5L);
        ReflectionTestUtils.setField(service, "interviewZoneId", "Asia/Shanghai");
    }

    private Map<String, Object> row(LocalDateTime start, int autoStatus, Long sessionId)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("appointmentId", 7L);
        row.put("appointmentStatus", 1);
        row.put("companyId", 1L);
        row.put("interviewerId", 9L);
        row.put("autoStatus", autoStatus);
        row.put("sessionId", sessionId);
        row.put("startAtText", TIME.format(start));
        row.put("endAtText", TIME.format(start.plusMinutes(30)));
        return row;
    }

    private void allowMember()
    {
        when(conferenceMapper.selectCompanyIdByUser(9L)).thenReturn(1L);
        lenient().when(conferenceMapper.selectAppointmentInterviewerIds(7L)).thenReturn(List.of(9L));
    }

    @Test
    void entersReadySessionAtFiveMinutesBeforeStart()
    {
        LocalDateTime start = LocalDateTime.now(ZONE).plusMinutes(5).minusSeconds(2);
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(row(start, 1, 88L));
        allowMember();
        when(conferenceService.getSessionContext(9L, 88L)).thenReturn(Map.<String, Object>of("sessionId", 88L));

        Map<String, Object> result = service.enterAppointment(9L, 7L);

        assertEquals(88L, result.get("sessionId"));
        verify(automationService, never()).invite(anyLong());
    }

    @Test
    void rejectsEntryBeforeFiveMinuteWindow()
    {
        LocalDateTime start = LocalDateTime.now(ZONE).plusMinutes(6);
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(row(start, 1, 88L));
        allowMember();

        assertThrows(ServiceException.class, () -> service.enterAppointment(9L, 7L));
        verify(conferenceService, never()).getSessionContext(anyLong(), anyLong());
        verify(automationService, never()).invite(anyLong());
    }

    @Test
    void buildsMissingSessionThroughAutomationThenEnters()
    {
        LocalDateTime start = LocalDateTime.now(ZONE).plusMinutes(5).minusSeconds(2);
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(row(start, 0, null));
        allowMember();
        when(automationService.invite(7L)).thenReturn(Map.<String, Object>of("sessionId", 99L));
        when(conferenceService.getSessionContext(9L, 99L)).thenReturn(Map.<String, Object>of("sessionId", 99L));

        Map<String, Object> result = service.enterAppointment(9L, 7L);

        assertEquals(99L, result.get("sessionId"));
        verify(automationService).invite(7L);
    }

    @Test
    void rejectsOtherCompanyAndCancelledAppointment()
    {
        LocalDateTime start = LocalDateTime.now(ZONE).plusMinutes(5).minusSeconds(2);
        Map<String, Object> otherCompany = row(start, 1, 88L);
        otherCompany.put("companyId", 2L);
        when(conferenceMapper.selectAppointmentForAutomation(7L)).thenReturn(otherCompany);
        when(conferenceMapper.selectCompanyIdByUser(9L)).thenReturn(1L);

        assertThrows(ServiceException.class, () -> service.enterAppointment(9L, 7L));

        Map<String, Object> cancelled = row(start, 1, 88L);
        cancelled.put("appointmentStatus", 2);
        when(conferenceMapper.selectAppointmentForAutomation(8L)).thenReturn(cancelled);
        assertThrows(ServiceException.class, () -> service.enterAppointment(9L, 8L));
        verify(conferenceService, never()).getSessionContext(anyLong(), anyLong());
    }
}
