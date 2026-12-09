package com.ruoyi.enterprise.service;

import java.io.File;
import java.util.Map;

/**
 * 在线笔试录制与屏幕共享状态服务。
 *
 * <p>开考后异步启动 LiveKit Egress 合成录制（房间 EXAM-{recordId}），
 * 交卷/超时/缺考后异步停录，最终状态由 LiveKit Webhook 收敛；
 * 同时提供企业端签名回放的签发与校验。</p>
 *
 * @author enterprise
 */
public interface IExamRecordingService
{
    /** 开考后异步起录（幂等；失败不影响考试） */
    public void startForRecordAsync(Long recordId);

    /** 结束考试后异步停录（幂等；文件由 Egress 落盘并经 Webhook 回填） */
    public void stopForRecordAsync(Long recordId);

    /** 企业端查询某场考试的录制状态与回放地址（限本企业） */
    public Map<String, Object> recordingInfo(Long userId, Long recordId);

    /**
     * 处理 LiveKit Webhook 中属于 EXAM- 房间的事件：屏幕共享状态与 Egress 结束回填。
     *
     * @param payload 原始 Webhook 负载
     * @return 是否为笔试事件（true 表示已处理）
     */
    public boolean handleLiveKitWebhook(Map<String, Object> payload);

    /** 按签名校验并定位笔试录制文件（供流式播放，支持 Range） */
    public File resolveRecordingFile(Long recordId, long exp, Long uid, String sig);
}
