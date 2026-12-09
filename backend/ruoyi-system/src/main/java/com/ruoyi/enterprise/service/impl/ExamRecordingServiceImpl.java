package com.ruoyi.enterprise.service.impl;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import com.ruoyi.common.config.RuoYiConfig;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.mapper.ExamMonitorMapper;
import com.ruoyi.enterprise.service.IExamRecordingService;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.service.ILiveKitEgressService;

/**
 * 在线笔试录制与屏幕共享状态实现。
 *
 * <p>起录/停录均异步执行且幂等；开考事务提交后触发起录，不影响考试响应。
 * Egress 结束、屏幕共享开始/中断由 LiveKit Webhook 收敛到 t_exam_record。
 * 回放使用短时签名 URL，签名绑定 recordId/uid/exp，播放时校验归属企业。</p>
 *
 * @author enterprise
 */
@Service
public class ExamRecordingServiceImpl implements IExamRecordingService
{
    private static final Logger LOG = LoggerFactory.getLogger(ExamRecordingServiceImpl.class);

    /** Egress 容器内输出根目录 */
    private static final String EGRESS_OUTPUT_ROOT = "/out";
    /** 与面试录制共享的静态资源目录（/profile/upload/recording/...） */
    private static final String RECORDING_RELATIVE_ROOT = "upload/recording";
    /** 笔试回放签名域，与面试区分 */
    private static final String EXAM_SIGN_DOMAIN = "exam-recording-playback";
    /** 回放签名有效期（秒） */
    private static final long PLAYBACK_TTL_SECONDS = 1800L;
    /** 笔试房间名前缀 */
    private static final String ROOM_PREFIX = "EXAM-";

    @Value("${exam.recording.enabled:true}")
    private boolean recordingEnabled;

    @Value("${token.secret}")
    private String tokenSecret;

    @Autowired
    private ExamMonitorMapper examMonitorMapper;

    @Autowired
    private ILiveKitEgressService liveKitEgressService;

    @Autowired
    private DashboardMapper dashboardMapper;

    private final ExecutorService executor = Executors.newFixedThreadPool(4, runnable -> {
        Thread thread = new Thread(runnable, "exam-recording");
        thread.setDaemon(true);
        return thread;
    });

    @Override
    public void startForRecordAsync(Long recordId)
    {
        if (!recordingEnabled || recordId == null)
        {
            return;
        }
        executor.submit(() -> startForRecord(recordId));
    }

    private void startForRecord(Long recordId)
    {
        try
        {
            // 条件认领：仅未录制或上次异常时可起录，保证同一记录同时只有一个录制任务
            if (examMonitorMapper.claimRecording(recordId) != 1)
            {
                return;
            }
            String datePath = DateUtils.datePath();
            String fileName = recordId + "-" + System.currentTimeMillis() + ".mp4";
            String relativeUrl = Constants.RESOURCE_PREFIX + "/upload/recording/exam/" + datePath + "/" + fileName;
            String egressId;
            try
            {
                egressId = liveKitEgressService.startRoomRecording(ROOM_PREFIX + recordId,
                        EGRESS_OUTPUT_ROOT + "/exam/" + datePath + "/" + fileName);
            }
            catch (RuntimeException ex)
            {
                examMonitorMapper.failRecording(recordId, truncate("起录失败：" + ex.getMessage()));
                return;
            }
            if (StringUtils.isEmpty(egressId))
            {
                examMonitorMapper.failRecording(recordId, "起录失败：未返回录制任务ID");
                return;
            }
            examMonitorMapper.attachRecordingEgress(recordId, egressId, relativeUrl);
        }
        catch (RuntimeException ex)
        {
            LOG.warn("笔试起录异常 recordId={} 异常={}", recordId, ex.getClass().getSimpleName());
        }
    }

    @Override
    public void stopForRecordAsync(Long recordId)
    {
        if (recordId == null)
        {
            return;
        }
        executor.submit(() -> stopForRecord(recordId));
    }

    private void stopForRecord(Long recordId)
    {
        try
        {
            Map<String, Object> rec = examMonitorMapper.selectRecording(recordId);
            if (rec == null || rec.isEmpty())
            {
                return;
            }
            Integer status = asInt(rec.get("recordingStatus"));
            if (status == null || status.intValue() != 0)
            {
                return;
            }
            // 先标记结束时间（幂等），最终状态与文件大小由 Webhook 收敛
            examMonitorMapper.markRecordingStopped(recordId);
            String egressId = str(rec.get("egressId"));
            if (StringUtils.isNotEmpty(egressId))
            {
                try
                {
                    liveKitEgressService.stopEgress(egressId);
                }
                catch (RuntimeException ex)
                {
                    LOG.warn("笔试停录调用失败 recordId={} 异常={}", recordId, ex.getClass().getSimpleName());
                }
            }
        }
        catch (RuntimeException ex)
        {
            LOG.warn("笔试停录异常 recordId={} 异常={}", recordId, ex.getClass().getSimpleName());
        }
    }

    @Override
    public Map<String, Object> recordingInfo(Long userId, Long recordId)
    {
        if (recordId == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        Map<String, Object> ctx = examMonitorMapper.selectRecordingAccess(recordId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null || !companyId.equals(asLong(ctx.get("companyId"))))
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        Integer status = asInt(ctx.get("recordingStatus"));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordId", recordId);
        result.put("recordingStatus", status);
        result.put("recordingError", ctx.get("recordingError"));
        Long size = asLong(ctx.get("recordingSize"));
        result.put("recordingSize", size);
        result.put("recordingSizeText", size == null ? null : formatSize(size));
        if (status != null && status.intValue() == 1 && StringUtils.isNotEmpty(str(ctx.get("recordingUrl"))))
        {
            result.put("playUrl", buildPlaybackUrl(recordId, userId));
        }
        return result;
    }

    @Override
    public boolean handleLiveKitWebhook(Map<String, Object> payload)
    {
        if (payload == null)
        {
            return false;
        }
        String event = str(payload.get("event"));
        if (StringUtils.isEmpty(event))
        {
            return false;
        }
        String roomName = resolveRoomName(payload);
        if (StringUtils.isEmpty(roomName) || !roomName.startsWith(ROOM_PREFIX))
        {
            return false;
        }
        if ("egress_ended".equals(event))
        {
            handleEgressEnded(payload);
            return true;
        }
        Long recordId = parseRecordId(roomName);
        if (recordId == null)
        {
            return true;
        }
        if ("track_published".equals(event))
        {
            if (isScreenShare(payload))
            {
                examMonitorMapper.updateScreenShareStatus(recordId, 1);
                // 兜底：共享开始但尚未成功起录时重试（幂等，已在录制中则跳过）
                startForRecordAsync(recordId);
            }
        }
        else if ("track_unpublished".equals(event))
        {
            if (isScreenShare(payload))
            {
                examMonitorMapper.updateScreenShareStatus(recordId, 2);
            }
        }
        return true;
    }

    private void handleEgressEnded(Map<String, Object> payload)
    {
        Object rawInfo = payload.get("egressInfo") != null ? payload.get("egressInfo") : payload.get("egress_info");
        Map<String, Object> info = valueAsMap(rawInfo);
        if (info == null)
        {
            return;
        }
        String egressId = str(info.get("egressId") != null ? info.get("egressId") : info.get("egress_id"));
        if (StringUtils.isEmpty(egressId))
        {
            return;
        }
        String status = str(info.get("status"));
        boolean failed = "EGRESS_FAILED".equals(status) || "EGRESS_ABORTED".equals(status);
        Integer resultStatus = failed ? 2 : 1;
        String url = null;
        Long size = null;
        Map<String, Object> file = resolveEgressFile(info);
        if (file != null)
        {
            Long sizeBytes = asLong(file.get("size"));
            if (sizeBytes != null && sizeBytes.longValue() > 0)
            {
                size = sizeBytes;
            }
            url = resolveEgressUrl(str(file.get("filename")));
        }
        String error = failed ? truncate("录制结束异常：" + status) : null;
        examMonitorMapper.finishRecordingByEgressId(egressId, resultStatus, url, size, error);
    }

    @Override
    public File resolveRecordingFile(Long recordId, long exp, Long uid, String sig)
    {
        if (recordId == null || uid == null || StringUtils.isEmpty(sig))
        {
            throw new ServiceException("回放地址无效");
        }
        if (exp < System.currentTimeMillis() / 1000)
        {
            throw new ServiceException("回放地址已过期，请重新获取");
        }
        byte[] expected = sign(recordId, uid, exp).getBytes(StandardCharsets.UTF_8);
        if (!MessageDigest.isEqual(expected, sig.getBytes(StandardCharsets.UTF_8)))
        {
            throw new ServiceException("回放地址无效");
        }
        Map<String, Object> ctx = examMonitorMapper.selectRecordingAccess(recordId);
        if (ctx == null || ctx.isEmpty())
        {
            throw new ServiceException("考试记录不存在");
        }
        // 签名中的 uid 必须真实拥有该考试记录（所属企业一致），避免跨企业越权播放
        Long userCompany = dashboardMapper.selectCompanyIdByUser(uid);
        if (userCompany == null || !userCompany.equals(asLong(ctx.get("companyId"))))
        {
            throw new ServiceException("回放地址无效");
        }
        Integer status = asInt(ctx.get("recordingStatus"));
        if (status == null || status.intValue() != 1)
        {
            throw new ServiceException("录制文件尚未就绪");
        }
        String url = str(ctx.get("recordingUrl"));
        String prefix = Constants.RESOURCE_PREFIX + "/" + RECORDING_RELATIVE_ROOT;
        if (StringUtils.isEmpty(url) || !url.startsWith(prefix))
        {
            throw new ServiceException("该录制暂无文件，无法播放");
        }
        File file = new File(RuoYiConfig.getProfile(), url.substring((Constants.RESOURCE_PREFIX + "/").length()));
        try
        {
            File root = new File(RuoYiConfig.getProfile(), RECORDING_RELATIVE_ROOT);
            // 规范化后必须仍位于录制根目录内，防止地址被篡改为目录穿越路径
            if (!file.getCanonicalPath().startsWith(root.getCanonicalPath() + File.separator) || !file.isFile())
            {
                throw new ServiceException("录制文件不存在或不可访问");
            }
            return file;
        }
        catch (IOException ex)
        {
            throw new ServiceException("录制文件读取失败");
        }
    }

    private String buildPlaybackUrl(Long recordId, Long userId)
    {
        long exp = System.currentTimeMillis() / 1000 + PLAYBACK_TTL_SECONDS;
        String sig = sign(recordId, userId, exp);
        return "/enterprise/exam/recordings/" + recordId + "/stream?exp=" + exp
                + "&uid=" + userId + "&sig=" + sig;
    }

    private String sign(Long recordId, Long userId, long exp)
    {
        try
        {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(tokenSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            String payload = EXAM_SIGN_DOMAIN + "|" + recordId + "|" + userId + "|" + exp;
            return Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(mac.doFinal(payload.getBytes(StandardCharsets.UTF_8)));
        }
        catch (Exception ex)
        {
            throw new ServiceException("生成回放地址失败");
        }
    }

    private static String resolveRoomName(Map<String, Object> payload)
    {
        Map<String, Object> room = valueAsMap(payload.get("room"));
        if (room != null && StringUtils.isNotEmpty(str(room.get("name"))))
        {
            return str(room.get("name"));
        }
        Object rawInfo = payload.get("egressInfo") != null ? payload.get("egressInfo") : payload.get("egress_info");
        Map<String, Object> info = valueAsMap(rawInfo);
        if (info != null)
        {
            String name = str(info.get("roomName") != null ? info.get("roomName") : info.get("room_name"));
            if (StringUtils.isNotEmpty(name))
            {
                return name;
            }
        }
        return null;
    }

    private static Long parseRecordId(String roomName)
    {
        if (roomName == null || !roomName.startsWith(ROOM_PREFIX))
        {
            return null;
        }
        try
        {
            return Long.valueOf(roomName.substring(ROOM_PREFIX.length()));
        }
        catch (NumberFormatException ex)
        {
            return null;
        }
    }

    private static boolean isScreenShare(Map<String, Object> payload)
    {
        Map<String, Object> track = valueAsMap(payload.get("track"));
        Map<String, Object> participant = valueAsMap(payload.get("participant"));
        // 仅接受主机位（候选人电脑）的屏幕共享轨道
        String identity = participant == null ? null : str(participant.get("identity"));
        if (StringUtils.isNotEmpty(identity) && !identity.startsWith("exam-main"))
        {
            return false;
        }
        if (track == null)
        {
            return false;
        }
        String source = str(track.get("source")).toUpperCase();
        return source.contains("SCREEN_SHARE");
    }

    private static Map<String, Object> resolveEgressFile(Map<String, Object> info)
    {
        Map<String, Object> direct = valueAsMap(info.get("file"));
        if (direct != null && (direct.containsKey("size") || direct.containsKey("filename")))
        {
            return direct;
        }
        Object results = info.get("fileResults") != null ? info.get("fileResults") : info.get("file_results");
        if (results instanceof List && !((List<?>) results).isEmpty())
        {
            Map<String, Object> item = valueAsMap(((List<?>) results).get(0));
            if (item != null)
            {
                Map<String, Object> nested = valueAsMap(item.get("file"));
                return nested == null ? item : nested;
            }
        }
        return direct;
    }

    private static String resolveEgressUrl(String filename)
    {
        if (StringUtils.isEmpty(filename) || !filename.startsWith(EGRESS_OUTPUT_ROOT + "/"))
        {
            return null;
        }
        return Constants.RESOURCE_PREFIX + "/upload/recording" + filename.substring(EGRESS_OUTPUT_ROOT.length());
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> valueAsMap(Object value)
    {
        if (value instanceof Map)
        {
            return (Map<String, Object>) value;
        }
        return null;
    }

    private static String str(Object value)
    {
        return value == null ? null : String.valueOf(value);
    }

    private static Integer asInt(Object value)
    {
        if (value == null)
        {
            return null;
        }
        if (value instanceof Number)
        {
            return ((Number) value).intValue();
        }
        try
        {
            return Integer.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ex)
        {
            return null;
        }
    }

    private static Long asLong(Object value)
    {
        if (value == null)
        {
            return null;
        }
        if (value instanceof Number)
        {
            return ((Number) value).longValue();
        }
        try
        {
            return Long.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ex)
        {
            return null;
        }
    }

    private static String truncate(String text)
    {
        if (text == null)
        {
            return null;
        }
        return text.length() <= 500 ? text : text.substring(0, 500);
    }

    private static String formatSize(Long bytes)
    {
        if (bytes == null)
        {
            return null;
        }
        if (bytes < 1024)
        {
            return bytes + " B";
        }
        double kb = bytes / 1024.0;
        if (kb < 1024)
        {
            return String.format("%.1f KB", kb);
        }
        double mb = kb / 1024.0;
        if (mb < 1024)
        {
            return String.format("%.1f MB", mb);
        }
        return String.format("%.2f GB", mb / 1024.0);
    }
}
