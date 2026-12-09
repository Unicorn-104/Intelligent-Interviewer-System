package com.ruoyi.system.service.transcription;

import java.io.File;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import com.ruoyi.common.config.RuoYiConfig;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.config.InterviewTranscriptionProperties;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.InterviewReportMapper;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrException;
import com.ruoyi.system.service.transcription.SenseVoiceAsrClient.AsrResult;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 面试录像转写：面试结束后把 LiveKit 录像交给 SenseVoice，写入 t_int_dialogue。
 *
 * <p>批量转写无法可靠区分说话人，因此逐字稿统一标记为候选人侧文本，
 * 并通过 dlg_intent=asr_recording 标记来源；报告 Prompt 会提示按问答关系识别候选人陈述。</p>
 *
 * @author ruoyi
 */
@Service
public class InterviewTranscriptService
{
    private static final Logger log = LoggerFactory.getLogger(InterviewTranscriptService.class);

    /** 录像文件必须位于录制目录内，避免 recUrl 被篡改后读取任意文件。 */
    private static final String RECORDING_RELATIVE_ROOT = "upload/recording";

    /**
     * 单场逐字稿最大行数。45 分钟面试的 VAD 分段通常在 300-600 条，
     * 留到 2000 条避免长面试被截断；真正的上限由报告分段与模型上下文控制。
     */
    private static final int MAX_TRANSCRIPT_ROWS = 2000;

    private static final int MAX_ROW_CHARS = 800;

    private final InterviewReportMapper reportMapper;

    private final ConferenceMapper conferenceMapper;

    private final SenseVoiceAsrClient asrClient;

    private final InterviewTranscriptionProperties properties;

    private final TransactionTemplate transaction;

    public InterviewTranscriptService(InterviewReportMapper reportMapper, ConferenceMapper conferenceMapper,
            SenseVoiceAsrClient asrClient, InterviewTranscriptionProperties properties,
            PlatformTransactionManager transactionManager)
    {
        this.reportMapper = reportMapper;
        this.conferenceMapper = conferenceMapper;
        this.asrClient = asrClient;
        this.properties = properties;
        this.transaction = new TransactionTemplate(transactionManager);
    }

    public boolean isEnabled()
    {
        return properties.isEnabled();
    }

    /**
     * 转写指定场次的最新录像并写入逐字稿。
     *
     * @return 写入的有效字符数
     * @throws AsrException 录制未就绪、音频为空或识别服务失败
     */
    public int transcribeSession(Long sessionId) throws AsrException
    {
        if (!properties.isEnabled())
        {
            throw new AsrException("ASR_DISABLED");
        }
        RecordingFile recording = waitForRecording(sessionId);
        AsrResult result = asrClient.transcribe(recording.file);
        List<String> rows = buildRows(result);
        int chars = rows.stream().mapToInt(String::length).sum();
        if (chars < Math.max(1, properties.getMinTextChars()))
        {
            throw new AsrException("AUDIO_EMPTY");
        }

        transaction.executeWithoutResult(status -> {
            // 与实时字幕写入共用场次锁，避免序号冲突
            conferenceMapper.lockSessionForUpdate(sessionId);
            reportMapper.deleteAsrTranscript(sessionId);
            int order = conferenceMapper.selectNextDialogueOrder(sessionId);
            for (String content : rows)
            {
                Map<String, Object> params = new HashMap<>();
                params.put("sessionId", sessionId);
                params.put("order", order++);
                params.put("role", 3);
                params.put("type", 1);
                params.put("content", content);
                params.put("intent", "asr_recording");
                params.put("audioUrl", recording.recUrl);
                conferenceMapper.insertDialogue(params);
            }
        });
        log.info("面试录像转写写入完成，sessionId={}，rows={}，chars={}", sessionId, rows.size(), chars);
        return chars;
    }

    /**
     * 等待 LiveKit Egress 完成落库；录制状态为 1 才认为文件可读。
     */
    private RecordingFile waitForRecording(Long sessionId) throws AsrException
    {
        long deadline = System.currentTimeMillis() + Math.max(0, properties.getWaitRecordingSeconds()) * 1000L;
        long poll = Math.max(1, properties.getPollSeconds()) * 1000L;
        while (true)
        {
            Map<String, Object> recording = reportMapper.selectLatestRecording(sessionId);
            if (recording != null)
            {
                int status = asInt(recording.get("status"));
                if (status == 2)
                {
                    throw new AsrException("RECORDING_FAILED");
                }
                if (status == 1 && recording.get("recUrl") != null
                        && !String.valueOf(recording.get("recUrl")).isBlank())
                {
                    String recUrl = String.valueOf(recording.get("recUrl"));
                    try
                    {
                        // rcd_status=1 可能先于 Egress 写完文件落库，文件不存在时继续等待
                        File file = resolveRecordingFile(recUrl);
                        return new RecordingFile(file, recUrl);
                    }
                    catch (AsrException error)
                    {
                        if (!"RECORDING_MISSING".equals(error.getCode()))
                        {
                            throw error;
                        }
                    }
                }
            }
            if (System.currentTimeMillis() >= deadline)
            {
                throw new AsrException("RECORDING_NOT_READY");
            }
            try
            {
                Thread.sleep(poll);
            }
            catch (InterruptedException error)
            {
                Thread.currentThread().interrupt();
                throw new AsrException("ASR_INTERRUPTED");
            }
        }
    }

    private File resolveRecordingFile(String recUrl) throws AsrException
    {
        String prefix = Constants.RESOURCE_PREFIX + "/";
        if (recUrl == null || !recUrl.startsWith(prefix + RECORDING_RELATIVE_ROOT + "/"))
        {
            throw new AsrException("RECORDING_INVALID");
        }
        File profile = new File(RuoYiConfig.getProfile());
        File file = new File(profile, recUrl.substring(prefix.length()));
        try
        {
            File root = new File(profile, RECORDING_RELATIVE_ROOT);
            if (!file.getCanonicalPath().startsWith(root.getCanonicalPath() + File.separator))
            {
                throw new AsrException("RECORDING_INVALID");
            }
            if (!file.isFile() || file.length() <= 0)
            {
                throw new AsrException("RECORDING_MISSING");
            }
            return file;
        }
        catch (java.io.IOException error)
        {
            throw new AsrException("RECORDING_MISSING");
        }
    }

    /** 优先按 SenseVoice 的 VAD 分段写入，过长段落再按句末标点拆开。 */
    private List<String> buildRows(AsrResult result)
    {
        List<String> source = result.getSegments().isEmpty()
                ? List.of(result.getText()) : result.getSegments();
        List<String> rows = new ArrayList<>();
        for (String segment : source)
        {
            if (segment == null)
            {
                continue;
            }
            String value = segment.replaceAll("\\s+", " ").trim();
            if (value.isEmpty())
            {
                continue;
            }
            for (String piece : splitSentences(value))
            {
                String text = piece.trim();
                if (text.length() >= 2)
                {
                    rows.add(text);
                    if (rows.size() >= MAX_TRANSCRIPT_ROWS)
                    {
                        return rows;
                    }
                }
            }
        }
        if (rows.isEmpty() && !result.getText().isBlank())
        {
            rows.add(result.getText().trim());
        }
        return rows;
    }

    private List<String> splitSentences(String value)
    {
        List<String> result = new ArrayList<>();
        if (value.length() <= MAX_ROW_CHARS)
        {
            result.add(value);
            return result;
        }
        StringBuilder current = new StringBuilder();
        for (int i = 0; i < value.length(); i++)
        {
            char ch = value.charAt(i);
            current.append(ch);
            boolean sentenceEnd = ch == '。' || ch == '！' || ch == '？' || ch == '!' || ch == '?'
                    || ch == '.' || ch == ';' || ch == '；';
            if ((sentenceEnd && current.length() >= 40) || current.length() >= MAX_ROW_CHARS)
            {
                result.add(current.toString());
                current.setLength(0);
            }
        }
        if (current.length() > 0)
        {
            result.add(current.toString());
        }
        return result;
    }

    private static int asInt(Object value)
    {
        if (value == null)
        {
            return 0;
        }
        try
        {
            return Integer.parseInt(String.valueOf(value));
        }
        catch (Exception error)
        {
            return 0;
        }
    }

    private record RecordingFile(File file, String recUrl)
    {
    }
}
