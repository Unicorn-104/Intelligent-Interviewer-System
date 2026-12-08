package com.ruoyi.system.service.transcription;

import java.io.File;
import java.io.InputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.concurrent.atomic.AtomicReference;
import com.ruoyi.system.config.InterviewTranscriptionProperties;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrException;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrResult;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.*;

/**
 * SenseVoice 客户端只做 HTTP multipart 与响应解析测试，不依赖真实识别服务。
 */
class SenseVoiceAsrClientTest
{
    private HttpServer server;

    private final AtomicReference<String> received = new AtomicReference<>();

    private Path tempDir;

    @BeforeEach
    void setup() throws Exception
    {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/asr", this::handle);
        server.start();
        tempDir = Files.createTempDirectory("sensevoice-test");
    }

    @AfterEach
    void cleanup() throws Exception
    {
        server.stop(0);
        if (tempDir != null && Files.exists(tempDir))
        {
            Files.walk(tempDir).sorted((a, b) -> b.compareTo(a)).forEach(path -> {
                try
                {
                    Files.deleteIfExists(path);
                }
                catch (Exception ignored)
                {
                }
            });
        }
    }

    @Test
    void uploadsMultipartAndParsesSegments() throws Exception
    {
        File file = tempDir.resolve("interview.mp4").toFile();
        Files.write(file.toPath(), "fake-mp4-bytes".getBytes(StandardCharsets.UTF_8));

        InterviewTranscriptionProperties properties = new InterviewTranscriptionProperties();
        properties.setBaseUrl("http://127.0.0.1:" + server.getAddress().getPort());
        properties.setLanguage("auto");
        SenseVoiceAsrClient client = new SenseVoiceAsrClient(properties);

        AsrResult result = client.transcribe(file);

        assertEquals("大家好，我是张伟。", result.getText());
        assertEquals(2, result.getSegments().size());
        assertTrue(received.get().contains("name=\"file\""));
        assertTrue(received.get().contains("interview.mp4"));
        assertTrue(received.get().contains("fake-mp4-bytes"));
    }

    @Test
    void rejectsEmptyAndInvalidResponses()
    {
        AsrException empty = assertThrows(AsrException.class,
                () -> SenseVoiceAsrClient.parse("{\"ok\":true,\"text\":\"\",\"segments\":[]}"));
        assertEquals("AUDIO_EMPTY", empty.getCode());

        AsrException invalid = assertThrows(AsrException.class,
                () -> SenseVoiceAsrClient.parse("not-json"));
        assertEquals("ASR_INVALID_RESPONSE", invalid.getCode());

        AsrException upstream = assertThrows(AsrException.class,
                () -> SenseVoiceAsrClient.parse("{\"ok\":false,\"error\":\"boom\"}"));
        assertEquals("ASR_UPSTREAM_FAILED", upstream.getCode());
    }

    private void handle(HttpExchange exchange) throws java.io.IOException
    {
        try (InputStream input = exchange.getRequestBody())
        {
            received.set(new String(input.readAllBytes(), StandardCharsets.UTF_8));
        }
        byte[] body = "{\"ok\":true,\"text\":\"大家好，我是张伟。\",\"segments\":[{\"text\":\"大家好，\"},{\"text\":\"我是张伟。\"}]}"
                .getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Content-Type", "application/json; charset=utf-8");
        exchange.sendResponseHeaders(200, body.length);
        exchange.getResponseBody().write(body);
        exchange.close();
    }
}
