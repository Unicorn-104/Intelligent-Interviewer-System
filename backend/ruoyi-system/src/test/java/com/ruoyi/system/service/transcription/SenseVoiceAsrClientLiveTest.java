package com.ruoyi.system.service.transcription;

import java.io.File;
import com.ruoyi.system.config.InterviewTranscriptionProperties;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrResult;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;

import static org.junit.jupiter.api.Assertions.*;

/**
 * 手动联调真实 SenseVoice 服务；默认跳过，避免 CI 依赖内网。
 * 运行方式：设置 SENSEVOICE_LIVE_URL 与 SENSEVOICE_LIVE_FILE 后执行该测试。
 */
@EnabledIfEnvironmentVariable(named = "SENSEVOICE_LIVE_URL", matches = ".+")
class SenseVoiceAsrClientLiveTest
{
    @Test
    void transcribesRealMediaFile() throws Exception
    {
        String path = System.getenv("SENSEVOICE_LIVE_FILE");
        assertNotNull(path, "SENSEVOICE_LIVE_FILE is required");
        InterviewTranscriptionProperties properties = new InterviewTranscriptionProperties();
        properties.setBaseUrl(System.getenv("SENSEVOICE_LIVE_URL"));
        properties.setReadTimeoutSeconds(600);
        SenseVoiceAsrClient client = new SenseVoiceAsrClient(properties);

        AsrResult result = client.transcribe(new File(path));

        assertNotNull(result.getText());
        assertFalse(result.getText().isBlank());
        System.out.println("SENSEVOICE_LIVE_TEXT=" + result.getText());
        System.out.println("SENSEVOICE_LIVE_SEGMENTS=" + result.getSegments().size());
    }
}
