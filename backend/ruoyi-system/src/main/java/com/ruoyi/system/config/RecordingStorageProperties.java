package com.ruoyi.system.config;

import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.context.annotation.Configuration;
import org.springframework.validation.annotation.Validated;

/**
 * 面试录制存储配置。
 *
 * <p>默认 S3，保证服务器重启后录像仍保存在 MinIO；只有显式配置
 * {@code app.recording.storage.provider=local} 才回退本地磁盘。</p>
 */
@Configuration
@ConfigurationProperties(prefix = "app.recording.storage")
@Validated
public class RecordingStorageProperties
{
    public enum Provider { LOCAL, S3 }

    @NotNull
    private Provider provider = Provider.S3;

    public Provider getProvider()
    {
        return provider;
    }

    public void setProvider(Provider provider)
    {
        this.provider = provider;
    }
}
