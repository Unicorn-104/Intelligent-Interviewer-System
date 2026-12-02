package com.ruoyi.enterprise.domain;

import java.time.LocalDateTime;

/** One real business record; timestamps are database wall-clock time in UTC+8. */
public record RecruitmentActivity(Integer kind, Long sourceId, Long positionId,
        String positionTitle, LocalDateTime occurredAt)
{
}
