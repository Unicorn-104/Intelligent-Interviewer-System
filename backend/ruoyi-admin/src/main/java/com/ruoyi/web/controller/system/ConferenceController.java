package com.ruoyi.web.controller.system;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpRange;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.annotation.Anonymous;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.enterprise.service.IExamMonitorService;
import com.ruoyi.system.service.IConferenceService;
import com.ruoyi.system.service.IInterviewEntryService;
import com.ruoyi.system.service.storage.RecordingSource;

/**
 * 视频会议（面试链路：会议准备 / 进行中 / 结束 / 录制回放）
 *
 * @author ruoyi
 */
@RestController
@RequestMapping("/system/conference")
public class ConferenceController extends BaseController
{
    @Autowired
    private IConferenceService conferenceService;

    @Autowired
    private IInterviewEntryService interviewEntryService;

    @Autowired
    private IExamMonitorService examMonitorService;

    /** LiveKit 事件回调共享密钥；未配置时拒绝匿名回调，防止伪造录制元数据 */
    @Value("${livekit.webhook-token:}")
    private String livekitWebhookToken;

    /**
     * 当前求职者在指定日期范围内的面试日程
     */
    @GetMapping("/schedule")
    public AjaxResult schedule(@RequestParam(value = "from", required = false) String from,
            @RequestParam(value = "to", required = false) String to)
    {
        return success(conferenceService.listCandidateSchedule(getUserId(), from, to));
    }

    /**
     * 当前用户进行中 / 待开始的面试场次上下文（无场次返回空对象）
     */
    @GetMapping("/session/current")
    public AjaxResult currentSession()
    {
        return success(conferenceService.getCurrentSession(getUserId()));
    }

    /**
     * 指定场次的会议上下文
     */
    @GetMapping("/session/{sessionId}")
    public AjaxResult sessionContext(@PathVariable Long sessionId)
    {
        return success(conferenceService.getSessionContext(getUserId(), sessionId));
    }

    /**
     * 会议链接匿名校验（仅返回脱敏的邀请信息，用于统一入口页）
     */
    @Anonymous
    @GetMapping("/link/verify")
    public AjaxResult verifyLink(@RequestParam(required = false) String token)
    {
        return success(conferenceService.verifyRoomToken(token));
    }

    /**
     * 登录后按会议链接令牌进入场次
     */
    @PostMapping("/link/join")
    public AjaxResult joinLink(@RequestBody Map<String, Object> body)
    {
        return success(conferenceService.joinByRoomToken(getUserId(), str(body, "token")));
    }

    /**
     * HR 生成 / 复用会议链接
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/link")
    public AjaxResult createLink(@RequestBody Map<String, Object> body)
    {
        return success(conferenceService.createRoomLink(getUserId(), longOf(body, "peerUserId"),
                longOf(body, "positionId"), longOf(body, "stageId"), intOf(body, "durationMinutes"),
                intOf(body, "mode"), longListOf(body, "interviewerIds"), str(body, "startTime"),
                longOf(body, "appointmentId")));
    }

    /**
     * 招聘者从预约卡片直接进入会议：后端保证场次、5 分钟提醒和面试卡片已就绪。
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/appointment/{appointmentId}/enter")
    public AjaxResult enterAppointment(@PathVariable Long appointmentId)
    {
        return success(interviewEntryService.enterAppointment(getUserId(), appointmentId));
    }

    /**
     * 当前用户收到的面试邀约通知（消息中心「面试预约通知」系统会话）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/interviewer/notices")
    public AjaxResult interviewerNotices()
    {
        return success(conferenceService.listInterviewerNotices(getUserId()));
    }

    /**
     * 面试官回应邀约：接受或拒绝被指派
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/interviewer/notices/{sessionId}/respond")
    public AjaxResult respondInterviewNotice(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.respondInterviewNotice(getUserId(), sessionId,
                Boolean.TRUE.equals(body.get("accept"))));
    }

    /**
     * 面试官把时间冲突反馈给主面试官
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/interviewer/notices/{sessionId}/conflict")
    public AjaxResult notifyPrimaryConflict(@PathVariable Long sessionId, @RequestBody(required = false) Map<String, Object> body)
    {
        return success(conferenceService.notifyPrimaryConflict(getUserId(), sessionId,
                body == null ? null : str(body, "remark")));
    }

    /**
     * 主面试官更换本场面试官
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PutMapping("/session/{sessionId}/interviewers")
    public AjaxResult replaceInterviewers(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.replaceSessionInterviewers(getUserId(), sessionId,
                longListOf(body, "interviewerIds")));
    }

    /**
     * 主面试官改期后重新通知面试官确认时间
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/interviewers/notify")
    public AjaxResult notifyInterviewers(@PathVariable Long sessionId)
    {
        return success(conferenceService.remindSessionInterviewers(getUserId(), sessionId));
    }

    /**
     * 本企业全体在职用户（HR 发起面试时选择面试官）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/interviewers")
    public AjaxResult interviewers()
    {
        return success(conferenceService.listInterviewers(getUserId()));
    }

    /**
     * 面试官加入会议（后到面试官点击「加入本次面试」）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/interviewer/join")
    public AjaxResult interviewerJoin(@PathVariable Long sessionId)
    {
        return success(conferenceService.joinInterviewer(getUserId(), sessionId));
    }

    /**
     * 移交主面试官
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/interviewer/transfer")
    public AjaxResult interviewerTransfer(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.transferPrimary(getUserId(), sessionId, longOf(body, "targetUserId")));
    }

    /**
     * 候选人在本企业投递过的岗位（HR 发起面试时选择岗位）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/link/positions")
    public AjaxResult linkPositions(@RequestParam Long peerUserId)
    {
        return success(conferenceService.listCandidatePositions(getUserId(), peerUserId));
    }

    /**
     * 等候室状态（双方各自的会前检测与就绪情况）
     */
    @GetMapping("/session/{sessionId}/waiting-room")
    public AjaxResult waitingRoom(@PathVariable Long sessionId)
    {
        return success(conferenceService.getWaitingRoom(getUserId(), sessionId));
    }

    /**
     * 上报本人会前检测与就绪状态
     */
    @PutMapping("/session/{sessionId}/participant-state")
    public AjaxResult participantState(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.reportParticipantState(getUserId(), sessionId, body));
    }

    /**
     * 会前环境检测结果上报（摄像头/麦克风/网络/扬声器 + 弱网风险标记）
     */
    @PostMapping("/session/{sessionId}/environment-check")
    public AjaxResult environmentCheck(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.reportEnvironmentCheck(getUserId(), sessionId, body));
    }

    /**
     * 提交录制知情同意（1-同意，2-拒绝）
     */
    @PostMapping("/session/{sessionId}/consent")
    public AjaxResult consent(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.submitConsent(getUserId(), sessionId, intOf(body, "consent")));
    }

    /**
     * 开始面试（候选人完成预检并同意录制后，由 HR 触发）
     */
    @PostMapping("/session/{sessionId}/start")
    public AjaxResult start(@PathVariable Long sessionId)
    {
        return success(conferenceService.startSession(getUserId(), sessionId));
    }

    /**
     * 面试进度与当前题目
     */
    @GetMapping("/session/{sessionId}/progress")
    public AjaxResult progress(@PathVariable Long sessionId)
    {
        return success(conferenceService.getProgress(getUserId(), sessionId));
    }

    /**
     * 提交作答
     */
    @PostMapping("/session/{sessionId}/answers")
    public AjaxResult answer(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.submitAnswer(getUserId(), sessionId, body));
    }

    /**
     * 更新音视频设备状态
     */
    @PutMapping("/session/{sessionId}/media")
    public AjaxResult media(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.updateMedia(getUserId(), sessionId, body));
    }

    /**
     * 心跳（弱网 / 断网判定）
     */
    @PostMapping("/session/{sessionId}/heartbeat")
    public AjaxResult heartbeat(@PathVariable Long sessionId)
    {
        return success(conferenceService.heartbeat(getUserId(), sessionId));
    }

    /**
     * 增量拉取实时字幕
     */
    @GetMapping("/session/{sessionId}/captions")
    public AjaxResult captions(@PathVariable Long sessionId,
            @RequestParam(required = false) Long afterSequence,
            @RequestParam(required = false) Integer limit)
    {
        return success(conferenceService.getCaptions(getUserId(), sessionId, afterSequence, limit));
    }

    /**
     * 实时字幕可用状态（仅 AI 面试且识别服务已配置时启用）
     */
    @GetMapping("/session/{sessionId}/asr/status")
    public AjaxResult asrStatus(@PathVariable Long sessionId)
    {
        return success(conferenceService.getAsrStatus(getUserId(), sessionId));
    }

    /**
     * 签发实时字幕一次性 WebSocket 票据
     */
    @PostMapping("/session/{sessionId}/asr/ticket")
    public AjaxResult asrTicket(@PathVariable Long sessionId)
    {
        return success(conferenceService.issueAsrTicket(getUserId(), sessionId));
    }

    /**
     * 增量拉取提词器建议
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/session/{sessionId}/copilot")
    public AjaxResult copilot(@PathVariable Long sessionId,
            @RequestParam(required = false) Integer afterSequence,
            @RequestParam(required = false) Integer limit)
    {
        return success(conferenceService.getCopilot(getUserId(), sessionId, afterSequence, limit));
    }

    /**
     * 面试问题参考提示：优先返回本场次面试提纲，无提纲时按岗位技能生成
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/session/{sessionId}/question-hints")
    public AjaxResult questionHints(@PathVariable Long sessionId)
    {
        return success(conferenceService.getQuestionHints(getUserId(), sessionId));
    }

    /**
     * 面试问题参考提示偏好反馈（adopt-采纳，ignore-忽略）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/question-hints/feedback")
    public AjaxResult hintFeedback(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.handleHintFeedback(getUserId(), sessionId, body));
    }

    /**
     * 处理提词器建议（adopt-采纳，edit-编辑后采纳，ignore-忽略）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/copilot/{id}/handle")
    public AjaxResult handleCopilot(@PathVariable Long sessionId, @PathVariable Long id,
            @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.handleCopilot(getUserId(), sessionId, id, str(body, "action"), str(body, "content")));
    }

    /**
     * HR 接管 / 交还（start-接管，end-交还）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/takeover")
    public AjaxResult takeover(@PathVariable Long sessionId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.takeover(getUserId(), sessionId, str(body, "action"), str(body, "reason")));
    }

    /**
     * 正常结束面试
     */
    @PostMapping("/session/{sessionId}/finish")
    public AjaxResult finish(@PathVariable Long sessionId, @RequestBody(required = false) Map<String, Object> body)
    {
        String endReason = body == null ? null : str(body, "endReason");
        return success(conferenceService.finishSession(getUserId(), sessionId, endReason));
    }

    /**
     * 异常终止面试（silence-长时间无有效语音，offline-断网超时）
     */
    @PostMapping("/session/{sessionId}/abort")
    public AjaxResult abort(@PathVariable Long sessionId, @RequestBody(required = false) Map<String, Object> body)
    {
        String reason = body == null ? null : str(body, "reason");
        return success(conferenceService.abortSession(getUserId(), sessionId, reason));
    }

    /**
     * 面试结果（时长、完成题目数、报告状态）
     */
    @GetMapping("/session/{sessionId}/result")
    public AjaxResult result(@PathVariable Long sessionId)
    {
        return success(conferenceService.getSessionResult(getUserId(), sessionId));
    }

    /**
     * 候选人本人可见的 AI 评估摘要（不含风险/差距/逐字稿）
     */
    @GetMapping("/session/{sessionId}/report")
    public AjaxResult report(@PathVariable Long sessionId)
    {
        return success(conferenceService.getSessionReport(getUserId(), sessionId));
    }

    /**
     * 往轮面试总结：同候选人同岗位、早于当前场次的已结束场次评估摘要（会议中面试官查看）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/session/{sessionId}/previous-reviews")
    public AjaxResult previousReviews(@PathVariable Long sessionId)
    {
        return success(conferenceService.getPreviousSessionReviews(getUserId(), sessionId));
    }

    /**
     * 录制文件列表（企业范围内，一场面试多次录制各为一条）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/recordings")
    public AjaxResult recordings(@RequestParam(required = false) Long recordingId,
            @RequestParam(required = false) Long sessionId,
            @RequestParam(required = false) Long candidateId,
            @RequestParam(required = false) Long candidateUserId,
            @RequestParam(required = false) String candidate,
            @RequestParam(required = false) String from,
            @RequestParam(required = false) String to)
    {
        Map<String, Object> query = new HashMap<>();
        query.put("recordingId", recordingId);
        query.put("sessionId", sessionId);
        query.put("candidateId", candidateId);
        query.put("candidateUserId", candidateUserId);
        query.put("candidate", candidate);
        query.put("from", from);
        query.put("to", to);
        return success(conferenceService.listRecordings(getUserId(), query));
    }

    /**
     * 存储空间占用
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/recordings/storage")
    public AjaxResult storage()
    {
        return success(conferenceService.getStorageUsage(getUserId()));
    }

    /**
     * 回放详情（含时间轴 / 章节打点）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/recordings/{recordingId}")
    public AjaxResult playback(@PathVariable Long recordingId)
    {
        return success(conferenceService.getRecordingDetail(getUserId(), recordingId));
    }

    /**
     * 更新录制访问授权
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/recordings/{recordingId}/access")
    public AjaxResult access(@PathVariable Long recordingId, @RequestBody Map<String, Object> body)
    {
        return success(conferenceService.updateRecordingAccess(getUserId(), recordingId,
                intOf(body, "validDays"), intOf(body, "level")));
    }

    /**
     * 生成录制下载地址（登录 + 录制权限校验后返回短时签名地址）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/recordings/{recordingId}/download")
    public AjaxResult download(@PathVariable Long recordingId)
    {
        return success(conferenceService.prepareRecordingDownload(getUserId(), recordingId));
    }

    /**
     * 录制文件流式播放（短时签名即凭证，支持 Range 拖动）
     *
     * <p>直接写响应流而非返回 ResourceRegion：本项目 MVC 未注册支持 video/mp4 的
     * ResourceRegion 转换器，返回 ResourceRegion 会抛 HttpMessageNotWritableException。</p>
     */
    @Anonymous
    @GetMapping("/recordings/{recordingId}/stream")
    public void stream(@PathVariable Long recordingId, @RequestParam long exp,
            @RequestParam Long uid, @RequestParam String sig,
            @RequestHeader(value = "Range", required = false) String rangeHeader,
            HttpServletResponse response) throws IOException
    {
        RecordingSource source = conferenceService.resolveRecordingSource(recordingId, exp, uid, sig);
        long length = source.length();
        long start = 0L;
        long end = length - 1;
        boolean partial = false;
        if (rangeHeader != null && rangeHeader.startsWith("bytes="))
        {
            try
            {
                List<HttpRange> ranges = HttpRange.parseRanges(rangeHeader);
                if (!ranges.isEmpty())
                {
                    HttpRange range = ranges.get(0);
                    start = range.getRangeStart(length);
                    end = range.getRangeEnd(length);
                    partial = true;
                }
            }
            catch (IllegalArgumentException ex)
            {
                response.sendError(HttpServletResponse.SC_REQUESTED_RANGE_NOT_SATISFIABLE);
                return;
            }
        }
        long contentLength = end - start + 1;
        response.setStatus(partial ? HttpServletResponse.SC_PARTIAL_CONTENT : HttpServletResponse.SC_OK);
        response.setContentType("video/mp4");
        response.setHeader(HttpHeaders.ACCEPT_RANGES, "bytes");
        response.setHeader(HttpHeaders.CACHE_CONTROL, "private, no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        if (partial)
        {
            response.setHeader(HttpHeaders.CONTENT_RANGE, "bytes " + start + "-" + end + "/" + length);
        }
        response.setContentLengthLong(contentLength);
        OutputStream out = response.getOutputStream();
        try (InputStream input = source.open(start, end))
        {
            byte[] buffer = new byte[8192];
            long remaining = contentLength;
            while (remaining > 0)
            {
                int read = input.read(buffer, 0, (int) Math.min(buffer.length, remaining));
                if (read == -1)
                {
                    break;
                }
                out.write(buffer, 0, read);
                remaining -= read;
            }
            out.flush();
        }
    }

    /**
     * 查询录制存储策略
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/storage-policy")
    public AjaxResult storagePolicy()
    {
        return success(conferenceService.getStoragePolicy(getUserId()));
    }

    /**
     * 保存录制存储策略
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PutMapping("/storage-policy")
    public AjaxResult saveStoragePolicy(@RequestBody Map<String, Object> body)
    {
        return success(conferenceService.saveStoragePolicy(getUserId(),
                intOf(body, "keepDays"), intOf(body, "maxStorageGb")));
    }

    /**
     * 开始录制（LiveKit Egress 服务端房间合成录制，仅主面试官可操作）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/recording/start")
    public AjaxResult startRecording(@PathVariable Long sessionId)
    {
        return success(conferenceService.startRecording(getUserId(), sessionId));
    }

    /**
     * 停止录制（停止 Egress 任务，文件落盘结果由 Webhook 回填）
     */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @PostMapping("/session/{sessionId}/recording/stop")
    public AjaxResult stopRecording(@PathVariable Long sessionId)
    {
        return success(conferenceService.stopRecording(getUserId(), sessionId));
    }

    /**
     * LiveKit 事件回调（egress_ended 回填录制状态 / 时长 / 字节数 / 文件地址）
     * <p>由 LiveKit 服务端直接调用，无法携带用户令牌，故匿名放行
     */
    @Anonymous
    @PostMapping("/webhook/livekit")
    public AjaxResult livekitWebhook(@RequestBody Map<String, Object> payload, HttpServletRequest request)
    {
        String provided = request.getHeader("X-Webhook-Token");
        // LiveKit 自身不支持自定义请求头，未经过反向代理时可从 URL 查询参数携带同一令牌
        if (provided == null || provided.isBlank())
        {
            provided = request.getParameter("token");
        }
        // 常量时间比较，避免通过响应耗时逐字节猜测令牌
        if (livekitWebhookToken == null || livekitWebhookToken.isBlank() || provided == null
                || !MessageDigest.isEqual(livekitWebhookToken.getBytes(StandardCharsets.UTF_8),
                        provided.getBytes(StandardCharsets.UTF_8)))
        {
            return AjaxResult.error(401, "webhook 校验失败");
        }
        // 笔试房间（EXAM-*）仅同步屏幕共享监考状态，其余走面试录制回填
        if (examMonitorService.handleScreenShareWebhook(payload))
        {
            return success();
        }
        conferenceService.handleLiveKitWebhook(payload);
        return success();
    }

    private static Integer intOf(Map<String, Object> body, String key)
    {
        Object value = body.get(key);
        if (value == null)
        {
            return null;
        }
        return value instanceof Number ? ((Number) value).intValue() : Integer.valueOf(value.toString());
    }

    private static String str(Map<String, Object> body, String key)
    {
        Object value = body.get(key);
        return value == null ? null : value.toString();
    }

    private static Long longOf(Map<String, Object> body, String key)
    {
        Object value = body.get(key);
        if (value == null)
        {
            return null;
        }
        return value instanceof Number ? ((Number) value).longValue() : Long.valueOf(value.toString());
    }
    private static java.util.List<Long> longListOf(Map<String, Object> body, String key)
    {
        Object value = body.get(key);
        if (!(value instanceof java.util.Collection))
        {
            return null;
        }
        java.util.List<Long> result = new java.util.ArrayList<>();
        for (Object item : (java.util.Collection<?>) value)
        {
            if (item == null)
            {
                continue;
            }
            result.add(item instanceof Number ? ((Number) item).longValue() : Long.valueOf(item.toString()));
        }
        return result;
    }
}
