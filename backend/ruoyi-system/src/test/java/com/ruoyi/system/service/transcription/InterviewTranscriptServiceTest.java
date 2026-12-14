package com.ruoyi.system.service.transcription;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.ruoyi.common.config.RuoYiConfig;
import com.ruoyi.system.config.FileStorageProperties;
import com.ruoyi.system.config.InterviewTranscriptionProperties;
import com.ruoyi.system.config.RecordingStorageProperties;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.InterviewReportMapper;
import com.ruoyi.system.service.storage.RecordingStorageService;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrResult;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.support.StaticListableBeanFactory;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.TransactionStatus;
import software.amazon.awssdk.services.s3.S3Client;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class InterviewTranscriptServiceTest
{
    private final InterviewReportMapper reportMapper = mock(InterviewReportMapper.class);

    private final ConferenceMapper conferenceMapper = mock(ConferenceMapper.class);

    private final SenseVoiceAsrClient asrClient = mock(SenseVoiceAsrClient.class);

    private final PlatformTransactionManager transactionManager = mock(PlatformTransactionManager.class);

    private Path root;

    private InterviewTranscriptService service;

    @BeforeEach
    void setup() throws Exception
    {
        root = Files.createTempDirectory("transcript-test");
        Path recording = root.resolve("upload/recording/interview.mp4");
        Files.createDirectories(recording.getParent());
        Files.writeString(recording, "fake-mp4", StandardCharsets.UTF_8);
        new RuoYiConfig().setProfile(root.toString());

        InterviewTranscriptionProperties properties = new InterviewTranscriptionProperties();
        properties.setWaitRecordingSeconds(0);
        properties.setMinTextChars(1);
        TransactionStatus status = mock(TransactionStatus.class);
        when(transactionManager.getTransaction(any(TransactionDefinition.class))).thenReturn(status);
        RecordingStorageProperties recordingProperties = new RecordingStorageProperties();
        recordingProperties.setProvider(RecordingStorageProperties.Provider.LOCAL);
        RecordingStorageService storage = new RecordingStorageService(new FileStorageProperties(),
                recordingProperties,
                new StaticListableBeanFactory().getBeanProvider(S3Client.class));
        service = new InterviewTranscriptService(reportMapper, conferenceMapper, asrClient, properties,
                storage, transactionManager);

        Map<String, Object> record = new LinkedHashMap<>();
        record.put("status", 1);
        record.put("recUrl", "/profile/upload/recording/interview.mp4");
        when(reportMapper.selectLatestRecording(7L)).thenReturn(record);
        when(asrClient.transcribe(any())).thenReturn(new AsrResult("大家好。我是张伟，有三年前端经验。",
                List.of("大家好。", "我是张伟，有三年前端经验。")));
        when(conferenceMapper.selectNextDialogueOrder(7L)).thenReturn(3);
    }

    @AfterEach
    void cleanup() throws Exception
    {
        if (root != null && Files.exists(root))
        {
            Files.walk(root).sorted((a, b) -> b.compareTo(a)).forEach(path -> {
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
    void writesRecordingTranscriptWithStableSourceMarkers() throws Exception
    {
        int chars = service.transcribeSession(7L);

        assertTrue(chars > 0);
        verify(reportMapper).deleteAsrTranscript(7L);
        ArgumentCaptor<Map<String, Object>> captor = ArgumentCaptor.forClass(Map.class);
        verify(conferenceMapper, times(2)).insertDialogue(captor.capture());
        List<Map<String, Object>> rows = new ArrayList<>(captor.getAllValues());
        assertEquals(3, rows.get(0).get("order"));
        assertEquals(4, rows.get(1).get("order"));
        assertEquals(3, rows.get(0).get("role"));
        assertEquals("asr_recording", rows.get(0).get("intent"));
        assertEquals("/profile/upload/recording/interview.mp4", rows.get(0).get("audioUrl"));
        assertEquals("大家好。", rows.get(0).get("content"));
    }

    @Test
    void keepsLongInterviewSegmentsBeyondOldRowCap() throws Exception
    {
        List<String> segments = new ArrayList<>();
        for (int i = 0; i < 500; i++)
        {
            segments.add("第" + i + "段回答。");
        }
        when(asrClient.transcribe(any())).thenReturn(new AsrResult(String.join("", segments), segments));

        int chars = service.transcribeSession(7L);

        assertTrue(chars > 0);
        verify(conferenceMapper, times(500)).insertDialogue(anyMap());
    }
}
