package com.ruoyi.system.service.impl;

import java.net.URI;
import java.util.List;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.system.domain.ImMessage;
import com.ruoyi.system.domain.ImSession;
import com.ruoyi.system.mapper.ImMessageMapper;
import com.ruoyi.system.mapper.ImSessionMapper;
import com.ruoyi.system.service.IImService;

/**
 * IM即时通讯 服务层实现
 *
 * @author ruoyi
 */
@Service
public class ImServiceImpl implements IImService
{
    @Autowired
    private ImSessionMapper sessionMapper;

    @Autowired
    private ImMessageMapper messageMapper;

    @Autowired private ImReadReceiptService receipts;
    @Autowired private com.ruoyi.enterprise.service.EnterpriseSystemNoticeService systemNotices;

    @Override
    public List<ImSession> selectSessionList(Long userId)
    {
        return sessionMapper.selectSessionListByUser(userId);
    }

    @Override
    public List<ImMessage> selectMessageList(Long sessionId, Long userId)
    {
        ImSession session = sessionMapper.selectSessionByIdAndUser(sessionId, userId);
        if (StringUtils.isNull(session))
        {
            throw new ServiceException("会话不存在或无权访问");
        }
        List<ImMessage> list = messageMapper.selectMessageListBySession(sessionId);
        for (ImMessage msg : list)
        {
            msg.setIsMine(userId.equals(msg.getSenderId()));
        }
        if (receipts != null) receipts.decorate(userId, session, list);
        return list;
    }

    @Override
    public List<ImMessage> selectMessageSnapshot(Long sessionId, Long userId, List<Long> messageIds)
    {
        if (sessionId == null || sessionId <= 0 || messageIds == null || messageIds.isEmpty()
                || messageIds.size() > 100 || messageIds.stream().anyMatch(id -> id == null || id <= 0))
            throw new ServiceException("消息快照参数无效");
        ImSession session = sessionMapper.selectSessionByIdAndUser(sessionId, userId);
        if (session == null) throw new ServiceException("会话不存在或无权访问");
        List<ImMessage> rows = messageMapper.selectMessageSnapshot(sessionId, messageIds.stream().distinct().toList());
        for (ImMessage row : rows) row.setIsMine(userId.equals(row.getSenderId()));
        if (receipts != null) receipts.decorate(userId, session, rows);
        return rows;
    }

    @Override
    public Map<String, Object> selectMessagePage(Long sessionId, Long userId, Long beforeId, Long afterId, int size)
    {
        if (size < 1 || size > 100 || beforeId != null && beforeId <= 0 || afterId != null && afterId <= 0
                || beforeId != null && afterId != null)
            throw new ServiceException("消息分页参数无效");
        ImSession session = sessionMapper.selectSessionByIdAndUser(sessionId, userId);
        if (session == null) throw new ServiceException("会话不存在或无权访问");
        List<ImMessage> rows = new ArrayList<>(messageMapper.selectMessagePage(sessionId, beforeId, afterId, size + 1));
        boolean hasMore = rows.size() > size;
        if (hasMore) rows.remove(rows.size() - 1);
        if (afterId == null) Collections.reverse(rows);
        for (ImMessage row : rows) row.setIsMine(userId.equals(row.getSenderId()));
        if (receipts != null) receipts.decorate(userId, session, rows);
        return Map.of("items", rows, "hasMore", hasMore);
    }

    @Override
    @Transactional
    public Long sendMessage(ImMessage message, Long senderId, Long peerId)
    {
        if (message == null) throw new ServiceException("消息不能为空");
        int type = message.getType() == null ? 1 : message.getType();
        if (type < 1 || type > 4) throw new ServiceException("不支持的消息类型");
        String content = StringUtils.nvl(message.getContent(), "").trim();
        if ((type == 1 || type == 4) && content.isEmpty()) throw new ServiceException("消息内容不能为空");
        if ((type == 1 || type == 4) && content.length() > 1000) throw new ServiceException("消息内容不能超过1000个字符");
        if (type == 2 || type == 3)
        {
            String attachmentUrl = StringUtils.nvl(message.getAttachmentUrl(), "").trim();
            if (attachmentUrl.isEmpty()) throw new ServiceException("附件地址不能为空");
            if (attachmentUrl.length() > 2048 || attachmentUrl.matches(".*[\\u0000-\\u0020\\u007f].*")
                    || !isSafeAttachmentUrl(attachmentUrl))
                throw new ServiceException("附件地址无效");
            if (content.isEmpty()) content = type == 2 ? "图片" : "文件";
            if (content.length() > 180) throw new ServiceException("附件名称不能超过180个字符");
            message.setAttachmentUrl(attachmentUrl);
        }
        message.setContent(content);
        Long sessionId = message.getSessionId();
        ImSession session = null;
        if (StringUtils.isNull(sessionId))
        {
            if (StringUtils.isNull(peerId) || peerId.equals(senderId))
            {
                throw new ServiceException("缺少会话或聊天对象");
            }
            session = sessionMapper.selectSessionByUsers(senderId, peerId);
            if (StringUtils.isNull(session))
            {
                session = new ImSession();
                session.setUserAId(senderId);
                session.setUserBId(peerId);
                sessionMapper.insertSession(session);
            }
            sessionId = session.getSessionId();
            message.setSessionId(sessionId);
        }
        else
        {
            session = sessionMapper.selectSessionByIdAndUser(sessionId, senderId);
            if (StringUtils.isNull(session))
            {
                throw new ServiceException("会话不存在或无权访问");
            }
        }

        if (StringUtils.isNull(message.getType()))
        {
            message.setType(1);
        }
        message.setSenderId(senderId);
        messageMapper.insertMessage(message);

        // 更新会话摘要与接收方未读数
        String summary = buildSummary(message);
        Long receiverId = session.getUserAId().equals(senderId) ? session.getUserBId() : session.getUserAId();
        sessionMapper.updateSessionOnSend(sessionId, summary, receiverId);
        return sessionId;
    }

    private boolean isSafeAttachmentUrl(String attachmentUrl)
    {
        try
        {
            URI uri = URI.create(attachmentUrl);
            if (uri.getScheme() != null && !"http".equalsIgnoreCase(uri.getScheme())
                    && !"https".equalsIgnoreCase(uri.getScheme()))
            {
                return false;
            }
            String path = uri.getPath();
            return path != null && path.startsWith("/profile/") && uri.getFragment() == null;
        }
        catch (IllegalArgumentException ex)
        {
            return false;
        }
    }

    private String buildSummary(ImMessage message)
    {
        String content = StringUtils.nvl(message.getContent(), "");
        String summary;
        switch (message.getType())
        {
            case 2:
                summary = "[图片]";
                break;
            case 3:
                summary = "[文件]";
                break;
            case 5:
                summary = "[系统]";
                break;
            case 6:
                summary = content.contains("\"mediaType\":2") ? "[视频通话]" : "[语音通话]";
                break;
            default:
                summary = content;
                break;
        }
        return summary.length() > 200 ? summary.substring(0, 200) : summary;
    }

    @Override
    public int clearUnread(Long sessionId, Long userId)
    {
        return sessionMapper.clearUnread(sessionId, userId);
    }

    @Override
    public int clearAllUnread(Long userId)
    {
        return sessionMapper.clearAllUnread(userId);
    }

    @Override
    public int sumUnread(Long userId)
    {
        return sessionMapper.sumUnreadByUser(userId);
    }

    @Override
    public List<Map<String, Object>> selectNotifications(Long userId, Long beforeId, Integer limit)
    {
        if (beforeId == null && systemNotices != null) systemNotices.refresh(userId);
        return messageMapper.selectNotifications(userId, beforeId, limit == null ? 50 : Math.max(1, Math.min(limit, 100)));
    }

    @Override
    public int countUnreadNotifications(Long userId)
    {
        return messageMapper.countUnreadNotifications(userId);
    }

    @Override
    @Transactional
    public void readNotification(Long userId, Long messageId)
    {
        if (messageId == null || messageMapper.selectNotification(userId, messageId) == null)
            throw new ServiceException("通知不存在或无权访问");
        messageMapper.readNotification(userId, messageId);
    }

    @Override
    public int readAllNotifications(Long userId)
    {
        return messageMapper.readAllNotifications(userId);
    }

    @Override
    public List<Map<String, Object>> selectQuickReplies()
    {
        return messageMapper.selectQuickReplies();
    }

    @Override
    public int saveQuickReply(Long id, String category, String content)
    {
        if (StringUtils.isEmpty(category) || StringUtils.isEmpty(content))
        {
            throw new ServiceException("分类与内容不能为空");
        }
        if (StringUtils.isNull(id))
        {
            return messageMapper.insertQuickReply(category, content);
        }
        return messageMapper.updateQuickReply(id, category, content);
    }

    @Override
    public int deleteQuickReply(Long id)
    {
        return messageMapper.deleteQuickReply(id);
    }
}
