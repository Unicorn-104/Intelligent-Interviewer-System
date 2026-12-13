package com.ruoyi.enterprise.service;

import java.util.List;
import java.util.Map;

/**
 * 在线笔试 - 双机位监考服务
 *
 * <p>主机位=候选人电脑端 LiveKit 推流，副机位=手机 H5 经接入码加入同一房间推流，
 * 企业端监考以观察者身份入会并排查看两路画面。房间按考试记录维度命名 EXAM-{recordId}。</p>
 *
 * @author enterprise
 */
public interface IExamMonitorService
{
    /** 候选人端：主机位入会信息 + 副机位接入码/二维码地址 + 副机位状态 */
    public Map<String, Object> getMonitorInfo(Long userId, Long recordId, String clientHost);

    /** 强制双机位考试要求副机位在线；非双机位考试直接返回 true */
    public boolean isDualCameraReady(Long recordId);

    /** 副机位H5：凭 recordId+接入码换取入会令牌（匿名） */
    public Map<String, Object> subJoin(Long recordId, String code, String clientHost);

    /** 副机位H5：心跳保活（匿名） */
    public Map<String, Object> subPing(Long recordId, String code);

    /** 副机位H5：离开标记断开（匿名） */
    public Map<String, Object> subLeave(Long recordId, String code);

    /** 企业端：进行中的考试记录列表（含副机位在线状态） */
    public List<Map<String, Object>> listOngoing(Long userId);

    /**
     * 企业端：监考总览卡片（未开始/进行中/已结束/已取消），按「考生 × 场次」聚合。
     *
     * @param examState all/pending/ongoing/finished/cancelled，可为空
     * @param keyword 考生姓名/岗位/试卷模糊匹配，可为空
     */
    public List<Map<String, Object>> overview(Long userId, String examState, String keyword,
            Integer pageNum, Integer pageSize);

    /** 企业端：监考观察者入会令牌 */
    public Map<String, Object> proctorToken(Long userId, Long recordId);

    /** 企业端：指定考试安排下某候选人的最新考试记录状态（无记录返回 null，即待开始） */
    public Map<String, Object> scheduleStatus(Long userId, Long scheduleId, Long candidateUserId);

    /**
     * 处理 LiveKit Webhook 中属于笔试房间（EXAM-*）的事件：仅同步主机位屏幕共享状态。
     *
     * @param payload 原始 Webhook 负载
     * @return 是否为笔试事件（true 表示已处理，不再走面试逻辑）
     */
    public boolean handleScreenShareWebhook(Map<String, Object> payload);
}
