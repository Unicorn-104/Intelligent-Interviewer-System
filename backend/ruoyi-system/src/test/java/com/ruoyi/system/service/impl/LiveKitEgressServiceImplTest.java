package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicReference;
import com.alibaba.fastjson2.JSON;
import com.alibaba.fastjson2.JSONObject;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

/** Egress 起录请求的 S3 输出字段协议夹具，不代表已连接真实 LiveKit Egress。 */
class LiveKitEgressServiceImplTest
{
    private HttpServer server;
    private final AtomicReference<String> requestBody = new AtomicReference<>();
    private LiveKitEgressServiceImpl service;

    @BeforeEach
    void setup() throws Exception
    {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/twirp/livekit.Egress/StartRoomCompositeEgress", exchange -> {
            requestBody.set(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            byte[] response = "{\"egress_id\":\"EG_TEST\"}".getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().set("Content-Type", "application/json");
            exchange.sendResponseHeaders(200, response.length);
            exchange.getResponseBody().write(response);
            exchange.close();
        });
        server.start();
        service = new LiveKitEgressServiceImpl();
        ReflectionTestUtils.setField(service, "apiKey", "test-key");
        ReflectionTestUtils.setField(service, "apiSecret", "test-secret");
        ReflectionTestUtils.setField(service, "egressUrl", "http://127.0.0.1:" + server.getAddress().getPort());
    }

    @AfterEach
    void close()
    {
        if (server != null)
        {
            server.stop(0);
        }
    }

    @Test
    void sendsObjectKeyAndS3UploadConfigWithoutLocalOutPath()
    {
        Map<String, Object> s3 = new LinkedHashMap<>();
        s3.put("access_key", "access");
        s3.put("secret", "secret");
        s3.put("region", "us-east-1");
        s3.put("endpoint", "http://minio:9000");
        s3.put("bucket", "recruit-files");
        s3.put("force_path_style", true);

        String egressId = service.startRoomRecording("INTERVIEW-180",
                "recordings/1/2026/12/14/REC-20261214-180-01.mp4", s3);

        assertEquals("EG_TEST", egressId);
        JSONObject body = JSON.parseObject(requestBody.get());
        assertEquals("INTERVIEW-180", body.getString("room_name"));
        JSONObject output = body.getJSONArray("file_outputs").getJSONObject(0);
        assertEquals("MP4", output.getString("file_type"));
        assertEquals("recordings/1/2026/12/14/REC-20261214-180-01.mp4", output.getString("filepath"));
        JSONObject sent = output.getJSONObject("s3");
        assertNotNull(sent);
        assertEquals("recruit-files", sent.getString("bucket"));
        assertEquals("http://minio:9000", sent.getString("endpoint"));
        assertEquals(true, sent.getBooleanValue("force_path_style"));
    }

    @Test
    void keepsLegacyLocalOutputWithoutS3Block()
    {
        service.startRoomRecording("INTERVIEW-180", "/out/2026/12/14/REC-20261214-180-01.mp4");

        JSONObject output = JSON.parseObject(requestBody.get()).getJSONArray("file_outputs").getJSONObject(0);
        assertEquals("/out/2026/12/14/REC-20261214-180-01.mp4", output.getString("filepath"));
        assertNull(output.get("s3"));
    }
}
