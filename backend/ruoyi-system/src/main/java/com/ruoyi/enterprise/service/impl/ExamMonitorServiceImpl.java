package com.ruoyi.enterprise.service.impl;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.mapper.ExamMonitorMapper;
import com.ruoyi.enterprise.service.IExamMonitorService;
import com.ruoyi.system.mapper.DashboardMapper;

/**
 * 在线笔试 - 双机位监考服务实现
 *
 * <p>按 LiveKit Access Token 协议生成 HS256 JWT（与面试会议同一套
 * livekit.api-key/api-secret 配置），但房间为笔试专用 EXAM-{recordId}，
 * 与面试场次解耦，故不复用也不改动 LiveKitTokenServiceImpl 的场次校验逻辑。
 * 副机位手机 H5 无法登录候选人端，凭 erc_sub_camera_token 接入码换取令牌。</p>
 *
 * @author enterprise
 */
@Service
public class ExamMonitorServiceImpl implements IExamMonitorService
{
    private static final DateTimeFormatter TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    /** 副机位心跳超过该秒数视为掉线（副机位每 15 秒上报一次，容忍一次漏报） */
    private static final long SUB_ONLINE_WINDOW_SEC = 30;

    /** 笔试房间名前缀 */
    private static final String ROOM_PREFIX = "EXAM-";

    @Value("${livekit.api-key:}")
    private String apiKey;

    @Value("${livekit.api-secret:}")
    private String apiSecret;

    @Value("${livekit.url:ws://localhost:7880}")
    private String livekitUrl;

    @Value("${livekit.token-ttl-seconds:7200}")
    private long ttlSeconds;

    @Autowired
    private ExamMonitorMapper examMonitorMapper;

    @Autowired
    private DashboardMapper dashboardMapper;

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Override
    public Map<String, Object> getMonitorInfo(Long userId, Long recordId, String clientHost)
    {
        Map<String, Object> record = requireOwnedActive(userId, recordId);
        examMonitorMapper.insertMonitorIfAbsent(recordId);

        String code = asString(record.get("subToken"));
        if (StringUtils.isEmpty(code))
        {
            code = UUID.randomUUID().toString().replace("-", "");
            examMonitorMapper.updateSubCamera(recordId, code,
                    "/exam-sub?recordId=" + recordId + "&code=" + code);
        }

        Long talId = asLong(record.get("talId"));
        String room = roomOf(recordId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("recordId", recordId);
        result.put("room", room);
        result.put("url", livekitUrlFor(clientHost));
        result.put("token", issueExamToken(room, "exam-main-" + talId, true));
        result.put("identity", "exam-main-" + talId);
        result.put("joinCode", code);
        result.put("subUrl", "/exam-sub?recordId=" + recordId + "&code=" + code);
        result.put("forceDualCamera", record.get("forceDualCamera"));
        result.put("sub", monitorStatus(recordId));
        return result;
    }

    @Override
    public boolean isDualCameraReady(Long recordId)
    {
        Map<String, Object> record = examMonitorMapper.selectRecordForMonitor(recordId);
        if (record == null)
        {
            return false;
        }
        if (asInt(record.get("forceDualCamera")) != 1)
        {
            return true;
        }
        return Boolean.TRUE.equals(monitorStatus(recordId).get("subOnline"));
    }

    @Override
    public Map<String, Object> subJoin(Long recordId, String code, String clientHost)
    {
        Map<String, Object> record = requireSubCode(recordId, code);
        examMonitorMapper.insertMonitorIfAbsent(recordId);
        examMonitorMapper.updateSubJoin(recordId);
        String room = roomOf(recordId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("room", room);
        result.put("url", livekitUrlFor(clientHost));
        result.put("token", issueExamToken(room, "exam-sub-" + recordId, true));
        result.put("identity", "exam-sub-" + recordId);
        result.put("candidateName", maskName(asString(record.get("candidateName"))));
        result.put("paperName", record.get("paperName"));
        return result;
    }

    @Override
    public Map<String, Object> subPing(Long recordId, String code)
    {
        requireSubCode(recordId, code);
        examMonitorMapper.updateSubHeartbeat(recordId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("ok", true);
        return result;
    }

    @Override
    public Map<String, Object> subLeave(Long recordId, String code)
    {
        requireSubCode(recordId, code);
        examMonitorMapper.updateSubLeave(recordId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("ok", true);
        return result;
    }

    @Override
    public List<Map<String, Object>> listOngoing(Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        List<Map<String, Object>> list = examMonitorMapper.selectOngoingRecords(companyId);
        List<Map<String, Object>> result = new ArrayList<>();
        for (Map<String, Object> item : list)
        {
            Map<String, Object> row = new LinkedHashMap<>(item);
            row.put("subOnline", isSubOnline(asInt(item.get("subStatus")), asTime(item.get("subHeartbeatAt"))));
            result.add(row);
        }
        return result;
    }

    @Override
    public List<Map<String, Object>> overview(Long userId, String examState, String keyword,
            Integer pageNum, Integer pageSize)
    {
        Long companyId = resolveCompanyId(userId);
        String state = normalizeExamState(examState);
        String kw = StringUtils.isEmpty(keyword) ? null : keyword.trim();
        PageUtils.startPage(pageNum, pageSize);
        List<Map<String, Object>> list = examMonitorMapper.selectOverview(companyId, state, kw);
        for (Map<String, Object> row : list)
        {
            LocalDateTime startAt = asTime(row.get("startAt"));
            LocalDateTime deadlineAt = asTime(row.get("deadlineAt"));
            LocalDateTime heartbeat = asTime(row.get("subHeartbeatAt"));
            row.put("startAt", formatTime(startAt));
            row.put("deadlineAt", formatTime(deadlineAt));
            row.put("subHeartbeatAt", formatTime(heartbeat));
            row.putIfAbsent("recordId", null);
            row.putIfAbsent("applicationId", null);
            row.putIfAbsent("score", null);
            row.put("subOnline", isSubOnline(asInt(row.get("subStatus")), heartbeat));
            row.put("overdue", asInt(row.get("overdue")) == 1);
            // 屏幕共享：仅进行中且共享中为 true
            row.put("screenShareOnline", "ongoing".equals(String.valueOf(row.get("examState")))
                    && asInt(row.get("screenShareStatus")) == 1);
        }
        return list;
    }

    @Override
    public boolean handleScreenShareWebhook(Map<String, Object> payload)
    {
        if (payload == null)
        {
            return false;
        }
        String event = payload.get("event") == null ? null : String.valueOf(payload.get("event"));
        String roomName = resolveRoomName(payload);
        if (StringUtils.isEmpty(roomName) || !roomName.startsWith(ROOM_PREFIX))
        {
            return false;
        }
        // 笔试房间的其它事件（含历史遗留的 egress_*）不再需要处理，直接消费掉
        if (!"track_published".equals(event) && !"track_unpublished".equals(event))
        {
            return true;
        }
        Long recordId = parseRecordId(roomName);
        if (recordId == null || !isScreenShare(payload))
        {
            return true;
        }
        examMonitorMapper.updateScreenShareStatus(recordId, "track_published".equals(event) ? 1 : 2);
        return true;
    }

    private static String resolveRoomName(Map<String, Object> payload)
    {
        Object room = payload.get("room");
        if (room instanceof Map)
        {
            Object name = ((Map<?, ?>) room).get("name");
            if (name != null && StringUtils.isNotEmpty(String.valueOf(name)))
            {
                return String.valueOf(name);
            }
        }
        return null;
    }

    private static Long parseRecordId(String roomName)
    {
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
        Object trackRaw = payload.get("track");
        if (!(trackRaw instanceof Map))
        {
            return false;
        }
        Object source = ((Map<?, ?>) trackRaw).get("source");
        if (source == null || !String.valueOf(source).toUpperCase().contains("SCREEN_SHARE"))
        {
            return false;
        }
        // 仅接受主机位（候选人电脑）的屏幕共享轨道
        Object participantRaw = payload.get("participant");
        if (participantRaw instanceof Map)
        {
            Object identity = ((Map<?, ?>) participantRaw).get("identity");
            if (identity != null && !String.valueOf(identity).startsWith("exam-main"))
            {
                return false;
            }
        }
        return true;
    }

    @Override
    public Map<String, Object> scheduleStatus(Long userId, Long scheduleId, Long candidateUserId)
    {
        if (scheduleId == null)
        {
            return null;
        }
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> info = examMonitorMapper.selectScheduleInfo(companyId, scheduleId);
        if (info == null)
        {
            return null;
        }
        Map<String, Object> row = new LinkedHashMap<>(info);
        if (candidateUserId != null)
        {
            Map<String, Object> record = examMonitorMapper.selectLatestRecordBySchedule(
                    companyId, scheduleId, candidateUserId);
            if (record != null)
            {
                row.putAll(record);
                row.put("subOnline", isSubOnline(asInt(record.get("subStatus")), asTime(record.get("subHeartbeatAt"))));
            }
        }
        return row;
    }

    @Override
    public Map<String, Object> proctorToken(Long userId, Long recordId)
    {
        Map<String, Object> record = examMonitorMapper.selectRecordForMonitor(recordId);
        if (record == null || !resolveCompanyId(userId).equals(asLong(record.get("companyId"))))
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        int status = asInt(record.get("status"));
        if (status != 0 && status != 1)
        {
            throw new ServiceException("考试已结束，无法进入监考");
        }
        String room = roomOf(recordId);
        String identity = "exam-proctor-" + userId;
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("room", room);
        result.put("url", livekitUrl);
        result.put("token", issueExamToken(room, identity, false));
        result.put("identity", identity);
        result.put("talId", record.get("talId"));
        result.put("scheduleId", record.get("scheduleId"));
        result.put("candidateName", record.get("candidateName"));
        result.put("positionTitle", record.get("positionTitle"));
        result.put("paperName", record.get("paperName"));
        result.put("recordStatus", record.get("status"));
        result.put("sub", monitorStatus(recordId));
        return result;
    }

    // ==================== 内部逻辑 ====================

    private Map<String, Object> requireOwnedActive(Long userId, Long recordId)
    {
        Map<String, Object> record = examMonitorMapper.selectRecordOwned(userId, recordId);
        if (record == null)
        {
            throw new ServiceException("考试记录不存在或无权访问");
        }
        int status = asInt(record.get("status"));
        // 状态0为设备检测阶段（尚未开考），同样需要主机位/副机位连接，保证开考前可预览画面
        if (status != 0 && status != 1)
        {
            throw new ServiceException("考试未处于进行中，无需监考");
        }
        return record;
    }

    /** 副机位接入码校验：码匹配且考试进行中，返回记录信息 */
    private Map<String, Object> requireSubCode(Long recordId, String code)
    {
        Map<String, Object> record = examMonitorMapper.selectRecordForMonitor(recordId);
        if (record == null)
        {
            throw new ServiceException("副机位链接无效");
        }
        String stored = asString(record.get("subToken"));
        if (StringUtils.isEmpty(stored) || StringUtils.isEmpty(code)
                || !MessageDigest.isEqual(stored.getBytes(StandardCharsets.UTF_8), code.getBytes(StandardCharsets.UTF_8)))
        {
            throw new ServiceException("副机位接入码无效");
        }
        int status = asInt(record.get("status"));
        // 允许设备检测阶段（状态0）副机位提前接入，便于考生开考前调整机位
        if (status != 0 && status != 1)
        {
            throw new ServiceException("考试未处于进行中，副机位不可加入");
        }
        return record;
    }

    /**
     * 副机位/主机位共用一份 LiveKit 地址配置；本机配置多为 localhost，
     * 手机端无法访问电脑的 localhost，故按请求主机名替换，保持端口与协议不变。
     */
    private String livekitUrlFor(String clientHost)
    {
        if (StringUtils.isEmpty(clientHost))
        {
            return livekitUrl;
        }
        try
        {
            URI uri = new URI(livekitUrl);
            String host = uri.getHost();
            if (host == null || !("localhost".equalsIgnoreCase(host) || "127.0.0.1".equals(host)))
            {
                return livekitUrl;
            }
            return new URI(uri.getScheme(), null, clientHost, uri.getPort(), null, null, null).toString();
        }
        catch (Exception e)
        {
            return livekitUrl;
        }
    }

    private Map<String, Object> monitorStatus(Long recordId)
    {
        Map<String, Object> monitor = examMonitorMapper.selectMonitor(recordId);
        Map<String, Object> status = new LinkedHashMap<>();
        if (monitor == null)
        {
            status.put("subStatus", 0);
            status.put("subOnline", false);
            return status;
        }
        int subStatus = asInt(monitor.get("subStatus"));
        status.put("subStatus", subStatus);
        status.put("subJoinAt", monitor.get("subJoinAt"));
        status.put("lastHeartbeatAt", monitor.get("lastHeartbeatAt"));
        status.put("subOnline", isSubOnline(subStatus, asTime(monitor.get("lastHeartbeatAt"))));
        return status;
    }

    private boolean isSubOnline(Integer subStatus, LocalDateTime heartbeat)
    {
        if (subStatus == null || subStatus != 1 || heartbeat == null)
        {
            return false;
        }
        return Duration.between(heartbeat, LocalDateTime.now()).getSeconds() <= SUB_ONLINE_WINDOW_SEC;
    }

    private String roomOf(Long recordId)
    {
        return "EXAM-" + recordId;
    }

    /** 笔试监考令牌有效期：至少覆盖4小时长卷场景 */
    private long examTtlSeconds()
    {
        return Math.max(ttlSeconds, 14400L);
    }

    private String issueExamToken(String room, String identity, boolean canPublish)
    {
        if (StringUtils.isEmpty(apiKey) || StringUtils.isEmpty(apiSecret))
        {
            throw new ServiceException("LiveKit 服务未配置（livekit.api-key / livekit.api-secret）");
        }
        long now = System.currentTimeMillis() / 1000L;
        Map<String, Object> video = new LinkedHashMap<>();
        video.put("kind", "participant");
        video.put("room", room);
        video.put("roomJoin", true);
        video.put("canPublish", canPublish);
        video.put("canSubscribe", true);
        video.put("canPublishData", canPublish);

        Map<String, Object> claims = new LinkedHashMap<>();
        claims.put("iss", apiKey);
        claims.put("sub", identity);
        claims.put("nbf", now - 10);
        claims.put("exp", now + examTtlSeconds());
        claims.put("video", video);
        return signHs256(claims);
    }

    /** 生成 LiveKit Access Token（header.payload.signature，Base64URL 无填充） */
    private String signHs256(Map<String, Object> claims)
    {
        try
        {
            Map<String, Object> header = new LinkedHashMap<>();
            header.put("alg", "HS256");
            header.put("typ", "JWT");
            Base64.Encoder encoder = Base64.getUrlEncoder().withoutPadding();
            String signingInput = encoder.encodeToString(objectMapper.writeValueAsBytes(header))
                    + "." + encoder.encodeToString(objectMapper.writeValueAsBytes(claims));
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(apiSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            byte[] signature = mac.doFinal(signingInput.getBytes(StandardCharsets.US_ASCII));
            return signingInput + "." + encoder.encodeToString(signature);
        }
        catch (Exception e)
        {
            throw new ServiceException("签发笔试监考令牌失败：" + e.getMessage());
        }
    }

    /** 候选人姓名脱敏：保留首字符，其余以 * 替代 */
    private String maskName(String name)
    {
        if (StringUtils.isEmpty(name))
        {
            return name;
        }
        return name.substring(0, 1) + "**";
    }

    /** 总览状态筛选：空或 all 不过滤，其余仅接受四类卡片状态 */
    private String normalizeExamState(String examState)
    {
        String state = StringUtils.isEmpty(examState) ? "all" : examState.trim().toLowerCase();
        if (!"all".equals(state) && !"pending".equals(state) && !"ongoing".equals(state)
                && !"finished".equals(state) && !"cancelled".equals(state))
        {
            throw new ServiceException("考试状态筛选不合法");
        }
        return state;
    }

    private Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("当前账号未绑定企业");
        }
        return companyId;
    }

    // ==================== 工具 ====================

    private LocalDateTime asTime(Object value)
    {
        if (value instanceof LocalDateTime)
        {
            return (LocalDateTime) value;
        }
        if (value instanceof java.sql.Timestamp)
        {
            return ((java.sql.Timestamp) value).toLocalDateTime();
        }
        String s = asString(value);
        if (s == null)
        {
            return null;
        }
        try
        {
            if (s.length() == 16)
            {
                s = s + ":00";
            }
            return LocalDateTime.parse(s, TIME_FORMAT);
        }
        catch (Exception e)
        {
            return null;
        }
    }

    private Long asLong(Object v)
    {
        if (v == null)
        {
            return null;
        }
        if (v instanceof Number)
        {
            return ((Number) v).longValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : Long.valueOf(s);
    }

    private int asInt(Object v)
    {
        if (v == null)
        {
            return 0;
        }
        if (v instanceof Number)
        {
            return ((Number) v).intValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? 0 : Integer.parseInt(s);
    }

    private String asString(Object v)
    {
        return v == null ? null : String.valueOf(v).trim();
    }

    private String formatTime(LocalDateTime time)
    {
        return time == null ? null : TIME_FORMAT.format(time);
    }
}
