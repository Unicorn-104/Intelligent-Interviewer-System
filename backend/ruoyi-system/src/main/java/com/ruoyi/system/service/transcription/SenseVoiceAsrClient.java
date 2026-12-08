package com.ruoyi.system.service.transcription;

import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.SequenceInputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.ruoyi.system.config.InterviewTranscriptionProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * SenseVoice HTTP 批量转写客户端。
 *
 * <p>只向部署好的 SenseVoice /asr 接口上传录像文件，不处理实时音频；
 * 日志只输出文件名、大小与字符数，禁止输出转写原文。</p>
 *
 * @author ruoyi
 */
@Component
public class SenseVoiceAsrClient
{
    private static final Logger log = LoggerFactory.getLogger(SenseVoiceAsrClient.class);

    private final InterviewTranscriptionProperties properties;

    private final ObjectMapper json = new ObjectMapper();

    public SenseVoiceAsrClient(InterviewTranscriptionProperties properties)
    {
        this.properties = properties;
    }

    /**
     * 转写一个录像或音频文件。
     *
     * @throws AsrException 服务不可用、文件过大、上游返回失败或响应无法解析
     */
    public AsrResult transcribe(File file) throws AsrException
    {
        if (file == null || !file.isFile())
        {
            throw new AsrException("RECORDING_MISSING");
        }
        long maxBytes = Math.max(1L, properties.getMaxFileMb()) * 1024L * 1024L;
        if (file.length() <= 0)
        {
            throw new AsrException("AUDIO_EMPTY");
        }
        if (file.length() > maxBytes)
        {
            throw new AsrException("AUDIO_TOO_LARGE");
        }

        String boundary = "----ruoyi-sensevoice-" + Long.toHexString(System.nanoTime());
        String language = properties.getLanguage() == null ? "" : properties.getLanguage().trim();
        byte[] preamble = preamble(boundary, file.getName(), language).getBytes(StandardCharsets.UTF_8);
        byte[] suffix = ("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8);
        long contentLength = preamble.length + file.length() + suffix.length;
        // 显式提供长度，避免部分反向代理/网关不接受 chunked multipart 上传。
        HttpRequest.BodyPublisher body = HttpRequest.BodyPublishers.fromPublisher(
                HttpRequest.BodyPublishers.ofInputStream(() -> input(preamble, file, suffix)), contentLength);

        HttpClient client = HttpClient.newBuilder()
                .version(HttpClient.Version.HTTP_1_1)
                .connectTimeout(Duration.ofSeconds(Math.max(1, properties.getConnectTimeoutSeconds())))
                .build();
        HttpRequest request = HttpRequest.newBuilder(URI.create(baseUrl() + "/asr"))
                .timeout(Duration.ofSeconds(Math.max(1, properties.getReadTimeoutSeconds())))
                .header("Content-Type", "multipart/form-data; boundary=" + boundary)
                .POST(body)
                .build();

        try
        {
            long started = System.currentTimeMillis();
            HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
            if (response.statusCode() < 200 || response.statusCode() >= 300)
            {
                log.warn("SenseVoice 转写失败，file={}，status={}，body={}", file.getName(), response.statusCode(),
                        response.body() == null ? "" : response.body().substring(0, Math.min(500, response.body().length())));
                throw new AsrException("ASR_HTTP_" + response.statusCode());
            }
            AsrResult result = parse(response.body());
            log.info("SenseVoice 转写完成，file={}，bytes={}，costMs={}，chars={}",
                    file.getName(), file.length(), System.currentTimeMillis() - started, result.getText().length());
            return result;
        }
        catch (AsrException error)
        {
            throw error;
        }
        catch (InterruptedException error)
        {
            Thread.currentThread().interrupt();
            throw new AsrException("ASR_INTERRUPTED");
        }
        catch (java.net.ConnectException error)
        {
            log.warn("SenseVoice 服务不可达，file={}", file.getName());
            throw new AsrException("ASR_UNAVAILABLE");
        }
        catch (java.io.IOException error)
        {
            log.warn("SenseVoice 转写异常，file={}，type={}，message={}", file.getName(),
                    error.getClass().getSimpleName(), error.getMessage());
            throw new AsrException("ASR_FAILED");
        }
    }

    private InputStream input(byte[] preamble, File file, byte[] suffix)
    {
        try
        {
            return new SequenceInputStream(new SequenceInputStream(
                    new ByteArrayInputStream(preamble), new FileInputStream(file)),
                    new ByteArrayInputStream(suffix));
        }
        catch (java.io.IOException error)
        {
            throw new IllegalStateException("ASR_FILE_OPEN_FAILED", error);
        }
    }

    private String preamble(String boundary, String fileName, String language)
    {
        StringBuilder builder = new StringBuilder();
        if (!language.isEmpty())
        {
            builder.append("--").append(boundary).append("\r\n")
                    .append("Content-Disposition: form-data; name=\"language\"\r\n\r\n")
                    .append(language).append("\r\n");
        }
        builder.append("--").append(boundary).append("\r\n")
                .append("Content-Disposition: form-data; name=\"file\"; filename=\"")
                .append(fileName.replace("\"", "_")).append("\"\r\n")
                .append("Content-Type: application/octet-stream\r\n\r\n");
        return builder.toString();
    }

    /**
     * 解析 SenseVoice 返回：{"ok":true,"text":"...","segments":[{"text":"..."}]}。
     */
    static AsrResult parse(String payload) throws AsrException
    {
        if (payload == null || payload.isBlank())
        {
            throw new AsrException("ASR_INVALID_RESPONSE");
        }
        try
        {
            JsonNode root = new ObjectMapper().readTree(payload);
            if (root == null || !root.isObject() || !root.path("ok").asBoolean(false))
            {
                throw new AsrException("ASR_UPSTREAM_FAILED");
            }
            String text = root.path("text").asText("").trim();
            List<String> segments = new ArrayList<>();
            JsonNode rawSegments = root.path("segments");
            if (rawSegments.isArray())
            {
                for (JsonNode segment : rawSegments)
                {
                    String value = segment.path("text").asText("").trim();
                    if (!value.isEmpty())
                    {
                        segments.add(value);
                    }
                }
            }
            if (text.isEmpty() && segments.isEmpty())
            {
                throw new AsrException("AUDIO_EMPTY");
            }
            return new AsrResult(text, Collections.unmodifiableList(segments));
        }
        catch (AsrException error)
        {
            throw error;
        }
        catch (Exception error)
        {
            throw new AsrException("ASR_INVALID_RESPONSE");
        }
    }

    private String baseUrl()
    {
        String value = properties.getBaseUrl() == null ? "" : properties.getBaseUrl().trim();
        while (value.endsWith("/"))
        {
            value = value.substring(0, value.length() - 1);
        }
        return value;
    }

    /** 转写结果。 */
    public static class AsrResult
    {
        private final String text;

        private final List<String> segments;

        public AsrResult(String text, List<String> segments)
        {
            this.text = text == null ? "" : text;
            this.segments = segments == null ? List.of() : segments;
        }

        public String getText()
        {
            return text;
        }

        public List<String> getSegments()
        {
            return segments;
        }
    }

    /** 带稳定错误码的转写异常，不携带上游敏感文本。 */
    public static class AsrException extends Exception
    {
        private final String code;

        public AsrException(String code)
        {
            super(code);
            this.code = code;
        }

        public String getCode()
        {
            return code;
        }
    }
}
