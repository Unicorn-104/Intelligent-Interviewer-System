package com.ruoyi.system.service;

import java.util.List;
import java.util.Map;
import com.ruoyi.system.service.storage.RecordingSource;

/**
 * 视频会议（面试链路）服务层
 *
 * @author ruoyi
 */
public interface IConferenceService
{
    /** 实时字幕一次性票据缓存前缀 */
    public static final String ASR_TICKET_CACHE_PREFIX = "conference:asr:ticket:";

    /**
     * 当前用户进行中 / 待开始的面试场次上下文（无场次时返回空 Map）
     */
    public Map<String, Object> getCurrentSession(Long userId);

    /**
     * 查询候选人在指定日期范围内的面试日程
     */
    public List<Map<String, Object>> listCandidateSchedule(Long userId, String from, String to);

    /**
     * 指定场次的会议上下文（含角色：HR / CANDIDATE）
     */
    public Map<String, Object> getSessionContext(Long userId, Long sessionId);

    /**
     * 匿名校验会议链接令牌（仅返回脱敏的邀请信息，不含场次ID）
     */
    public Map<String, Object> verifyRoomToken(String token);

    /**
     * 登录后按会议链接令牌进入场次（返回场次上下文，含角色）
     */
    public Map<String, Object> joinByRoomToken(Long userId, String token);

    /**
     * HR 生成 / 复用会议链接（内部按需创建预约与场次）
     *
     * @param interviewerIds 被指派的面试官用户ID（按面试模式校验人数，纯AI 可为空）
     * @param startTime      计划面试开始时间（yyyy-MM-dd HH:mm[:ss]），为空时按当前时间
     */
    public Map<String, Object> createRoomLink(Long userId, Long peerUserId, Long positionId, Long stageId,
            Integer durationMinutes, Integer mode, List<Long> interviewerIds, String startTime);

    /**
     * HR 从既有面试预约进入会议时，按预约ID复用该预约创建（或复用）会议场次。
     *
     * @param appointmentId 已有面试预约ID
     */
    public Map<String, Object> createRoomLink(Long userId, Long peerUserId, Long positionId, Long stageId,
            Integer durationMinutes, Integer mode, List<Long> interviewerIds, String startTime, Long appointmentId);

    /**
     * 本企业全体在职用户（HR 发起面试时选择面试官）
     */
    public List<Map<String, Object>> listInterviewers(Long userId);

    /**
     * 面试官加入会议（后到面试官点击「加入本次面试」，记录已加入状态）
     */
    public Map<String, Object> joinInterviewer(Long userId, Long sessionId);

    /**
     * 移交主面试官（仅现任主面试官可操作，接收人须为本场次面试官）
     */
    public Map<String, Object> transferPrimary(Long userId, Long sessionId, Long targetUserId);

    /**
     * 当前用户收到的面试邀约通知（消息中心「面试预约通知」系统会话）
     */
    public List<Map<String, Object>> listInterviewerNotices(Long userId);

    /**
     * 面试官回应邀约：接受或拒绝被指派（仅本人可操作，须为本场次面试官）
     */
    public Map<String, Object> respondInterviewNotice(Long userId, Long sessionId, boolean accept);

    /**
     * 面试官把时间冲突反馈给主面试官
     */
    public Map<String, Object> notifyPrimaryConflict(Long userId, Long sessionId, String remark);

    /**
     * 主面试官更换本场面试官（新加入的面试官重新收到确认邀约）
     */
    public Map<String, Object> replaceSessionInterviewers(Long userId, Long sessionId, List<Long> interviewerIds);

    /**
     * 主面试官改期后重新通知面试官确认新时间
     */
    public Map<String, Object> remindSessionInterviewers(Long userId, Long sessionId);

    /**
     * 候选人在本企业投递过的岗位（HR 发起面试时选择岗位）
     */
    public List<Map<String, Object>> listCandidatePositions(Long userId, Long peerUserId);

    /**
     * 等候室状态（双方各自的会前检测与就绪情况）
     */
    public Map<String, Object> getWaitingRoom(Long userId, Long sessionId);

    /**
     * 上报本人会前检测与就绪状态
     */
    public Map<String, Object> reportParticipantState(Long userId, Long sessionId, Map<String, Object> body);

    /**
     * 上报会前环境检测结果
     */
    public Map<String, Object> reportEnvironmentCheck(Long userId, Long sessionId, Map<String, Object> body);

    /**
     * 提交录制知情同意
     *
     * @param consent 1-同意，2-拒绝
     */
    public Map<String, Object> submitConsent(Long userId, Long sessionId, Integer consent);

    /**
     * 开始面试（HR 触发，需候选人已同意录制告知）
     */
    public Map<String, Object> startSession(Long userId, Long sessionId);

    /**
     * 面试进度与当前题目
     */
    public Map<String, Object> getProgress(Long userId, Long sessionId);

    /**
     * 提交作答
     */
    public Map<String, Object> submitAnswer(Long userId, Long sessionId, Map<String, Object> body);

    /**
     * 更新音视频设备状态
     */
    public Map<String, Object> updateMedia(Long userId, Long sessionId, Map<String, Object> body);

    /**
     * 心跳（用于弱网 / 断网判定）
     */
    public Map<String, Object> heartbeat(Long userId, Long sessionId);

    /**
     * 增量拉取字幕
     */
    public List<Map<String, Object>> getCaptions(Long userId, Long sessionId, Long afterSequence, Integer limit);

    /**
     * 实时字幕可用状态（仅 AI 面试且服务已配置时启用）
     */
    public Map<String, Object> getAsrStatus(Long userId, Long sessionId);

    /**
     * 签发实时字幕一次性 WebSocket 票据
     */
    public Map<String, Object> issueAsrTicket(Long userId, Long sessionId);

    /**
     * 写入一条实时字幕稳定句（由 WebSocket 代理调用）
     */
    public int appendAsrCaption(Long sessionId, String role, String content);

    /**
     * 增量拉取提词器建议
     */
    public List<Map<String, Object>> getCopilot(Long userId, Long sessionId, Integer afterSequence, Integer limit);

    /**
     * 面试问题参考提示：优先返回本场次面试提纲，无提纲时按岗位技能生成提示
     */
    public List<Map<String, Object>> getQuestionHints(Long userId, Long sessionId);

    /**
     * 面试问题参考提示偏好反馈：记录面试官对某条提示的采纳 / 忽略
     */
    public Map<String, Object> handleHintFeedback(Long userId, Long sessionId, Map<String, Object> body);

    /**
     * 处理提词器建议
     *
     * @param action adopt-采纳，edit-编辑后采纳，ignore-忽略
     */
    public Map<String, Object> handleCopilot(Long userId, Long sessionId, Long id, String action, String content);

    /**
     * HR 接管 / 交还
     *
     * @param action start-接管，end-交还
     */
    public Map<String, Object> takeover(Long userId, Long sessionId, String action, String reason);

    /**
     * 正常结束面试
     */
    public Map<String, Object> finishSession(Long userId, Long sessionId, String endReason);

    /**
     * 异常终止面试
     *
     * @param reason silence-长时间无有效语音，offline-断网超时
     */
    public Map<String, Object> abortSession(Long userId, Long sessionId, String reason);

    /**
     * 系统结束场次（无用户上下文）：预约结束后自动收口纯AI面试，复用正常结束与报告事件
     */
    public Map<String, Object> finishBySystem(Long sessionId, String endReason);

    /**
     * 按预约终止未结束场次（预约取消或失效时调用，避免旧链接继续可用）
     */
    public void abortByAppointment(Long appointmentId, String reason);

    /**
     * 面试结果（时长、完成题目数、报告状态）
     */
    public Map<String, Object> getSessionResult(Long userId, Long sessionId);

    /**
     * 候选人本人可见的 AI 评估摘要：仅总分、五维分数、总体评述与建议，不含风险/差距/逐字稿
     */
    public Map<String, Object> getSessionReport(Long userId, Long sessionId);

    /**
     * 同一候选人同一岗位的历史轮次评估摘要（会议中查看往轮面试总结）
     */
    public List<Map<String, Object>> getPreviousSessionReviews(Long userId, Long sessionId);

    /**
     * 录制文件列表（企业范围内）
     */
    public List<Map<String, Object>> listRecordings(Long userId, Map<String, Object> query);

    /**
     * 存储空间占用
     */
    public Map<String, Object> getStorageUsage(Long userId);

    /**
     * 回放详情（含时间轴）
     *
     * @param recordingId 录制记录ID（t_int_recording.rcd_id）
     */
    public Map<String, Object> getRecordingDetail(Long userId, Long recordingId);

    /**
     * 更新录制访问授权
     */
    public Map<String, Object> updateRecordingAccess(Long userId, Long recordingId, Integer validDays, Integer level);

    /**
     * 生成录制下载地址（登录 + 录制权限校验后返回短时签名地址）
     */
    public Map<String, Object> prepareRecordingDownload(Long userId, Long recordingId);

    /**
     * 生成录制回放/下载的短时签名地址，无文件返回 null
     */
    public String buildRecordingPlaybackUrl(Long recordingId, Long userId);

    /**
     * 校验签名与权限上下文后定位录制文件，供流式（支持 Range）接口使用
     */
    public RecordingSource resolveRecordingSource(Long recordingId, long exp, Long uid, String sig);

    /**
     * 查询录制存储策略
     */
    public Map<String, Object> getStoragePolicy(Long userId);

    /**
     * 保存录制存储策略
     */
    public Map<String, Object> saveStoragePolicy(Long userId, Integer keepDays, Integer maxStorageGb);
    /**
     * 开始录制（LiveKit Egress 服务端合成录制，主面试官独占；同一场次同时只允许一个录制任务）
     */
    public Map<String, Object> startRecording(Long userId, Long sessionId);

    /**
     * 停止录制（停止 Egress 任务，文件落盘后由 Webhook 回填真实时长与字节数）
     */
    public Map<String, Object> stopRecording(Long userId, Long sessionId);

    /**
     * 处理 LiveKit Webhook 事件（当前仅处理 egress_ended，回填录制状态 / 时长 / 字节数 / 文件地址）
     */
    public void handleLiveKitWebhook(Map<String, Object> payload);
}
