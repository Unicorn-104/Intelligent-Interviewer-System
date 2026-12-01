package com.ruoyi.system.mapper;

import java.util.Date;
import java.util.List;
import org.apache.ibatis.annotations.Param;
import com.ruoyi.system.domain.ImCall;

/**
 * IM 一对一通话数据层
 *
 * @author ruoyi
 */
public interface ImCallMapper
{
    ImCall selectCallById(@Param("callId") Long callId);

    ImCall selectBusyCall(@Param("userId") Long userId, @Param("ringingSince") Date ringingSince);

    ImCall selectBusyCallExcluding(@Param("userId") Long userId, @Param("excludeCallId") Long excludeCallId,
            @Param("ringingSince") Date ringingSince);

    ImCall selectIncomingCall(@Param("calleeId") Long calleeId, @Param("ringingSince") Date ringingSince);

    List<ImCall> selectExpiredRinging(@Param("userId") Long userId, @Param("ringingSince") Date ringingSince);

    int insertCall(ImCall call);

    int updateActive(@Param("callId") Long callId, @Param("connectedAt") Date connectedAt);

    int finishCall(@Param("callId") Long callId, @Param("status") String status,
            @Param("endedAt") Date endedAt, @Param("duration") Integer duration);

    int markRecorded(@Param("callId") Long callId, @Param("messageId") Long messageId);
}
