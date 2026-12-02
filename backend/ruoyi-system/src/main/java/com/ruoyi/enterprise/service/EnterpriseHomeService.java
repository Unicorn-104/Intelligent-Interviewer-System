package com.ruoyi.enterprise.service;

import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.domain.RecruitmentActivity;
import com.ruoyi.enterprise.mapper.EnterpriseHomeMapper;

/** Enterprise-only recruitment feed derived from committed business records. */
@Service
public class EnterpriseHomeService
{
    private static final ZoneId ZONE = ZoneId.of("Asia/Shanghai");
    private final EnterpriseHomeMapper mapper;
    private final Clock clock;

    @Autowired
    public EnterpriseHomeService(EnterpriseHomeMapper mapper)
    {
        this(mapper, Clock.systemUTC());
    }

    public EnterpriseHomeService(EnterpriseHomeMapper mapper, Clock clock)
    {
        this.mapper = mapper;
        this.clock = clock;
    }

    public record Metric(long count, long change) { }
    public record Stats(Metric applications, Metric interviews, Metric positions) { }
    public record Activity(String id, String kind, Long positionId, String positionTitle, String occurredAt) { }
    public record Brief(String kind, long count, Activity latest) { }
    public record Home(String date, String timezone, String asOf, Stats stats, List<Brief> briefs) { }
    public record Page(List<Activity> items, String nextCursor) { }
    private record Cursor(LocalDateTime time, int kind, long id) { }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Home home(Long userId)
    {
        Long companyId = company(userId);
        LocalDateTime now = now();
        LocalDateTime start = now.toLocalDate().atStartOfDay();
        // DATETIME records have second precision; include the current second.
        LocalDateTime end = now.plusSeconds(1);
        Map<Integer, Long> today = counts(mapper.countActivities(companyId, start, end));
        Map<Integer, Long> previous = counts(mapper.countActivities(companyId, start.minusDays(1), end.minusDays(1)));
        Stats stats = new Stats(metric(today, previous, 1), metric(today, previous, 2), metric(today, previous, 3));
        List<Brief> briefs = new ArrayList<>();
        for (RecruitmentActivity row : mapper.selectBriefs(companyId, start, end))
        {
            briefs.add(new Brief(kind(row.kind()), today.getOrDefault(row.kind(), 0L), activity(row)));
        }
        return new Home(start.toLocalDate().toString(), ZONE.getId(), timestamp(now), stats, briefs);
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Page activities(Long userId, String cursorText, int pageSize)
    {
        if (pageSize < 1 || pageSize > 50) throw new ServiceException("每页条数须为 1–50", 400);
        Cursor cursor = decode(cursorText);
        Long companyId = company(userId);
        List<RecruitmentActivity> rows = mapper.selectActivities(companyId,
                LocalDateTime.of(1970, 1, 1, 0, 0), now().plusSeconds(1),
                cursor == null ? null : cursor.time(), cursor == null ? null : cursor.kind(),
                cursor == null ? null : cursor.id(), pageSize + 1);
        boolean more = rows.size() > pageSize;
        List<RecruitmentActivity> visible = rows.subList(0, Math.min(rows.size(), pageSize));
        String next = more ? encode(visible.get(visible.size() - 1)) : null;
        return new Page(visible.stream().map(this::activity).toList(), next);
    }

    private Long company(Long userId)
    {
        if (userId == null) throw new ServiceException("请先登录", 401);
        Long companyId = mapper.selectCompanyId(userId);
        if (companyId == null || companyId <= 0) throw new ServiceException("当前账号未绑定已启用的企业", 403);
        return companyId;
    }

    private LocalDateTime now()
    {
        return LocalDateTime.ofInstant(clock.instant(), ZONE).truncatedTo(ChronoUnit.SECONDS);
    }

    private static Map<Integer, Long> counts(List<Map<String, Object>> rows)
    {
        Map<Integer, Long> counts = new HashMap<>();
        for (Map<String, Object> row : rows)
        {
            counts.put(((Number) row.get("kind")).intValue(), ((Number) row.get("eventCount")).longValue());
        }
        return counts;
    }

    private static Metric metric(Map<Integer, Long> today, Map<Integer, Long> previous, int kind)
    {
        long count = today.getOrDefault(kind, 0L);
        return new Metric(count, count - previous.getOrDefault(kind, 0L));
    }

    private Activity activity(RecruitmentActivity row)
    {
        return new Activity(row.kind() + "-" + row.sourceId(), kind(row.kind()), row.positionId(),
                row.positionTitle(), timestamp(row.occurredAt()));
    }

    private static String timestamp(LocalDateTime time)
    {
        return time.atOffset(ZoneOffset.ofHours(8)).format(DateTimeFormatter.ISO_OFFSET_DATE_TIME);
    }

    private static String kind(int kind)
    {
        return switch (kind) { case 1 -> "application"; case 2 -> "interview"; case 3 -> "position";
            default -> throw new IllegalArgumentException("Unknown activity kind"); };
    }

    private static String encode(RecruitmentActivity row)
    {
        String text = row.occurredAt() + "|" + row.kind() + "|" + row.sourceId();
        return Base64.getUrlEncoder().withoutPadding().encodeToString(text.getBytes(StandardCharsets.UTF_8));
    }

    private static Cursor decode(String text)
    {
        if (text == null || text.isBlank()) return null;
        try
        {
            if (text.length() > 128) throw new IllegalArgumentException();
            String[] parts = new String(Base64.getUrlDecoder().decode(text), StandardCharsets.UTF_8).split("\\|", -1);
            if (parts.length != 3) throw new IllegalArgumentException();
            Cursor cursor = new Cursor(LocalDateTime.parse(parts[0]), Integer.parseInt(parts[1]), Long.parseLong(parts[2]));
            if (cursor.kind() < 1 || cursor.kind() > 3 || cursor.id() <= 0) throw new IllegalArgumentException();
            return cursor;
        }
        catch (RuntimeException ex)
        {
            throw new ServiceException("动态分页游标无效，请刷新列表", 400);
        }
    }
}
