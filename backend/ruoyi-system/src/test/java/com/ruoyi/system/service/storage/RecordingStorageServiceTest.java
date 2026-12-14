package com.ruoyi.system.service.storage;

import java.io.InputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.support.StaticListableBeanFactory;
import com.ruoyi.system.config.FileStorageProperties;
import com.ruoyi.system.config.RecordingStorageProperties;
import com.ruoyi.system.config.S3StorageConfiguration;
import software.amazon.awssdk.services.s3.S3Client;
import static org.junit.jupiter.api.Assertions.*;

/** MinIO/S3 录制读写路径的本地协议夹具，不代表已连接真实 MinIO。 */
class RecordingStorageServiceTest
{
    private final Map<String, byte[]> objects = new ConcurrentHashMap<>();
    private HttpServer server;
    private S3Client client;
    private FileStorageProperties properties;
    private RecordingStorageProperties recordingProperties;
    private RecordingStorageService storage;

    @BeforeEach
    void setup() throws Exception
    {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", this::handle);
        server.start();
        properties = new FileStorageProperties();
        properties.setProvider(FileStorageProperties.Provider.S3);
        properties.getS3().setEndpoint("http://127.0.0.1:" + server.getAddress().getPort());
        properties.getS3().setAccessKey("synthetic-access");
        properties.getS3().setSecretKey("synthetic-secret");
        recordingProperties = new RecordingStorageProperties();
        recordingProperties.setProvider(RecordingStorageProperties.Provider.S3);
        client = new S3StorageConfiguration().fileStorageS3Client(properties);
        storage = new RecordingStorageService(properties, recordingProperties,
                new StaticListableBeanFactory(Map.of("s3", client)).getBeanProvider(S3Client.class));
    }

    @AfterEach
    void close()
    {
        if (client != null)
        {
            client.close();
        }
        if (server != null)
        {
            server.stop(0);
        }
    }

    @Test
    void createsS3TargetAndReadsRangeAndMaterializesTempFile() throws Exception
    {
        RecordingStorageService.Target target = storage.createTarget(1L, "2026/12/14",
                "REC-20261214-180-01.mp4");
        assertEquals("s3", target.storage());
        assertEquals("recordings/1/2026/12/14/REC-20261214-180-01.mp4", target.objectKey());
        assertEquals("s3:recruit-files/" + target.objectKey(), target.reference());
        assertEquals(target.objectKey(), target.egressPath());
        assertEquals("http://127.0.0.1:" + server.getAddress().getPort(),
                target.egressS3().get("endpoint"));
        assertEquals(Boolean.TRUE, target.egressS3().get("force_path_style"));

        byte[] bytes = "0123456789".getBytes(StandardCharsets.UTF_8);
        objects.put("/recruit-files/" + target.objectKey(), bytes);
        assertEquals(10L, storage.length(target.reference()));

        try (InputStream input = storage.open(target.reference()).open(2, 5))
        {
            assertArrayEquals("2345".getBytes(StandardCharsets.UTF_8), input.readAllBytes());
        }

        var temp = storage.materialize(target.reference());
        try
        {
            assertArrayEquals(bytes, Files.readAllBytes(temp.toPath()));
        }
        finally
        {
            Files.deleteIfExists(temp.toPath());
        }
    }

    @Test
    void acceptsLongerSessionAndSequenceNumbers()
    {
        RecordingStorageService.Target target = storage.createTarget(1L, "2026/12/14",
                "REC-20261214-1080-101.mp4");
        assertEquals("s3:recruit-files/" + target.objectKey(), target.reference());
        assertTrue(storage.isS3Reference(target.reference()));
    }

    @Test
    void defaultsToS3()
    {
        assertEquals(RecordingStorageProperties.Provider.S3,
                new RecordingStorageProperties().getProvider());
    }

    @Test
    void localTargetKeepsLegacyPathWhenExplicitlyConfigured()
    {
        // 只有显式改回 local 时才写 /out；默认必须走 S3，避免服务器重启丢录像
        properties.setProvider(FileStorageProperties.Provider.S3);
        RecordingStorageProperties localRecording = new RecordingStorageProperties();
        localRecording.setProvider(RecordingStorageProperties.Provider.LOCAL);
        RecordingStorageService local = new RecordingStorageService(properties, localRecording,
                new StaticListableBeanFactory().getBeanProvider(S3Client.class));
        RecordingStorageService.Target target = local.createTarget(1L, "2026/12/14",
                "REC-20261214-180-01.mp4");
        assertEquals("local", target.storage());
        assertEquals("/profile/upload/recording/2026/12/14/REC-20261214-180-01.mp4", target.reference());
        assertEquals("/out/2026/12/14/REC-20261214-180-01.mp4", target.egressPath());
        assertNull(target.egressS3());
        assertNull(local.egressS3());
        assertFalse(local.s3Enabled());
    }

    @Test
    void rejectsS3RecordingWithoutBusinessS3Configuration()
    {
        properties.setProvider(FileStorageProperties.Provider.LOCAL);
        RecordingStorageProperties s3Recording = new RecordingStorageProperties();
        s3Recording.setProvider(RecordingStorageProperties.Provider.S3);
        RecordingStorageService invalid = new RecordingStorageService(properties, s3Recording,
                new StaticListableBeanFactory().getBeanProvider(S3Client.class));
        assertThrows(com.ruoyi.common.exception.ServiceException.class,
                () -> invalid.createTarget(1L, "2026/12/14", "REC-20261214-180-01.mp4"));
    }

    @Test
    void rejectsReferencesOutsideRecordingNamespace()
    {
        assertFalse(storage.isS3Reference("s3:recruit-files/avatars/1/2026/12/14/a.png"));
        assertFalse(storage.isS3Reference("s3:other-bucket/recordings/1/2026/12/14/REC-20261214-180-01.mp4"));
        assertThrows(com.ruoyi.common.exception.ServiceException.class,
                () -> storage.length("s3:recruit-files/../outside.mp4"));
    }

    private void handle(HttpExchange exchange) throws java.io.IOException
    {
        String path = exchange.getRequestURI().getPath();
        byte[] object = objects.get(path);
        if (object == null)
        {
            exchange.sendResponseHeaders(404, -1);
            exchange.close();
            return;
        }
        if ("HEAD".equals(exchange.getRequestMethod()))
        {
            exchange.getResponseHeaders().set("Content-Type", "video/mp4");
            exchange.getResponseHeaders().set("Content-Length", String.valueOf(object.length));
            exchange.sendResponseHeaders(200, -1);
            exchange.close();
            return;
        }
        if (!"GET".equals(exchange.getRequestMethod()))
        {
            exchange.sendResponseHeaders(405, -1);
            exchange.close();
            return;
        }
        int start = 0;
        int end = object.length - 1;
        String range = exchange.getRequestHeaders().getFirst("Range");
        if (range != null && range.startsWith("bytes="))
        {
            String[] parts = range.substring(6).split("-", 2);
            start = Integer.parseInt(parts[0]);
            end = Integer.parseInt(parts[1]);
        }
        int length = end - start + 1;
        exchange.getResponseHeaders().set("Content-Type", "video/mp4");
        exchange.getResponseHeaders().set("Accept-Ranges", "bytes");
        exchange.getResponseHeaders().set("Content-Length", String.valueOf(length));
        if (range != null)
        {
            exchange.getResponseHeaders().set("Content-Range",
                    "bytes " + start + "-" + end + "/" + object.length);
        }
        exchange.sendResponseHeaders(range != null ? 206 : 200, length);
        exchange.getResponseBody().write(object, start, length);
        exchange.close();
    }
}
