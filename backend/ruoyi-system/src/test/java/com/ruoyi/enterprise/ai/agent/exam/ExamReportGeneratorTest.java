package com.ruoyi.enterprise.ai.agent.exam;

import java.util.List;
import java.util.Map;
import java.util.stream.IntStream;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.enterprise.mapper.ExamGradeMapper;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

/**
 * 笔试报告解析：总分必须取系统判分，模型返回的总分与未知题目点评必须被丢弃。
 */
class ExamReportGeneratorTest
{
    private ExamReportGenerator generator()
    {
        return new ExamReportGenerator(new ExamReportProperties());
    }

    @Test
    void keepsSystemScoreAndDropsUnknownQuestionComments() throws Exception
    {
        Map<String, Object> source = Map.of(
                "totalScore", 78.0,
                "paperTotalScore", 100.0,
                "passThreshold", 60.0,
                "passStatus", 1);
        List<Map<String, Object>> answers = List.of(
                Map.of("questionId", 11, "skillTag", "Java基础"),
                Map.of("questionId", 12, "skillTag", "Spring"));
        String content = """
                {"score":99,"summary":"考生基础题掌握较稳，但 Spring 事务部分存在明显缺口。",
                "strengths":["Java 基础题全部答对"],"weaknesses":["Spring 事务边界不清"],
                "suggestions":["复习事务传播行为"],"recommendation":"建议进入下一轮并重点追问事务场景。",
                "questionComments":[{"questionId":11,"comment":"基础概念掌握正确。"},
                {"questionId":12,"comment":"未能说明事务传播行为。"},
                {"questionId":999,"comment":"不存在的题目"}]}
                """;

        Map<String, Object> report = generator().parse(content, source, answers);

        assertEquals(78.0, (Double) report.get("score"), 0.01);
        assertEquals(78.0, (Double) report.get("scoreRate"), 0.01);
        assertEquals(1, report.get("passStatus"));
        assertEquals("考生基础题掌握较稳，但 Spring 事务部分存在明显缺口。", report.get("summary"));
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> comments = (List<Map<String, Object>>) report.get("questionComments");
        assertEquals(2, comments.size());
        assertEquals(1, comments.get(0).get("questionNo"));
        assertEquals("Java基础", comments.get(0).get("skillTag"));
    }

    @Test
    void asyncClaimsStatusBeforeReturning()
    {
        ExamGradeMapper mapper = mock(ExamGradeMapper.class);
        when(mapper.claimExamAiReport(9L, 10)).thenReturn(1);
        ExamReportGenerator generator = generator();
        ReflectionTestUtils.setField(generator, "gradeMapper", mapper);

        generator.generateAsync(9L);

        // 抢占必须发生在调用线程，接口才能立即返回 aiStatus=1 供前端轮询。
        verify(mapper).claimExamAiReport(9L, 10);
        generator.shutdown();
    }

    @Test
    void truncatesOversizedPapersByPayloadBudget() throws Exception
    {
        ExamReportProperties properties = new ExamReportProperties();
        properties.setMaxPayloadChars(10000);
        ExamReportGenerator generator = new ExamReportGenerator(properties);
        Map<String, Object> source = Map.of("paperName", "大体量试卷", "totalScore", 60.0,
                "paperTotalScore", 100.0, "passThreshold", 60.0, "passStatus", 1);
        List<Map<String, Object>> answers = IntStream.range(0, 50)
                .mapToObj(index -> Map.<String, Object>of(
                        "questionId", index + 1,
                        "content", "题目内容".repeat(300),
                        "answer", "考生作答".repeat(400),
                        "standardAnswer", "参考答案".repeat(100)))
                .toList();

        String payload = ReflectionTestUtils.invokeMethod(generator, "buildPayload", source, answers);
        JsonNode json = new ObjectMapper().readTree(payload);

        int included = json.path("questions").size();
        assertTrue(included > 0);
        assertTrue(included < answers.size());
        assertEquals(included, json.path("paper").path("includedQuestions").asInt());
    }

    @Test
    void rejectsReportWithoutSummary() 
    {
        Map<String, Object> source = Map.of("totalScore", 50.0, "paperTotalScore", 100.0,
                "passThreshold", 60.0, "passStatus", 0);
        List<Map<String, Object>> answers = List.of(Map.of("questionId", 1));
        String content = """
                {"summary":"","recommendation":"建议复习基础。","questionComments":[]}
                """;

        assertThrows(RuntimeException.class, () -> generator().parse(content, source, answers));
    }
}
