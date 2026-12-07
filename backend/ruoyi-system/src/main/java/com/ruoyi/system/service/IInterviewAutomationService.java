package com.ruoyi.system.service;

import java.util.List;
import java.util.Map;

/**
 * 企业端面试流程自动化服务
 *
 * 负责预约开始前的自动邀约、失败重试、纯AI场次到点收口与未参加标记；
 * 取消 / 改期时由排期服务调用 {@link #invalidate(Long, String)} 与
 * {@link #resetForReschedule(Long)} 保持自动化状态一致。
 *
 * @author ruoyi
 */
public interface IInterviewAutomationService
{
    /**
     * 回收超时未完成的自动处理认领，允许失败后受控重试
     */
    public void releaseStaleLocks();

    /**
     * 查询进入邀约窗口、尚未自动处理的预约ID
     */
    public List<Long> findInviteCandidates();

    /**
     * 条件认领预约的自动处理权，只有返回 true 的实例继续执行
     */
    public boolean claim(Long appointmentId);

    /**
     * 建场并发送 IM 邀约，成功后推进自动化状态为「邀约已发送」
     */
    public Map<String, Object> invite(Long appointmentId);

    /**
     * 记录自动处理失败原因，达到最大尝试次数时置为异常待人工处理
     */
    public void recordFailure(Long appointmentId, String error);

    /**
     * 预约结束后收口仍在进行中的纯AI场次
     *
     * @return 成功收口的场次数
     */
    public int closeExpiredAiSessions();

    /**
     * 标记窗口结束仍未产生有效场次的预约为「未参加」
     *
     * @return 新标记的预约数
     */
    public int markNoShow();

    /**
     * 预约取消或失效：停止自动处理，并终止未结束场次
     */
    public void invalidate(Long appointmentId, String reason);

    /**
     * 改期后重置自动化状态，让下一轮扫描按新时间重新邀约
     */
    public void resetForReschedule(Long appointmentId);
}
