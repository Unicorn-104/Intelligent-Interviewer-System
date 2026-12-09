package com.ruoyi.system.domain;

import java.io.Serializable;
import java.util.Date;
import com.fasterxml.jackson.annotation.JsonFormat;

/**
 * IM 语音/视频通话对象 t_im_call
 *
 * 该表只服务聊天中的一对一通话，与岗位、面试场次和招聘流程无关。
 *
 * @author ruoyi
 */
public class ImCall implements Serializable
{
    private static final long serialVersionUID = 1L;

    public static final String STATUS_RINGING = "ringing";
    public static final String STATUS_ACTIVE = "active";
    public static final String STATUS_ENDED = "ended";
    public static final String STATUS_REJECTED = "rejected";
    public static final String STATUS_MISSED = "missed";
    public static final String STATUS_CANCELLED = "cancelled";
    public static final String STATUS_BUSY = "busy";

    public static final int MEDIA_AUDIO = 1;
    public static final int MEDIA_VIDEO = 2;

    private Long callId;
    private Long sessionId;
    private Long callerId;
    private Long calleeId;
    private Integer mediaType;
    private String status;
    private String room;
    @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss", timezone = "Asia/Shanghai")
    private Date startedAt;
    @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss", timezone = "Asia/Shanghai")
    private Date connectedAt;
    @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss", timezone = "Asia/Shanghai")
    private Date endedAt;
    private Integer duration;
    private Boolean recorded;
    private Long recordMessageId;
    @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss", timezone = "Asia/Shanghai")
    private Date createdAt;
    @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss", timezone = "Asia/Shanghai")
    private Date updatedAt;

    /** 查询结果：相对当前用户的对方账号 */
    private Long peerId;
    /** 查询结果：相对当前用户的对方昵称 */
    private String peerName;
    /** 查询结果：相对当前用户的对方头像 */
    private String peerAvatar;

    public Long getCallId()
    {
        return callId;
    }

    public void setCallId(Long callId)
    {
        this.callId = callId;
    }

    public Long getSessionId()
    {
        return sessionId;
    }

    public void setSessionId(Long sessionId)
    {
        this.sessionId = sessionId;
    }

    public Long getCallerId()
    {
        return callerId;
    }

    public void setCallerId(Long callerId)
    {
        this.callerId = callerId;
    }

    public Long getCalleeId()
    {
        return calleeId;
    }

    public void setCalleeId(Long calleeId)
    {
        this.calleeId = calleeId;
    }

    public Integer getMediaType()
    {
        return mediaType;
    }

    public void setMediaType(Integer mediaType)
    {
        this.mediaType = mediaType;
    }

    public String getStatus()
    {
        return status;
    }

    public void setStatus(String status)
    {
        this.status = status;
    }

    public String getRoom()
    {
        return room;
    }

    public void setRoom(String room)
    {
        this.room = room;
    }

    public Date getStartedAt()
    {
        return startedAt;
    }

    public void setStartedAt(Date startedAt)
    {
        this.startedAt = startedAt;
    }

    public Date getConnectedAt()
    {
        return connectedAt;
    }

    public void setConnectedAt(Date connectedAt)
    {
        this.connectedAt = connectedAt;
    }

    public Date getEndedAt()
    {
        return endedAt;
    }

    public void setEndedAt(Date endedAt)
    {
        this.endedAt = endedAt;
    }

    public Integer getDuration()
    {
        return duration;
    }

    public void setDuration(Integer duration)
    {
        this.duration = duration;
    }

    public Boolean getRecorded()
    {
        return recorded;
    }

    public void setRecorded(Boolean recorded)
    {
        this.recorded = recorded;
    }

    public Long getRecordMessageId()
    {
        return recordMessageId;
    }

    public void setRecordMessageId(Long recordMessageId)
    {
        this.recordMessageId = recordMessageId;
    }

    public Date getCreatedAt()
    {
        return createdAt;
    }

    public void setCreatedAt(Date createdAt)
    {
        this.createdAt = createdAt;
    }

    public Date getUpdatedAt()
    {
        return updatedAt;
    }

    public void setUpdatedAt(Date updatedAt)
    {
        this.updatedAt = updatedAt;
    }

    public Long getPeerId()
    {
        return peerId;
    }

    public void setPeerId(Long peerId)
    {
        this.peerId = peerId;
    }

    public String getPeerName()
    {
        return peerName;
    }

    public void setPeerName(String peerName)
    {
        this.peerName = peerName;
    }

    public String getPeerAvatar()
    {
        return peerAvatar;
    }

    public void setPeerAvatar(String peerAvatar)
    {
        this.peerAvatar = peerAvatar;
    }
}
