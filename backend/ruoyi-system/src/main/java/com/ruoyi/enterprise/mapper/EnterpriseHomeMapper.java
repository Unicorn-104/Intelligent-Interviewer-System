package com.ruoyi.enterprise.mapper;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import org.apache.ibatis.annotations.Param;
import com.ruoyi.enterprise.domain.RecruitmentActivity;

public interface EnterpriseHomeMapper
{
    Long selectCompanyId(@Param("userId") Long userId);

    List<Map<String, Object>> countActivities(@Param("companyId") Long companyId,
            @Param("from") LocalDateTime from, @Param("to") LocalDateTime to);

    List<RecruitmentActivity> selectBriefs(@Param("companyId") Long companyId,
            @Param("from") LocalDateTime from, @Param("to") LocalDateTime to);

    List<RecruitmentActivity> selectActivities(@Param("companyId") Long companyId,
            @Param("from") LocalDateTime from, @Param("to") LocalDateTime to,
            @Param("beforeTime") LocalDateTime beforeTime,
            @Param("beforeKind") Integer beforeKind, @Param("beforeId") Long beforeId,
            @Param("limit") int limit);
}
