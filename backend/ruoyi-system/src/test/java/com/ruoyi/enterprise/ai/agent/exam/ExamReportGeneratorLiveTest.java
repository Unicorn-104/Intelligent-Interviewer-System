package com.ruoyi.enterprise.ai.agent.exam;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.mockito.ArgumentCaptor;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.enterprise.ai.agent.client.EnterpriseAgentModelClient;
import com.ruoyi.enterprise.mapper.ExamGradeMapper;
import com.ruoyi.system.domain.ModelProvider;
import com.ruoyi.system.service.IModelProviderService;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.*;

/**
 * 真实模型联调：合成一份笔试数据，验证完整 Prompt→模型→JSON 解析→固定系统分数链路。
 * 默认不运行；设置 EXAM_LIVE_API_KEY 后执行。
 */
class ExamReportGeneratorLiveTest
{
    @Test
    @EnabledIfEnvironmentVariable(named = "EXAM_LIVE_API_KEY", matches = ".+")
    void generatesReportWithRealModelAndKeepsSystemScore() throws Exception
    {
        ExamReportProperties properties = new ExamReportProperties();
        properties.setCallTimeoutSeconds(120);
        properties.setMaxTokens(2500);

        ExamGradeMapper mapper = mock(ExamGradeMapper.class);
        when(mapper.claimExamAiReport(anyLong(), anyInt())).thenReturn(1);
        when(mapper.selectExamReportSource(anyLong())).thenReturn(source());
        when(mapper.selectExamReportQuestions(anyLong())).thenReturn(answers());
        when(mapper.markExamAiSuccess(anyLong(), anyString())).thenReturn(1);

        IModelProviderService providers = mock(IModelProviderService.class);
        when(providers.selectModelProviderList(any())).thenReturn(List.of(provider()));

        ExamReportGenerator generator = new ExamReportGenerator(properties);
        ReflectionTestUtils.setField(generator, "gradeMapper", mapper);
        ReflectionTestUtils.setField(generator, "model", new EnterpriseAgentModelClient(providers));

        generator.generate(1L);

        ArgumentCaptor<String> report = ArgumentCaptor.forClass(String.class);
        verify(mapper).markExamAiSuccess(eq(1L), report.capture());
        verify(mapper, never()).markExamAiFailed(anyLong(), anyString());
        assertTrue(report.getValue().contains("\"score\":35.0"), report.getValue());
        assertTrue(report.getValue().contains("\"paperTotalScore\":51.0"), report.getValue());
        assertTrue(report.getValue().contains("\"summary\""), report.getValue());
        assertFalse(report.getValue().isBlank());
    }

    private Map<String, Object> source()
    {
        Map<String, Object> source = new LinkedHashMap<>();
        source.put("recordId", 1);
        source.put("status", 4);
        source.put("passStatus", 0);
        source.put("totalScore", 35.0);
        source.put("objectiveScore", 10.0);
        source.put("subjectiveScore", 25.0);
        source.put("paperTotalScore", 51.0);
        source.put("passThreshold", 35.7);
        source.put("candidateName", "合成考生");
        source.put("positionTitle", "高级Java开发工程师");
        source.put("positionJd", "负责 Java 服务端开发，要求熟悉 Spring、JVM、测试设计。");
        source.put("paperName", "Java 基础卷");
        source.put("submitAt", "2026-12-08 18:00:00");
        return source;
    }

    private List<Map<String, Object>> answers()
    {
        return List.of(
                answer(30, 1, "单选题", "HTTP 状态码 404 表示？",
                        "[\"A. 服务器错误\",\"B. 资源不存在\"]", "HTTP", "B", "B",
                        10.0, 10.0, 1),
                answer(29, 4, "简答题", "简述搭建 UI 自动化测试框架的基本思路。", "[]",
                        "测试框架", "使用 PageObject 分层，接入 CI。",
                        "选型、分层、数据驱动、报告、CI/CD。", 15.0, 10.0, 0),
                answer(27, 4, "简答题", "针对一个登录功能，你会如何设计测试用例？", "[]",
                        "测试设计", "测试正确密码和错误密码。",
                        "功能、边界、异常、兼容、安全、性能。", 25.0, 15.0, 0));
    }

    private Map<String, Object> answer(long id, int type, String typeName, String content,
            String options, String skillTag, String text, String standard, double maxScore,
            double score, int correct)
    {
        Map<String, Object> item = new LinkedHashMap<>();
        item.put("questionId", id);
        item.put("type", type);
        item.put("typeName", typeName);
        item.put("content", content);
        item.put("optionsJson", options);
        item.put("skillTag", skillTag);
        item.put("answer", text);
        item.put("standardAnswer", standard);
        item.put("maxScore", maxScore);
        item.put("score", score);
        item.put("isCorrect", correct);
        return item;
    }

    private ModelProvider provider()
    {
        ModelProvider provider = new ModelProvider();
        provider.setMppId(1L);
        provider.setMppName("DeepSeek");
        provider.setMppApiUrl(System.getenv().getOrDefault("EXAM_LIVE_API_URL",
                "https://api.deepseek.com/v1/chat/completions"));
        provider.setMppApiKey(System.getenv("EXAM_LIVE_API_KEY"));
        provider.setMppModelName(System.getenv().getOrDefault("EXAM_LIVE_MODEL", "deepseek-chat"));
        provider.setMppStatus(1);
        provider.setMppParamsJson("{\"scene\":\"exam\"}");
        return provider;
    }
}
