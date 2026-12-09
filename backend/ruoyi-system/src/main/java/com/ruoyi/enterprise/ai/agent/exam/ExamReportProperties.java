package com.ruoyi.enterprise.ai.agent.exam;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;

/**
 * 笔试 AI 报告生成参数。
 *
 * <p>模型与密钥仍来自数据库 t_model_provider；关闭 enabled 可回滚为仅展示
 * 系统判分与逐题作答，不调用模型。</p>
 */
@Configuration
@ConfigurationProperties(prefix = "app.report.exam")
public class ExamReportProperties
{
    /** 总开关 */
    private boolean enabled = true;

    /** 单次模型调用最大输出 token */
    @Min(500) @Max(8000) private int maxTokens = 4000;

    /** 单次模型调用超时（秒） */
    @Min(10) @Max(180) private int callTimeoutSeconds = 90;

    /** 同时生成报告的最大记录数 */
    @Min(1) @Max(4) private int maxConcurrentRequests = 2;

    /** 生成中超时后允许重新抢占的分钟数 */
    @Min(1) @Max(60) private int retryWindowMinutes = 10;

    /** 送入模型的单题作答最大字符数，避免编程题答案过长 */
    @Min(200) @Max(8000) private int maxAnswerChars = 2000;

    /** 单份报告最多送入模型的题目数 */
    @Min(1) @Max(200) private int maxQuestions = 80;

    /** 单份报告送入模型的题目 JSON 总字符预算，避免超出模型上下文 */
    @Min(10000) @Max(200000) private int maxPayloadChars = 60000;

    public boolean isEnabled()
    {
        return enabled;
    }

    public void setEnabled(boolean enabled)
    {
        this.enabled = enabled;
    }

    public int getMaxTokens()
    {
        return maxTokens;
    }

    public void setMaxTokens(int maxTokens)
    {
        this.maxTokens = maxTokens;
    }

    public int getCallTimeoutSeconds()
    {
        return callTimeoutSeconds;
    }

    public void setCallTimeoutSeconds(int callTimeoutSeconds)
    {
        this.callTimeoutSeconds = callTimeoutSeconds;
    }

    public int getMaxConcurrentRequests()
    {
        return maxConcurrentRequests;
    }

    public void setMaxConcurrentRequests(int maxConcurrentRequests)
    {
        this.maxConcurrentRequests = maxConcurrentRequests;
    }

    public int getRetryWindowMinutes()
    {
        return retryWindowMinutes;
    }

    public void setRetryWindowMinutes(int retryWindowMinutes)
    {
        this.retryWindowMinutes = retryWindowMinutes;
    }

    public int getMaxAnswerChars()
    {
        return maxAnswerChars;
    }

    public void setMaxAnswerChars(int maxAnswerChars)
    {
        this.maxAnswerChars = maxAnswerChars;
    }

    public int getMaxQuestions()
    {
        return maxQuestions;
    }

    public void setMaxQuestions(int maxQuestions)
    {
        this.maxQuestions = maxQuestions;
    }

    public int getMaxPayloadChars()
    {
        return maxPayloadChars;
    }

    public void setMaxPayloadChars(int maxPayloadChars)
    {
        this.maxPayloadChars = maxPayloadChars;
    }
}
