package com.ruoyi.system.service.report;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.ruoyi.system.config.InterviewReportProperties;
import com.ruoyi.system.domain.ModelProvider;
import com.ruoyi.system.mapper.InterviewReportMapper;
import com.ruoyi.system.service.IModelProviderService;
import com.ruoyi.system.service.app.ai.AgentModelClient;
import com.ruoyi.system.service.transcription.InterviewTranscriptService;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.TransactionStatus;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

/**
 * 真实模型联调：用环境变量中的模型配置跑完整报告生成，验证 Prompt -> 模型 JSON -> 证据回查 -> 落库参数。
 *
 * <p>默认跳过；本地联调时设置 REPORT_LIVE_API_KEY，可选 REPORT_LIVE_API_URL、REPORT_LIVE_MODEL。
 * 不写数据库，只捕获 insertEvaluation 参数。</p>
 */
@EnabledIfEnvironmentVariable(named = "REPORT_LIVE_API_KEY", matches = ".+")
class InterviewReportGeneratorLiveTest
{
    @Test
    void generatesRealScoredReportFromTranscript() throws Exception
    {
        ModelProvider provider = new ModelProvider();
        provider.setMppApiUrl(System.getenv().getOrDefault("REPORT_LIVE_API_URL",
                "https://api.deepseek.com/v1/chat/completions"));
        provider.setMppModelName(System.getenv().getOrDefault("REPORT_LIVE_MODEL", "deepseek-chat"));
        provider.setMppApiKey(System.getenv("REPORT_LIVE_API_KEY"));
        provider.setMppStatus(1);
        IModelProviderService providers = mock(IModelProviderService.class);
        when(providers.selectModelProviderList(any())).thenReturn(List.of(provider));

        InterviewReportProperties properties = new InterviewReportProperties();
        properties.setMaxTokens(4000);
        properties.setCallTimeoutSeconds(120);
        properties.setMinTranscriptChars(50);
        InterviewReportGenerator generator = new InterviewReportGenerator(properties);
        InterviewReportMapper mapper = mock(InterviewReportMapper.class);
        InterviewTranscriptService transcriptService = mock(InterviewTranscriptService.class);
        when(transcriptService.isEnabled()).thenReturn(false);
        PlatformTransactionManager transactionManager = mock(PlatformTransactionManager.class);
        TransactionStatus status = mock(TransactionStatus.class);
        when(transactionManager.getTransaction(any(TransactionDefinition.class))).thenReturn(status);
        ReflectionTestUtils.setField(generator, "reportMapper", mapper);
        ReflectionTestUtils.setField(generator, "properties", properties);
        ReflectionTestUtils.setField(generator, "model", new AgentModelClient(providers));
        ReflectionTestUtils.setField(generator, "transcriptService", transcriptService);
        ReflectionTestUtils.setField(generator, "transactionManager", transactionManager);

        Long sessionId = 99L;
        when(mapper.claimReport(eq(sessionId), anyInt())).thenReturn(1);
        when(mapper.selectCandidateReport(sessionId)).thenReturn(null);
        when(mapper.selectReportSource(sessionId)).thenReturn(source(sessionId));
        when(mapper.selectQuestions(sessionId)).thenReturn(List.of());
        when(mapper.selectTranscript(sessionId)).thenReturn(transcript());

        generator.generate(sessionId);

        verify(mapper).markReportSuccess(sessionId);
        @SuppressWarnings("unchecked")
        org.mockito.ArgumentCaptor<Map<String, Object>> captor =
                org.mockito.ArgumentCaptor.forClass(Map.class);
        verify(mapper).insertEvaluation(captor.capture());
        Map<String, Object> row = captor.getValue();
        double overall = ((Number) row.get("overallScore")).doubleValue();
        assertTrue(overall >= 0 && overall <= 100, "综合分应在 0-100：" + overall);
        assertNotNull(row.get("summary"));
        assertTrue(String.valueOf(row.get("summary")).length() >= 20);
        assertNotNull(row.get("dimensionScores"));
        assertTrue(String.valueOf(row.get("dimensionScores")).contains("\"1\""));
    }

    private Map<String, Object> source(Long sessionId)
    {
        Map<String, Object> source = new LinkedHashMap<>();
        source.put("sessionId", sessionId);
        source.put("status", 2);
        source.put("positionTitle", "前端开发工程师");
        source.put("positionJd", "熟悉 JavaScript、TypeScript、React，具备性能优化与工程化经验。");
        return source;
    }

    private List<Map<String, Object>> transcript()
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        rows.add(row(1, "请先做一个自我介绍，并说说你最近做过的项目。"));
        rows.add(row(3, "我有三年 Web 前端开发经验，最近一年负责一个招聘管理系统的企业端。"
                + "我主要使用 React、TypeScript 和 Vite，负责岗位发布、候选人筛选和面试日程等模块。"
                + "这个项目让我熟悉了复杂表单、权限路由和前后端联调。"));
        rows.add(row(1, "你在项目里做过哪些性能优化？"));
        rows.add(row(3, "我做过首屏懒加载和路由分包，把首页首屏时间从三秒降到一点八秒。"
                + "我还用 React Profiler 定位重复渲染，给列表加了虚拟滚动，长列表滚动明显更流畅。"));
        rows.add(row(1, "遇到和产品经理意见不一致时你怎么处理？"));
        rows.add(row(3, "我会先把双方的目标和约束写清楚，再用数据或原型验证影响范围。"
                + "如果仍然不能达成一致，我会列出方案成本和风险，请项目负责人做决定，并同步后续结果。"));
        return rows;
    }

    private Map<String, Object> row(int role, String content)
    {
        Map<String, Object> row = new LinkedHashMap<>();
        row.put("role", role);
        row.put("type", 1);
        row.put("content", content);
        row.put("orderNo", 1);
        return row;
    }
}
