package com.ruoyi.web.controller.msg;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.system.service.IInterviewAutomationService;

/**
 * 面试自动化调度器：按候选预约逐个认领、单条失败不影响后续，
 * 邀约扫描异常不阻断收口与未参加标记。
 */
public class InterviewAutomationSchedulerTest
{
    private InterviewAutomationScheduler scheduler;
    private IInterviewAutomationService automationService;

    @BeforeEach
    void setUp()
    {
        automationService = mock(IInterviewAutomationService.class);
        scheduler = new InterviewAutomationScheduler();
        ReflectionTestUtils.setField(scheduler, "automationEnabled", true);
        ReflectionTestUtils.setField(scheduler, "automationService", automationService);
        when(automationService.closeExpiredAiSessions()).thenReturn(1);
        when(automationService.markNoShow()).thenReturn(2);
    }

    @Test
    void disabledSwitchStopsAllAutomation()
    {
        ReflectionTestUtils.setField(scheduler, "automationEnabled", false);
        scheduler.run();
        verifyNoInteractions(automationService);
    }

    @Test
    void invitesOnlyClaimedAppointments()
    {
        when(automationService.findInviteCandidates()).thenReturn(List.of(201L, 202L));
        when(automationService.claim(201L)).thenReturn(true);
        when(automationService.claim(202L)).thenReturn(false);

        scheduler.run();

        verify(automationService).releaseStaleLocks();
        verify(automationService).invite(201L);
        verify(automationService, never()).invite(202L);
        verify(automationService).closeExpiredAiSessions();
        verify(automationService).markNoShow();
    }

    @Test
    void singleInviteFailureIsRecordedAndOthersContinue()
    {
        when(automationService.findInviteCandidates()).thenReturn(List.of(201L, 202L));
        when(automationService.claim(201L)).thenReturn(true);
        when(automationService.claim(202L)).thenReturn(true);
        when(automationService.invite(201L)).thenThrow(new IllegalStateException("消息发送失败"));

        assertDoesNotThrow(() -> scheduler.run());

        verify(automationService).recordFailure(201L, "消息发送失败");
        verify(automationService).invite(202L);
    }

    @Test
    void inviteScanFailureDoesNotBlockClosingAndNoShow()
    {
        when(automationService.findInviteCandidates()).thenThrow(new IllegalStateException("数据库不可用"));

        assertDoesNotThrow(() -> scheduler.run());

        verify(automationService).closeExpiredAiSessions();
        verify(automationService).markNoShow();
    }

    @Test
    void closeFailureDoesNotBlockNoShow()
    {
        when(automationService.findInviteCandidates()).thenReturn(List.of());
        when(automationService.closeExpiredAiSessions()).thenThrow(new IllegalStateException("收口失败"));

        assertDoesNotThrow(() -> scheduler.run());

        verify(automationService).markNoShow();
    }
}
