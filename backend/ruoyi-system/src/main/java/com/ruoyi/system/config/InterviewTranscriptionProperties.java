package com.ruoyi.system.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;

/**
 * 面试录像批量转写配置。
 *
 * <p>与 app.asr 的实时字幕通道相互独立：实时字幕走腾讯云 WebSocket，
 * 本配置用于面试结束后把 LiveKit 录像交给 SenseVoice HTTP 服务转成逐字稿，
 * 供 AI 报告评分使用。</p>
 *
 * @author ruoyi
 */
@Configuration
@ConfigurationProperties(prefix = "app.report.transcription")
public class InterviewTranscriptionProperties
{
    /** 总开关；关闭后报告只使用已有逐字稿 */
    private boolean enabled = true;

    /** SenseVoice 服务根地址，例如 http://127.0.0.1:1270 */
    private String baseUrl = "http://127.0.0.1:1270";

    /** 识别语言，auto 交给服务自动判断 */
    private String language = "auto";

    /** 连接识别服务的超时（秒） */
    private int connectTimeoutSeconds = 5;

    /** 单次识别读取超时（秒），长面试录像可能处理数分钟 */
    private int readTimeoutSeconds = 600;

    /** 等待录制文件落盘的最长时间（秒）；MinIO 上传长录像可能慢于本地落盘 */
    private int waitRecordingSeconds = 300;

    /** 轮询录制状态的间隔（秒） */
    private int pollSeconds = 3;

    /** 允许上传的最大录像大小（MB）；长面试 720p 录像可能超过 300MB */
    private int maxFileMb = 1024;

    /** 少于该字符数视为空转写 */
    private int minTextChars = 20;

    public boolean isEnabled()
    {
        return enabled;
    }

    public void setEnabled(boolean enabled)
    {
        this.enabled = enabled;
    }

    public String getBaseUrl()
    {
        return baseUrl;
    }

    public void setBaseUrl(String baseUrl)
    {
        this.baseUrl = baseUrl;
    }

    public String getLanguage()
    {
        return language;
    }

    public void setLanguage(String language)
    {
        this.language = language;
    }

    public int getConnectTimeoutSeconds()
    {
        return connectTimeoutSeconds;
    }

    public void setConnectTimeoutSeconds(int connectTimeoutSeconds)
    {
        this.connectTimeoutSeconds = connectTimeoutSeconds;
    }

    public int getReadTimeoutSeconds()
    {
        return readTimeoutSeconds;
    }

    public void setReadTimeoutSeconds(int readTimeoutSeconds)
    {
        this.readTimeoutSeconds = readTimeoutSeconds;
    }

    public int getWaitRecordingSeconds()
    {
        return waitRecordingSeconds;
    }

    public void setWaitRecordingSeconds(int waitRecordingSeconds)
    {
        this.waitRecordingSeconds = waitRecordingSeconds;
    }

    public int getPollSeconds()
    {
        return pollSeconds;
    }

    public void setPollSeconds(int pollSeconds)
    {
        this.pollSeconds = pollSeconds;
    }

    public int getMaxFileMb()
    {
        return maxFileMb;
    }

    public void setMaxFileMb(int maxFileMb)
    {
        this.maxFileMb = maxFileMb;
    }

    public int getMinTextChars()
    {
        return minTextChars;
    }

    public void setMinTextChars(int minTextChars)
    {
        this.minTextChars = minTextChars;
    }
}
