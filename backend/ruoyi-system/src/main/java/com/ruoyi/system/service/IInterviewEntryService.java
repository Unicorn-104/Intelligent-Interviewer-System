package com.ruoyi.system.service;

import java.util.Map;

/**
 * 招聘者从预约卡片直接进入面试会议。
 */
public interface IInterviewEntryService
{
    /**
     * 校验预约时间/权限，必要时触发生成场次与面试卡片，返回会议上下文。
     */
    Map<String, Object> enterAppointment(Long userId, Long appointmentId);
}
