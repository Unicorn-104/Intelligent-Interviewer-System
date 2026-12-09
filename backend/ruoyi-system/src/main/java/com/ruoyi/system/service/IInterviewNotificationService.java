package com.ruoyi.system.service;

import java.util.Map;

/**
 * 面试通知模板与站内消息下发。
 */
public interface IInterviewNotificationService
{
    /**
     * 确保企业拥有「面试通知 / 面试提醒」两张可编辑的默认模板。
     * 已有模板不覆盖；历史 10 分钟提醒文案会校正为当前提前量。
     */
    void ensureDefaultTemplates(Long companyId);

    /**
     * 面试邀约创建后发送站内面试通知。
     *
     * @return 是否实际写入通知
     */
    boolean sendScheduledNotice(Long appointmentId);

    /**
     * 面试开始前发送站内提醒；会议卡片由自动邀约流程继续发送。
     *
     * @param appointment 自动邀约查询出的预约数据
     * @param meetingUrl  已生成或复用的候选人会议链接
     * @param leadMinutes 当前提前量（分钟）
     * @return 是否实际写入通知
     */
    boolean sendReminder(Map<String, Object> appointment, String meetingUrl, long leadMinutes);
}
