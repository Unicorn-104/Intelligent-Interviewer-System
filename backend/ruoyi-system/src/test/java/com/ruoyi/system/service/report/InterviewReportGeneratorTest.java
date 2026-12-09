package com.ruoyi.system.service.report;

import java.util.Map;
import com.ruoyi.system.config.InterviewReportProperties;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import static org.junit.jupiter.api.Assertions.*;

/**
 * 报告解析：模型语义维度键必须落为前端统一使用的 1-5 数字键。
 */
class InterviewReportGeneratorTest
{
    @Test
    void normalizesSemanticDimensionKeysAndComputesAverage()
    {
        InterviewReportProperties properties = new InterviewReportProperties();
        InterviewReportGenerator generator = new InterviewReportGenerator(properties);
        String candidateText = "我负责过招聘系统前端开发。我使用 Vue 和 React 完成过多个项目。";
        String content = """
                {"dimensions":{
                "professional":{"score":84,"evidence":["我负责过招聘系统前端开发"]},
                "communication":{"score":78,"evidence":["我使用 Vue 和 React 完成过多个项目"]},
                "problemSolving":{"score":72,"evidence":["我负责过招聘系统前端开发"]},
                "cultureFit":{"score":80,"evidence":["我使用 Vue 和 React 完成过多个项目"]},
                "potential":{"score":76,"evidence":["我负责过招聘系统前端开发"]}},
                "summary":"候选人具备前端项目经验，表达清晰。","advantages":["有真实项目经验"],
                "risks":["深度需要继续验证"],"gaps":["缺少大型团队经验"],"recommendation":"建议进入下一轮。"}
                """;

        @SuppressWarnings("unchecked")
        Map<String, Object> parsed = ReflectionTestUtils.invokeMethod(generator, "parse", content, candidateText);

        assertNotNull(parsed);
        String dims = String.valueOf(parsed.get("dimensionScores"));
        assertTrue(dims.contains("\"1\""));
        assertTrue(dims.contains("\"5\""));
        assertFalse(dims.contains("professional"));
        assertEquals(78.0, (Double) parsed.get("overallScore"), 0.01);
    }

    @Test
    void omitsRoleLabelsForRecordingTranscriptWithoutDiarization()
    {
        InterviewReportProperties properties = new InterviewReportProperties();
        InterviewReportGenerator generator = new InterviewReportGenerator(properties);
        java.util.List<java.util.Map<String, Object>> rows = java.util.List.of(
                java.util.Map.of("role", 1, "intent", "asr_recording", "content", "请介绍你的项目经历。"),
                java.util.Map.of("role", 3, "intent", "asr_recording", "content", "我负责过招聘系统的前端开发。"));

        String text = ReflectionTestUtils.invokeMethod(generator, "maskAndJoinTranscript", rows, true);

        assertNotNull(text);
        assertFalse(text.contains("[面试官]"));
        assertFalse(text.contains("[候选人]"));
        assertTrue(text.contains("请介绍你的项目经历。"));
        assertTrue(text.contains("我负责过招聘系统的前端开发。"));
    }
}
