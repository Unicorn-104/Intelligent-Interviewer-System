package com.ruoyi.web.controller.msg;

import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import com.ruoyi.system.service.IInterviewAutomationService;

/**
 * 企业端面试流程自动化调度器
 *
 * 每 60 秒扫描一次：开始前自动邀约（失败退避重试）、纯AI场次到点收口、未参加标记。
 * 与 {@link AppointmentRemindScheduler} 的邮件提醒互不改写状态字段，可同时开启。
 *
 * @author ruoyi
 */
@Component
public class InterviewAutomationScheduler
{
    private static final Logger log = LoggerFactory.getLogger(InterviewAutomationScheduler.class);

    /** 总开关：关闭后停止所有自动邀约与收口，不影响手工发起面试 */
    @Value("${ruoyi.interview.automation-enabled:true}")
    private boolean automationEnabled;

    @Autowired
    private IInterviewAutomationService automationService;

    @Scheduled(fixedDelay = 60_000L)
    public void run()
    {
        if (!automationEnabled)
        {
            return;
        }
        try
        {
            automationService.releaseStaleLocks();
            List<Long> candidates = automationService.findInviteCandidates();
            for (Long appointmentId : candidates)
            {
                try
                {
                    if (automationService.claim(appointmentId))
                    {
                        automationService.invite(appointmentId);
                    }
                }
                catch (Exception e)
                {
                    automationService.recordFailure(appointmentId, e.getMessage());
                    log.warn("面试自动邀约失败，appointmentId={}", appointmentId, e);
                }
            }
        }
        catch (Exception e)
        {
            log.error("面试自动邀约扫描失败", e);
        }
        try
        {
            automationService.closeExpiredAiSessions();
        }
        catch (Exception e)
        {
            log.error("纯AI场次自动收口扫描失败", e);
        }
        try
        {
            automationService.markNoShow();
        }
        catch (Exception e)
        {
            log.error("面试未参加标记扫描失败", e);
        }
    }
}
