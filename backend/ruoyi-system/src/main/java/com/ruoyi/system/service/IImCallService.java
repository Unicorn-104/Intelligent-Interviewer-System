package com.ruoyi.system.service;

import java.util.Map;

/**
 * IM 一对一语音/视频通话服务。
 *
 * 仅负责聊天中的通话状态与通话记录，不复用面试场次、候选人、录制和招聘流程。
 *
 * @author ruoyi
 */
public interface IImCallService
{
    Map<String, Object> startCall(Long callerId, Long peerId, Integer mediaType);

    Map<String, Object> selectIncomingCall(Long userId);

    Map<String, Object> getCall(Long userId, Long callId);

    Map<String, Object> acceptCall(Long userId, Long callId);

    Map<String, Object> rejectCall(Long userId, Long callId);

    Map<String, Object> cancelCall(Long userId, Long callId);

    Map<String, Object> endCall(Long userId, Long callId);

    Map<String, Object> issueCallToken(Long userId, Long callId);
}
