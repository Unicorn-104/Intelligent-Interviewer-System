package com.ruoyi.enterprise.service;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.domain.RecruitmentActivity;
import com.ruoyi.enterprise.mapper.EnterpriseHomeMapper;

class EnterpriseHomeServiceTest
{
    private final EnterpriseHomeMapper mapper = mock(EnterpriseHomeMapper.class);
    private final Clock clock = Clock.fixed(Instant.parse("2026-12-02T06:00:00Z"), ZoneOffset.UTC);
    private final EnterpriseHomeService service = new EnterpriseHomeService(mapper, clock);

    @BeforeEach void binding() { lenient().when(mapper.selectCompanyId(10L)).thenReturn(2L); }

    @Test void requiresApprovedCompanyWithoutDefaultCompanyFallback()
    {
        assertEquals(403, assertThrows(ServiceException.class, () -> service.home(99L)).getCode());
        assertEquals(401, assertThrows(ServiceException.class, () -> service.home(null)).getCode());
        verify(mapper, never()).countActivities(anyLong(), any(), any());
    }

    @Test void comparesChinaCalendarDayWithYesterdayAtTheSameTime()
    {
        LocalDateTime start = LocalDateTime.parse("2026-12-02T00:00:00");
        LocalDateTime end = LocalDateTime.parse("2026-12-02T14:00:01");
        when(mapper.countActivities(2L, start, end)).thenReturn(List.of(Map.of("kind", 1, "eventCount", 12L)));
        when(mapper.countActivities(2L, start.minusDays(1), end.minusDays(1)))
                .thenReturn(List.of(Map.of("kind", 1, "eventCount", 4L), Map.of("kind", 2, "eventCount", 2L)));
        when(mapper.selectBriefs(2L, start, end)).thenReturn(List.of(
                new RecruitmentActivity(1, 42L, 7L, "Test role", end.minusMinutes(2))));
        var result = service.home(10L);
        assertEquals("2026-12-02", result.date());
        assertEquals("2026-12-02T14:00:00+08:00", result.asOf());
        assertEquals(12, result.stats().applications().count());
        assertEquals(8, result.stats().applications().change());
        assertEquals(-2, result.stats().interviews().change());
        assertEquals(0, result.stats().positions().count());
        assertEquals(12, result.briefs().get(0).count());
        assertEquals("1-42", result.briefs().get(0).latest().id());
        assertEquals("application", result.briefs().get(0).kind());
    }

    @Test void cursorIncludesTimeKindAndSourceIdAndKeepsCompanyScope()
    {
        LocalDateTime time = LocalDateTime.parse("2026-12-02T10:00:00");
        var first = new RecruitmentActivity(2, 5L, 7L, "Test role", time);
        var next = new RecruitmentActivity(1, 5L, 7L, "Test role", time);
        when(mapper.selectActivities(eq(2L), any(), any(), isNull(), isNull(), isNull(), eq(2)))
                .thenReturn(List.of(first, next));
        var page = service.activities(10L, null, 1);
        assertEquals(1, page.items().size());
        assertNotNull(page.nextCursor());
        when(mapper.selectActivities(eq(2L), any(), any(), eq(time), eq(2), eq(5L), eq(2)))
                .thenReturn(List.of(next));
        var last = service.activities(10L, page.nextCursor(), 1);
        assertEquals("1-5", last.items().get(0).id());
        assertNull(last.nextCursor());
    }

    @Test void rejectsMalformedCursorsAndUnboundedPageSizesBeforeQuerying()
    {
        for (int size : new int[] {0, -1, 51, 10000})
            assertEquals(400, assertThrows(ServiceException.class, () -> service.activities(10L, null, size)).getCode());
        assertEquals(400, assertThrows(ServiceException.class, () -> service.activities(10L, "invalid!", 20)).getCode());
        verifyNoInteractions(mapper);
    }
}
