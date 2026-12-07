package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.TimeZone;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.mapper.ConferenceMapper;

/**
 * 面试入口时间窗：仅约束候选人，窗口为 [开始前 N 分钟, 结束时间)，
 * 已取消 / 已完成预约即使场次未结束也拒绝进入。
 */
public class ConferenceWindowTest
{
    private static final int EARLY_MINUTES = 10;
    private static final long MINUTE = 60_000L;

    private ConferenceServiceImpl service;
    private ConferenceMapper conferenceMapper;

    @BeforeEach
    void setUp()
    {
        conferenceMapper = mock(ConferenceMapper.class);
        service = new ConferenceServiceImpl();
        ReflectionTestUtils.setField(service, "conferenceMapper", conferenceMapper);
        ReflectionTestUtils.setField(service, "earlyJoinMinutes", EARLY_MINUTES);
    }

    private Map<String, Object> session(long startOffsetMin, long endOffsetMin, int sessionStatus, int appointmentStatus)
    {
        long now = System.currentTimeMillis();
        // MyBatis 在 LinkedHashMap 结果中返回 LocalDateTime，测试必须使用同一类型
        LocalDateTime start = LocalDateTime.ofInstant(Instant.ofEpochMilli(now + startOffsetMin * MINUTE), ZoneId.systemDefault());
        LocalDateTime end = LocalDateTime.ofInstant(Instant.ofEpochMilli(now + endOffsetMin * MINUTE), ZoneId.systemDefault());
        DateTimeFormatter format = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");
        DateTimeFormatter seconds = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
        // 时间窗按面试时区换算，不随 JVM 默认时区变化
        ZoneId interviewZone = ZoneId.of("Asia/Shanghai");
        Map<String, Object> ctx = new LinkedHashMap<>();
        ctx.put("sessionId", 301L);
        ctx.put("candidateUserId", 11L);
        ctx.put("status", sessionStatus);
        ctx.put("mode", 2);
        ctx.put("appointmentStatus", appointmentStatus);
        ctx.put("appointmentStart", start);
        ctx.put("appointmentEnd", end);
        ctx.put("appointmentStartAt", start.format(format));
        ctx.put("appointmentEndAt", end.format(format));
        ctx.put("appointmentStartText", LocalDateTime.ofInstant(Instant.ofEpochMilli(now + startOffsetMin * MINUTE), interviewZone).format(seconds));
        ctx.put("appointmentEndText", LocalDateTime.ofInstant(Instant.ofEpochMilli(now + endOffsetMin * MINUTE), interviewZone).format(seconds));
        return ctx;
    }

    private Map<String, Object> verify(Map<String, Object> ctx)
    {
        when(conferenceMapper.selectSessionByRoomToken("token")).thenReturn(ctx);
        return service.verifyRoomToken("token");
    }

    @Test
    void tooEarlyIsRejectedButWindowIsShown()
    {
        Map<String, Object> info = verify(session(11, 41, 0, 1));
        assertEquals(false, info.get("valid"));
        assertEquals("too_early", info.get("reason"));
        assertEquals("too_early", info.get("joinReason"));
        assertNotNull(info.get("joinWindowStart"));
        assertNotNull(info.get("joinWindowEnd"));
    }

    @Test
    void withinWindowIsValid()
    {
        Map<String, Object> info = verify(session(5, 35, 0, 1));
        assertEquals(true, info.get("valid"));
        assertNull(info.get("reason"));
        assertNull(info.get("joinReason"));
        assertEquals(true, info.get("canJoin"));
    }

    @Test
    void expiredIsRejected()
    {
        Map<String, Object> info = verify(session(-60, -1, 1, 1));
        assertEquals(false, info.get("valid"));
        assertEquals("expired", info.get("reason"));
    }

    @Test
    void cancelledAppointmentIsRejectedEvenWithinWindow()
    {
        Map<String, Object> info = verify(session(5, 35, 0, 2));
        assertEquals(false, info.get("valid"));
        assertEquals("cancelled", info.get("reason"));
    }

    @Test
    void completedAppointmentIsRejected()
    {
        Map<String, Object> info = verify(session(5, 35, 0, 3));
        assertEquals(false, info.get("valid"));
        assertEquals("completed", info.get("reason"));
    }

    @Test
    void finishedSessionTakesPriorityAsFinishedReason()
    {
        Map<String, Object> info = verify(session(5, 35, 2, 1));
        assertEquals(false, info.get("valid"));
        assertEquals("finished", info.get("reason"));
        assertEquals("本场面试已结束", info.get("joinReasonText"));
    }

    @Test
    void candidateCannotJoinBeforeWindow()
    {
        when(conferenceMapper.selectSessionByRoomToken("token")).thenReturn(session(11, 41, 0, 1));
        ServiceException error = assertThrows(ServiceException.class, () -> service.joinByRoomToken(11L, "token"));
        assertTrue(error.getMessage().contains("面试尚未开始"));
    }

    @Test
    void candidateCannotRejoinCancelledAppointment()
    {
        when(conferenceMapper.selectSessionByRoomToken("token")).thenReturn(session(5, 35, 0, 2));
        ServiceException error = assertThrows(ServiceException.class, () -> service.joinByRoomToken(11L, "token"));
        assertTrue(error.getMessage().contains("已取消"));
    }

    @Test
    void candidateCannotJoinExpiredAppointment()
    {
        when(conferenceMapper.selectSessionByRoomToken("token")).thenReturn(session(-60, -1, 1, 1));
        ServiceException error = assertThrows(ServiceException.class, () -> service.joinByRoomToken(11L, "token"));
        assertTrue(error.getMessage().contains("面试已结束"));
    }

    @Test
    void candidateCannotStartBeforeWindow()
    {
        Map<String, Object> ctx = session(11, 41, 0, 1);
        ctx.put("consent", 1);
        when(conferenceMapper.selectSessionContext(301L)).thenReturn(ctx);
        ServiceException error = assertThrows(ServiceException.class, () -> service.startSession(11L, 301L));
        assertTrue(error.getMessage().contains("面试尚未开始"));
    }

    @Test
    void candidateCannotReadProgressBeforeStart()
    {
        when(conferenceMapper.selectSessionContext(301L)).thenReturn(session(5, 35, 0, 1));
        ServiceException error = assertThrows(ServiceException.class, () -> service.getProgress(11L, 301L));
        assertEquals("面试尚未开始", error.getMessage());
    }

    @Test
    void candidateCannotSubmitAnswerBeforeStart()
    {
        when(conferenceMapper.selectSessionContext(301L)).thenReturn(session(5, 35, 0, 1));
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("content", "answer");
        ServiceException error = assertThrows(ServiceException.class, () -> service.submitAnswer(11L, 301L, body));
        assertEquals("面试尚未开始", error.getMessage());
    }

    @Test
    void startedCandidateCanReenterOutsideWindow()
    {
        Map<String, Object> ctx = session(11, 41, 1, 1);
        ctx.put("role", "CANDIDATE");
        assertDoesNotThrow(() -> service.assertCandidateWindow(ctx));
        assertDoesNotThrow(() -> service.assertCandidateStarted(ctx));
    }

    @Test
    void hrIsNotBlockedByWindow()
    {
        Map<String, Object> ctx = session(11, 41, 0, 1);
        ctx.put("role", "HR");
        assertDoesNotThrow(() -> service.assertCandidateWindow(ctx));
    }

    @Test
    void windowIsIndependentOfJvmTimeZone()
    {
        TimeZone original = TimeZone.getDefault();
        try
        {
            TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
            assertEquals(true, verify(session(5, 35, 0, 1)).get("valid"));
            assertEquals("too_early", verify(session(11, 41, 0, 1)).get("reason"));
        }
        finally
        {
            TimeZone.setDefault(original);
        }
    }
}
