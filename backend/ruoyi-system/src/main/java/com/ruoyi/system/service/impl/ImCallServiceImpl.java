package com.ruoyi.system.service.impl;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.domain.ImCall;
import com.ruoyi.system.domain.ImMessage;
import com.ruoyi.system.domain.ImSession;
import com.ruoyi.system.mapper.ImCallMapper;
import com.ruoyi.system.mapper.ImMessageMapper;
import com.ruoyi.system.mapper.ImSessionMapper;
import com.ruoyi.system.service.IImCallService;
import com.ruoyi.system.service.ILiveKitTokenService;

/**
 * IM 一对一通话服务实现。
 *
 * 状态流转：ringing -> active -> ended；ringing 还可转 rejected / missed / cancelled。
 * 每次通话结束只落一条 type=6 的聊天记录，忙线也会落记录。
 */
@Service
public class ImCallServiceImpl implements IImCallService
{
    private static final int RINGING_TIMEOUT_SECONDS = 30;
    private static final int MAX_CALL_DURATION_SECONDS = 6 * 60 * 60;
    private static final String CALL_SUMMARY_PREFIX = "[通话]";

    @Autowired
    private ImCallMapper callMapper;

    @Autowired
    private ImMessageMapper messageMapper;

    @Autowired
    private ImSessionMapper sessionMapper;

    @Autowired
    private ILiveKitTokenService liveKitTokenService;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Override
    @Transactional
    public synchronized Map<String, Object> startCall(Long callerId, Long peerId, Integer mediaType)
    {
        if (callerId == null || peerId == null || peerId <= 0 || callerId.equals(peerId))
        {
            throw new ServiceException("缺少有效的聊天对象");
        }
        if (mediaType == null || (mediaType != ImCall.MEDIA_AUDIO && mediaType != ImCall.MEDIA_VIDEO))
        {
            throw new ServiceException("不支持的通话类型");
        }

        Date now = new Date();
        ImSession session = getOrCreateSession(callerId, peerId);
        expireRinging(callerId, now);
        expireRinging(peerId, now);

        ImCall callerBusy = callMapper.selectBusyCall(callerId, ringingSince(now));
        if (callerBusy != null)
        {
            return busyResult(callerId, peerId, session, mediaType, "您正在通话中", now);
        }
        ImCall peerBusy = callMapper.selectBusyCall(peerId, ringingSince(now));
        if (peerBusy != null)
        {
            return busyResult(callerId, peerId, session, mediaType, "该用户正在忙线", now);
        }

        ImCall call = new ImCall();
        call.setSessionId(session.getSessionId());
        call.setCallerId(callerId);
        call.setCalleeId(peerId);
        call.setMediaType(mediaType);
        call.setStatus(ImCall.STATUS_RINGING);
        call.setRoom("CALL-" + System.currentTimeMillis() + "-" + callerId + "-" + peerId);
        call.setStartedAt(now);
        call.setDuration(0);
        call.setRecorded(false);
        callMapper.insertCall(call);

        return callResult(call,
                sessionMapper.selectSessionByIdAndUser(call.getSessionId(), callerId),
                callerId, false, null);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> selectIncomingCall(Long userId)
    {
        Date now = new Date();
        expireRinging(userId, now);
        ImCall call = callMapper.selectIncomingCall(userId, ringingSince(now));
        if (call == null)
        {
            return null;
        }
        ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
        if (session == null)
        {
            return null;
        }
        return callResult(call, session, userId, true, null);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> getCall(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        requireParticipant(call, userId);
        expireIfRinging(call, new Date());
        ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
        return callResult(call, session, userId, false, null);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> acceptCall(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        if (!call.getCalleeId().equals(userId))
        {
            throw new ServiceException("只有被叫方可以接听通话");
        }
        Date now = new Date();
        if (isTerminal(call.getStatus()))
        {
            return terminalResult(call, userId);
        }
        if (isRingingExpired(call, now))
        {
            finishAndRecord(call, ImCall.STATUS_MISSED, now);
            return terminalResult(call, userId);
        }
        if (!ImCall.STATUS_RINGING.equals(call.getStatus()))
        {
            return callResult(call, sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId), userId, false, null);
        }

        ImCall busy = callMapper.selectBusyCallExcluding(userId, callId, ringingSince(now));
        if (busy != null)
        {
            finishAndRecord(call, ImCall.STATUS_BUSY, now);
            ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
            return callResult(call, session, userId, false, "该用户正在忙线");
        }
        ImCall callerBusy = callMapper.selectBusyCallExcluding(call.getCallerId(), callId, ringingSince(now));
        if (callerBusy != null)
        {
            finishAndRecord(call, ImCall.STATUS_BUSY, now);
            ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
            return callResult(call, session, userId, false, "对方正在忙线");
        }

        int updated = callMapper.updateActive(callId, now);
        if (updated == 0)
        {
            ImCall latest = requireCall(callId);
            return callResult(latest, sessionMapper.selectSessionByIdAndUser(latest.getSessionId(), userId), userId, false, null);
        }
        call.setStatus(ImCall.STATUS_ACTIVE);
        call.setConnectedAt(now);
        ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
        return callResult(call, session, userId, false, null);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> rejectCall(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        if (!call.getCalleeId().equals(userId))
        {
            throw new ServiceException("只有被叫方可以拒绝通话");
        }
        if (ImCall.STATUS_RINGING.equals(call.getStatus()))
        {
            Date now = new Date();
            if (isRingingExpired(call, now))
            {
                finishAndRecord(call, ImCall.STATUS_MISSED, now);
            }
            else
            {
                finishAndRecord(call, ImCall.STATUS_REJECTED, now);
            }
        }
        return terminalResult(call, userId);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> cancelCall(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        if (!call.getCallerId().equals(userId))
        {
            throw new ServiceException("只有主叫方可以取消通话");
        }
        if (ImCall.STATUS_RINGING.equals(call.getStatus()))
        {
            finishAndRecord(call, ImCall.STATUS_CANCELLED, new Date());
        }
        else if (ImCall.STATUS_ACTIVE.equals(call.getStatus()))
        {
            return endCall(userId, callId);
        }
        return terminalResult(call, userId);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> endCall(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        requireParticipant(call, userId);
        Date now = new Date();
        if (ImCall.STATUS_RINGING.equals(call.getStatus()))
        {
            finishAndRecord(call, ImCall.STATUS_CANCELLED, now);
        }
        else if (ImCall.STATUS_ACTIVE.equals(call.getStatus()))
        {
            finishAndRecord(call, ImCall.STATUS_ENDED, now);
        }
        ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
        return callResult(call, session, userId, false, null);
    }

    @Override
    @Transactional
    public synchronized Map<String, Object> issueCallToken(Long userId, Long callId)
    {
        ImCall call = requireCall(callId);
        requireParticipant(call, userId);
        expireIfRinging(call, new Date());
        // 主叫在等待对方接听时即可进入 LiveKit 房间，用于本地摄像头预览；
        // 被叫仍必须接通后才能入会，避免提前暴露媒体。
        boolean callerPreview = ImCall.STATUS_RINGING.equals(call.getStatus())
                && userId.equals(call.getCallerId())
                && Integer.valueOf(ImCall.MEDIA_VIDEO).equals(call.getMediaType());
        if (!ImCall.STATUS_ACTIVE.equals(call.getStatus()) && !callerPreview)
        {
            throw new ServiceException("通话尚未接通");
        }
        Map<String, Object> token = liveKitTokenService.issueCallToken(userId, call.getRoom());
        token.put("callId", call.getCallId());
        token.put("mediaType", call.getMediaType());
        return token;
    }

    private ImSession getOrCreateSession(Long callerId, Long peerId)
    {
        ImSession session = sessionMapper.selectSessionByUsers(callerId, peerId);
        if (session != null)
        {
            return session;
        }
        session = new ImSession();
        session.setUserAId(callerId);
        session.setUserBId(peerId);
        sessionMapper.insertSession(session);
        return session;
    }

    private ImCall requireCall(Long callId)
    {
        ImCall call = callId == null ? null : callMapper.selectCallById(callId);
        if (call == null)
        {
            throw new ServiceException("通话不存在或已结束");
        }
        return call;
    }

    private void requireParticipant(ImCall call, Long userId)
    {
        if (userId == null || (!userId.equals(call.getCallerId()) && !userId.equals(call.getCalleeId())))
        {
            throw new ServiceException("无权访问该通话");
        }
    }

    private boolean isTerminal(String status)
    {
        return ImCall.STATUS_ENDED.equals(status) || ImCall.STATUS_REJECTED.equals(status)
                || ImCall.STATUS_MISSED.equals(status) || ImCall.STATUS_CANCELLED.equals(status)
                || ImCall.STATUS_BUSY.equals(status);
    }

    private boolean isRingingExpired(ImCall call, Date now)
    {
        if (!ImCall.STATUS_RINGING.equals(call.getStatus()))
        {
            return false;
        }
        Date base = call.getUpdatedAt() == null ? call.getStartedAt() : call.getUpdatedAt();
        return base == null || now.getTime() - base.getTime() >= RINGING_TIMEOUT_SECONDS * 1000L;
    }

    private Date ringingSince(Date now)
    {
        return new Date(now.getTime() - RINGING_TIMEOUT_SECONDS * 1000L);
    }

    private void expireIfRinging(ImCall call, Date now)
    {
        if (isRingingExpired(call, now))
        {
            finishAndRecord(call, ImCall.STATUS_MISSED, now);
        }
    }

    private void expireRinging(Long userId, Date now)
    {
        List<ImCall> calls = callMapper.selectExpiredRinging(userId, ringingSince(now));
        if (calls == null || calls.isEmpty())
        {
            return;
        }
        for (ImCall call : new ArrayList<>(calls))
        {
            finishAndRecord(call, ImCall.STATUS_MISSED, now);
        }
    }

    private void finishAndRecord(ImCall call, String status, Date endedAt)
    {
        if (call == null || isTerminal(call.getStatus()))
        {
            return;
        }
        int duration = 0;
        if (ImCall.STATUS_ENDED.equals(status) && call.getConnectedAt() != null)
        {
            long seconds = Math.max(0L, (endedAt.getTime() - call.getConnectedAt().getTime()) / 1000L);
            duration = (int) Math.min(seconds, MAX_CALL_DURATION_SECONDS);
        }
        call.setStatus(status);
        call.setEndedAt(endedAt);
        call.setDuration(duration);
        int updated = callMapper.finishCall(call.getCallId(), status, endedAt, duration);
        if (updated == 0) {
            // 另一个线程已完成状态流转和记录，避免重复写聊天记录。
            return;
        }
        recordMessage(call);
    }

    private void recordMessage(ImCall call)
    {
        if (Boolean.TRUE.equals(call.getRecorded()))
        {
            return;
        }
        try
        {
            ImMessage message = new ImMessage();
            message.setSessionId(call.getSessionId());
            message.setSenderId(call.getCallerId());
            message.setType(6);
            message.setContent(objectMapper.writeValueAsString(callContent(call)));
            messageMapper.insertMessage(message);
            if (message.getMessageId() != null)
            {
                callMapper.markRecorded(call.getCallId(), message.getMessageId());
                call.setRecordMessageId(message.getMessageId());
            }
            call.setRecorded(true);

            ImSession session = sessionMapper.selectSessionByUsers(call.getCallerId(), call.getCalleeId());
            if (session != null)
            {
                sessionMapper.updateSessionOnSend(call.getSessionId(), callSummary(call), call.getCalleeId());
            }
        }
        catch (Exception ex)
        {
            throw new ServiceException("通话记录保存失败：" + ex.getMessage());
        }
    }

    private Map<String, Object> callContent(ImCall call)
    {
        Map<String, Object> content = new LinkedHashMap<>();
        content.put("kind", "im_call");
        content.put("callId", call.getCallId());
        content.put("mediaType", call.getMediaType());
        content.put("video", Integer.valueOf(ImCall.MEDIA_VIDEO).equals(call.getMediaType()));
        content.put("status", call.getStatus());
        content.put("duration", call.getDuration() == null ? 0 : call.getDuration());
        content.put("startedAt", date(call.getStartedAt()));
        content.put("connectedAt", date(call.getConnectedAt()));
        content.put("endedAt", date(call.getEndedAt()));
        return content;
    }

    private String callSummary(ImCall call)
    {
        String type = Integer.valueOf(ImCall.MEDIA_VIDEO).equals(call.getMediaType()) ? "视频通话" : "语音通话";
        if (ImCall.STATUS_ENDED.equals(call.getStatus()))
        {
            return CALL_SUMMARY_PREFIX + type + " " + formatDuration(call.getDuration());
        }
        if (ImCall.STATUS_MISSED.equals(call.getStatus()))
        {
            return CALL_SUMMARY_PREFIX + type + " 未接听";
        }
        if (ImCall.STATUS_REJECTED.equals(call.getStatus()))
        {
            return CALL_SUMMARY_PREFIX + type + " 已拒绝";
        }
        if (ImCall.STATUS_CANCELLED.equals(call.getStatus()))
        {
            return CALL_SUMMARY_PREFIX + type + " 已取消";
        }
        if (ImCall.STATUS_BUSY.equals(call.getStatus()))
        {
            return CALL_SUMMARY_PREFIX + type + " 忙线未接通";
        }
        return CALL_SUMMARY_PREFIX + type;
    }

    private String formatDuration(Integer seconds)
    {
        int value = seconds == null ? 0 : Math.max(0, seconds);
        return String.format("%02d:%02d", value / 60, value % 60);
    }

    private Map<String, Object> busyResult(Long callerId, Long peerId, ImSession session, Integer mediaType,
            String message, Date now)
    {
        ImCall call = new ImCall();
        call.setSessionId(session.getSessionId());
        call.setCallerId(callerId);
        call.setCalleeId(peerId);
        call.setMediaType(mediaType);
        call.setStatus(ImCall.STATUS_BUSY);
        call.setStartedAt(now);
        call.setEndedAt(now);
        call.setDuration(0);
        call.setRecorded(false);
        callMapper.insertCall(call);
        recordMessage(call);
        ImSession displaySession = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), callerId);
        return callResult(call, displaySession, callerId, false, message);
    }

    private Map<String, Object> terminalResult(ImCall call, Long userId)
    {
        ImSession session = sessionMapper.selectSessionByIdAndUser(call.getSessionId(), userId);
        return callResult(call, session, userId, false, null);
    }

    private Map<String, Object> callResult(ImCall call, ImSession session, Long userId, boolean incoming, String message)
    {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("callId", call.getCallId());
        result.put("sessionId", call.getSessionId());
        result.put("mediaType", call.getMediaType());
        result.put("video", Integer.valueOf(ImCall.MEDIA_VIDEO).equals(call.getMediaType()));
        result.put("status", call.getStatus());
        result.put("duration", liveDuration(call));
        result.put("room", call.getRoom());
        result.put("startedAt", date(call.getStartedAt()));
        result.put("connectedAt", date(call.getConnectedAt()));
        result.put("endedAt", date(call.getEndedAt()));
        result.put("incoming", incoming);
        result.put("busy", ImCall.STATUS_BUSY.equals(call.getStatus()));
        result.put("message", message);
        if (session != null)
        {
            result.put("peerId", session.getPeerId());
            result.put("peerName", session.getPeerName());
            result.put("peerAvatar", session.getPeerAvatar());
        }
        return result;
    }

    private int liveDuration(ImCall call)
    {
        if (ImCall.STATUS_ACTIVE.equals(call.getStatus()) && call.getConnectedAt() != null)
        {
            long seconds = Math.max(0L, (System.currentTimeMillis() - call.getConnectedAt().getTime()) / 1000L);
            return (int) Math.min(seconds, MAX_CALL_DURATION_SECONDS);
        }
        return call.getDuration() == null ? 0 : call.getDuration();
    }

    private String date(Date value)
    {
        return value == null ? null : new SimpleDateFormat("yyyy-MM-dd HH:mm:ss").format(value);
    }
}
