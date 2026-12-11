package com.ruoyi.enterprise.service.impl;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.URI;
import java.net.URISyntaxException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.ExamMapper;
import com.ruoyi.enterprise.service.ApplicationStatusService;
import com.ruoyi.enterprise.ai.agent.exam.IExamAiService;
import com.ruoyi.enterprise.service.ExamInvitationCardService;
import com.ruoyi.enterprise.service.IExamService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.mapper.EnterpriseJobMapper;
import com.ruoyi.system.service.EmailService;

/**
 * 企业端 - 在线笔试配置服务实现
 *
 * <p>题库 CRUD（平台共享）；试卷组卷支持 manual（人工选题）与 random（按题型/难度/
 * 技能标签规则随机抽题）两种模式，规则存 epa_rule_json；考试安排承载时长（取自试卷）、
 * 次数、开考/截止、通过阈值、双机位与交卷规则，状态按时间自动流转。</p>
 * <p>企业隔离：试卷与考试安排经 t_pos.pos_company_id 校验，越权统一"试卷不存在或无权访问"。</p>
 *
 * @author enterprise
 */
@Service
public class ExamServiceImpl implements IExamService
{
    /** 内置题型（1-单选，2-多选，3-判断，4-简答，5-编程，6-自定义） */
    private static final int TYPE_MIN = 1;
    private static final int TYPE_MAX = 5;
    /** 自定义题型：题型名称由用户填写，是否客观题取决于是否配置了选项 */
    private static final int TYPE_CUSTOM = 6;

    private static final DateTimeFormatter TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    /** 各题型默认分值（AI 组卷/题库抽题时使用） */
    private static final java.util.Map<Integer, Integer> DEFAULT_SCORES = java.util.Map.of(
            1, 4, 2, 6, 3, 3, 4, 10, 5, 15);

    private static final String[] TYPE_LABELS = {"", "单选", "多选", "判断", "简答", "编程"};

    @Autowired
    private ExamMapper examMapper;

    @Autowired
    private IExamAiService examAiService;

    @Autowired
    private DashboardMapper dashboardMapper;

    @Autowired
    private EnterpriseJobMapper jobMapper;

    @Autowired
    private EmailService emailService;

    @Autowired
    private TalStatusService talStatusService;

    @Autowired
    private ApplicationStatusService applicationStatusService;

    @Autowired
    private ApplicationStatusMapper applicationStatusMapper;

    @Autowired
    private ExamInvitationCardService examInvitationCards;

    // ==================== 题库 ====================

    @Override
    public List<Map<String, Object>> listQuestions(Integer type, Integer difficulty,
            String skillTag, String keyword, String scope, Long userId, Integer pageNum, Integer pageSize)
    {
        Long companyId = resolveCompanyId(userId);
        PageUtils.startPage(pageNum, pageSize);
        List<Map<String, Object>> list = examMapper.selectQuestionList(type, difficulty, skillTag, keyword,
                scope, companyId);
        for (Map<String, Object> item : list)
        {
            item.put("options", parseJson(item.get("optionsJson")));
        }
        return list;
    }

    @Override
    public int countMissingQuestionAnalysis(Integer type, Integer difficulty,
            String skillTag, String keyword, String scope, Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        return examMapper.countQuestionMissingAnalysis(type, difficulty, skillTag, keyword, scope, companyId);
    }

    @Override
    public Map<String, Object> getQuestion(Long questionId, Long userId)
    {
        Map<String, Object> question = examMapper.selectQuestionById(questionId);
        if (question == null)
        {
            throw new ServiceException("题目不存在或无权访问");
        }
        Object owner = question.get("companyId");
        if (owner != null && !resolveCompanyId(userId).equals(((Number) owner).longValue()))
        {
            throw new ServiceException("题目不存在或无权访问");
        }
        question.put("options", parseJson(question.get("optionsJson")));
        return question;
    }

    @Override
    public Long saveQuestion(Map<String, Object> body, Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> params = buildQuestionParams(body, null);
        params.put("companyId", companyId);
        examMapper.insertQuestion(params);
        return asLong(params.get("id"));
    }

    @Override
    public void updateQuestion(Long questionId, Map<String, Object> body, Long userId)
    {
        Map<String, Object> existing = examMapper.selectQuestionById(questionId);
        if (existing == null)
        {
            throw new ServiceException("题目不存在");
        }
        requireOwnQuestion(existing, userId);
        Map<String, Object> params = buildQuestionParams(body, questionId);
        params.put("companyId", resolveCompanyId(userId));
        if (examMapper.updateQuestion(params) == 0)
        {
            throw new ServiceException("题目不存在或无权修改");
        }
    }

    @Override
    public void deleteQuestion(Long questionId, Long userId)
    {
        Map<String, Object> existing = examMapper.selectQuestionById(questionId);
        if (existing == null)
        {
            throw new ServiceException("题目不存在");
        }
        requireOwnQuestion(existing, userId);
        if (examMapper.deleteQuestion(questionId, resolveCompanyId(userId)) == 0)
        {
            throw new ServiceException("题目不存在或无权删除");
        }
    }

    @Override
    public void fillQuestionAnalysis(Long questionId, String analysis, Long userId)
    {
        fillQuestionAnalysis(questionId, analysis, userId, false);
    }

    @Override
    public void fillQuestionAnalysis(Long questionId, String analysis, Long userId, boolean forceRegenerate)
    {
        if (StringUtils.isEmpty(analysis))
        {
            throw new ServiceException("解析内容不能为空");
        }
        Map<String, Object> existing = examMapper.selectQuestionById(questionId);
        if (existing == null)
        {
            throw new ServiceException("题目不存在");
        }
        Object owner = existing.get("companyId");
        if (owner != null)
        {
            Long companyId = resolveCompanyId(userId);
            if (!companyId.equals(((Number) owner).longValue()))
            {
                throw new ServiceException("无权操作其他企业的题目");
            }
        }
        else if (forceRegenerate && StringUtils.isNotEmpty(asString(existing.get("analysis"))))
        {
            throw new ServiceException("平台题库解析已存在，不可覆盖");
        }
        boolean effectiveForce = owner != null && forceRegenerate;
        if (examMapper.updateQuestionAnalysis(questionId, analysis, effectiveForce) == 0)
        {
            throw new ServiceException(effectiveForce ? "解析保存失败，请重试" : "该题目已有解析，无需重复补全");
        }
    }

    /** 平台题库或本企业题目可见；其他企业私有题目按不存在处理 */
    private void requireVisibleQuestion(Long companyId, Long questionId)
    {
        Map<String, Object> question = questionId == null ? null : examMapper.selectQuestionById(questionId);
        if (question == null)
        {
            throw new ServiceException("题目不存在或无权访问");
        }
        Object owner = question.get("companyId");
        if (owner != null && !companyId.equals(((Number) owner).longValue()))
        {
            throw new ServiceException("题目不存在或无权访问");
        }
    }

    /** 平台题库题目只读；企业题目仅所属企业可改 */
    private void requireOwnQuestion(Map<String, Object> question, Long userId)
    {
        Object owner = question.get("companyId");
        if (owner == null)
        {
            throw new ServiceException("平台题库题目为只读，如需调整请新增到企业题库");
        }
        Long companyId = resolveCompanyId(userId);
        if (companyId == null || !companyId.equals(((Number) owner).longValue()))
        {
            throw new ServiceException("无权操作其他企业的题目");
        }
    }

    private Map<String, Object> buildQuestionParams(Map<String, Object> body, Long id)
    {
        Integer type = asInt(body.get("type"), null);
        String content = asString(body.get("content"));
        String answer = asString(body.get("answer"));
        String analysis = asString(body.get("analysis"));
        String typeName = asString(body.get("typeName"));
        BigDecimal score = asDecimal(body.get("score"));
        if (type == null || type < TYPE_MIN || type > TYPE_CUSTOM)
        {
            throw new ServiceException("题型无效（1-单选，2-多选，3-判断，4-简答，5-编程，6-自定义）");
        }
        if (type == TYPE_CUSTOM && StringUtils.isEmpty(typeName))
        {
            throw new ServiceException("自定义题型必须填写题型名称");
        }
        if (type != TYPE_CUSTOM)
        {
            typeName = null;
        }
        if (StringUtils.isEmpty(content))
        {
            throw new ServiceException("题干不能为空");
        }
        if (StringUtils.isEmpty(answer))
        {
            throw new ServiceException("标准答案不能为空");
        }
        if (score == null || score.compareTo(BigDecimal.ZERO) <= 0)
        {
            throw new ServiceException("分值必须大于0");
        }
        Object options = body.get("options");
        String optionsJson = options == null ? null
                : (options instanceof String ? (String) options : JSON.toJSONString(options));
        if (type <= 3 && StringUtils.isEmpty(optionsJson))
        {
            throw new ServiceException("选择题必须提供选项");
        }
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("id", id);
        params.put("type", type);
        params.put("typeName", typeName);
        params.put("content", content);
        params.put("optionsJson", optionsJson);
        params.put("answer", answer);
        params.put("analysis", analysis);
        params.put("score", score);
        params.put("difficulty", asInt(body.get("difficulty"), 2));
        params.put("skillTag", asString(body.get("skillTag")));
        return params;
    }

    // ==================== 试卷 ====================

    @Override
    public List<Map<String, Object>> listPapers(Long userId, Long positionId)
    {
        List<Map<String, Object>> list = examMapper.selectPaperList(resolveCompanyId(userId), positionId);
        for (Map<String, Object> item : list)
        {
            item.put("rule", parseJson(item.get("ruleJson")));
        }
        return list;
    }

    @Override
    public Map<String, Object> getPaper(Long userId, Long paperId)
    {
        Map<String, Object> paper = requirePaper(resolveCompanyId(userId), paperId);
        paper.put("rule", parseJson(paper.get("ruleJson")));
        List<Map<String, Object>> questions = examMapper.selectPaperQuestions(paperId);
        for (Map<String, Object> q : questions)
        {
            q.put("options", parseJson(q.get("optionsJson")));
        }
        paper.put("questions", questions);
        return paper;
    }

    @Override
    public Long createPaper(Long userId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Long positionId = asLong(body.get("positionId"));
        if (positionId == null || examMapper.countPosition(companyId, positionId) == 0)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        String name = asString(body.get("name"));
        Integer durationMin = asInt(body.get("durationMin"), null);
        if (StringUtils.isEmpty(name))
        {
            throw new ServiceException("试卷名称不能为空");
        }
        if (durationMin == null || durationMin <= 0)
        {
            throw new ServiceException("考试时长（分钟）必须大于0");
        }
        String mode = asString(body.get("mode"));
        BigDecimal totalScore;
        String ruleJson = null;
        List<Map<String, Object>> selected = new ArrayList<>();
        if ("random".equals(mode))
        {
            Map<String, Object> rule = asMap(body.get("rule"));
            totalScore = validateRandomRule(rule, resolveCompanyId(userId));
            ruleJson = JSON.toJSONString(rule);
        }
        else
        {
            selected = validateManualQuestions(companyId, body.get("questions"));
            totalScore = sumScore(selected);
        }
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("name", name);
        params.put("positionId", positionId);
        params.put("totalScore", totalScore);
        params.put("durationMin", durationMin);
        params.put("ruleJson", ruleJson);
        examMapper.insertPaper(params);
        Long paperId = asLong(params.get("id"));
        if (paperId == null)
        {
            throw new ServiceException("试卷创建失败，请重试");
        }
        for (int i = 0; i < selected.size(); i++)
        {
            Map<String, Object> q = selected.get(i);
            examMapper.insertPaperQuestion(paperId, asLong(q.get("questionId")),
                    asDecimal(q.get("score")), i + 1);
        }
        return paperId;
    }

    @Override
    public Map<String, Object> previewGeneratedPaper(Long userId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> position = requirePositionContext(companyId, body.get("positionId"));
        int difficulty = normalizeDifficulty(body.get("difficulty"));
        Map<Integer, Integer> counts = parseTypeCounts(body.get("counts"));
        boolean saveToBank = parseSaveToBank(body.get("saveToBank"));
        Map<String, Object> plan = null;
        List<Map<String, Object>> questions;
        if (saveToBank)
        {
            Map<String, Object> request = buildAiRequest(companyId, position, difficulty, counts,
                    asString(body.get("focusPoints")), normalizeFocusWeight(body.get("focusWeight")));
            plan = asMap(body.get("plan"));
            if (plan.isEmpty() || asList(plan.get("points")).isEmpty())
            {
                plan = examAiService.planPaper(request);
            }
            questions = agentGenerateQuestions(companyId, request, counts, plan);
        }
        else
        {
            questions = drawQuestionsByType(companyId, difficulty, counts);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("saveToBank", saveToBank);
        result.put("positionId", asLong(position.get("positionId")));
        result.put("plan", plan);
        result.put("questions", questions);
        result.put("questionCount", questions.size());
        result.put("totalScore", sumScore(questions));
        return result;
    }

    @Override
    public Map<String, Object> previewPlan(Long userId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> position = requirePositionContext(companyId, body.get("positionId"));
        int difficulty = normalizeDifficulty(body.get("difficulty"));
        Map<Integer, Integer> counts = parseTypeCounts(body.get("counts"));
        return examAiService.planPaper(buildAiRequest(companyId, position, difficulty, counts,
                asString(body.get("focusPoints")), normalizeFocusWeight(body.get("focusWeight"))));
    }

    @Override
    public Map<String, Object> saveGeneratedPaper(Long userId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> position = requirePositionContext(companyId, body.get("positionId"));
        Long positionId = asLong(position.get("positionId"));
        int durationMin = asInt(body.get("durationMin"), 60);
        if (durationMin <= 0 || durationMin > 600)
        {
            throw new ServiceException("考试时长应在 1~600 分钟之间");
        }
        boolean saveToBank = parseSaveToBank(body.get("saveToBank"));
        List<Map<String, Object>> questions = asList(body.get("questions"));
        if (questions.isEmpty())
        {
            throw new ServiceException("试卷至少需要 1 道题");
        }
        List<Map<String, Object>> items = new ArrayList<>();
        List<Map<String, Object>> newQuestions = new ArrayList<>();
        for (Map<String, Object> q : questions)
        {
            BigDecimal score = asDecimal(q.get("score"));
            if (score == null || score.compareTo(BigDecimal.ZERO) <= 0)
            {
                throw new ServiceException("每题分值必须大于0");
            }
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("score", score);
            if (saveToBank)
            {
                Map<String, Object> params = buildQuestionParams(q, null);
                params.put("companyId", companyId);
                newQuestions.add(params);
            }
            else
            {
                Long questionId = asLong(q.get("questionId"));
                requireVisibleQuestion(companyId, questionId);
                item.put("questionId", questionId);
            }
            items.add(item);
        }
        for (int i = 0; i < items.size(); i++)
        {
            if (saveToBank)
            {
                Map<String, Object> created = newQuestions.get(i);
                examMapper.insertQuestion(created);
                items.get(i).put("questionId", asLong(created.get("id")));
            }
        }
        String name = asString(body.get("name"));
        if (StringUtils.isEmpty(name))
        {
            name = String.valueOf(position.get("positionTitle")) + " AI组卷 " + LocalDate.now();
        }
        BigDecimal totalScore = sumScore(items);
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("name", name);
        params.put("positionId", positionId);
        params.put("totalScore", totalScore);
        params.put("durationMin", durationMin);
        params.put("ruleJson", "{\"type\":\"ai\"}");
        examMapper.insertPaper(params);
        Long paperId = asLong(params.get("id"));
        if (paperId == null)
        {
            throw new ServiceException("试卷创建失败，请重试");
        }
        for (int i = 0; i < items.size(); i++)
        {
            Map<String, Object> q = items.get(i);
            examMapper.insertPaperQuestion(paperId, asLong(q.get("questionId")),
                    asDecimal(q.get("score")), i + 1);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("paperId", paperId);
        result.put("name", name);
        result.put("questionCount", items.size());
        result.put("totalScore", totalScore);
        result.put("savedToBank", saveToBank);
        result.put("durationMin", durationMin);
        return result;
    }

    private Map<String, Object> requirePositionContext(Long companyId, Object rawPositionId)
    {
        Long positionId = asLong(rawPositionId);
        if (positionId == null || examMapper.countPosition(companyId, positionId) == 0)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        Map<String, Object> position = examMapper.selectPositionContext(companyId, positionId);
        if (position == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        return position;
    }

    private boolean parseSaveToBank(Object raw)
    {
        return raw == null || Boolean.parseBoolean(String.valueOf(raw));
    }

    private int normalizeDifficulty(Object raw)
    {
        int difficulty = asInt(raw, 0);
        return difficulty < 0 || difficulty > 3 ? 0 : difficulty;
    }

    private int normalizeFocusWeight(Object raw)
    {
        int weight = asInt(raw, 40);
        return weight < 10 ? 10 : Math.min(weight, 80);
    }

    /** AI 命题参数（规划阶段与命题阶段共用） */
    private Map<String, Object> buildAiRequest(Long companyId, Map<String, Object> position, int difficulty,
            Map<Integer, Integer> counts, String focusPoints, int focusWeight)
    {
        Map<String, Object> request = new LinkedHashMap<>();
        request.put("companyId", companyId);
        request.put("positionTitle", position.get("positionTitle"));
        request.put("description", position.get("description"));
        request.put("skills", position.get("skills"));
        request.put("education", position.get("education"));
        request.put("experience", position.get("experience"));
        request.put("difficulty", difficulty);
        request.put("counts", counts);
        request.put("focusPoints", focusPoints);
        request.put("focusWeight", focusWeight);
        return request;
    }

    /** Agent 组卷：规划 → 分题型命题 → 自检 → 自动补题，返回含默认分值的完整题目 */
    private List<Map<String, Object>> agentGenerateQuestions(Long companyId, Map<String, Object> request,
            Map<Integer, Integer> counts, Map<String, Object> plan)
    {
        List<String> avoid = new ArrayList<>(examMapper.selectRecentQuestionStems(companyId, 20));
        List<Map<String, Object>> pool = new ArrayList<>();
        for (Map.Entry<Integer, Integer> entry : counts.entrySet())
        {
            if (entry.getValue() > 0)
            {
                pool.addAll(generateTypeQuestions(request, entry.getKey(), entry.getValue(), plan, avoid));
            }
        }
        List<Integer> invalid = reviewSafely(pool, plan);
        Map<Integer, Integer> acceptedCount = new LinkedHashMap<>();
        List<Map<String, Object>> accepted = new ArrayList<>();
        for (int i = 0; i < pool.size(); i++)
        {
            if (!invalid.contains(i))
            {
                acceptQuestion(pool.get(i), accepted, acceptedCount, avoid);
            }
        }
        for (int attempt = 0; attempt < 2; attempt++)
        {
            List<Map<String, Object>> extra = new ArrayList<>();
            for (Map.Entry<Integer, Integer> entry : counts.entrySet())
            {
                int need = entry.getValue() - acceptedCount.getOrDefault(entry.getKey(), 0);
                if (need > 0)
                {
                    extra.addAll(generateTypeQuestions(request, entry.getKey(), need, plan, avoid));
                }
            }
            if (extra.isEmpty())
            {
                break;
            }
            List<Integer> bad = reviewSafely(extra, plan);
            for (int i = 0; i < extra.size(); i++)
            {
                if (!bad.contains(i))
                {
                    acceptQuestion(extra.get(i), accepted, acceptedCount, avoid);
                }
            }
        }
        List<String> missing = new ArrayList<>();
        for (Map.Entry<Integer, Integer> entry : counts.entrySet())
        {
            int left = entry.getValue() - acceptedCount.getOrDefault(entry.getKey(), 0);
            if (left > 0)
            {
                missing.add(TYPE_LABELS[entry.getKey()] + " " + left + " 题");
            }
        }
        if (!missing.isEmpty())
        {
            throw new ServiceException("Agent 自检后仍缺题：" + String.join("、", missing) + "，请重试或减少题量");
        }
        accepted.sort(Comparator.comparingInt(q -> asInt(q.get("type"), 0)));
        for (Map<String, Object> question : accepted)
        {
            question.put("score", BigDecimal.valueOf(defaultScore(asInt(question.get("type"), 0))));
        }
        return accepted;
    }

    /** 单题型命题，题量不足时自动再生成一次 */
    private List<Map<String, Object>> generateTypeQuestions(Map<String, Object> request, int type, int count,
            Map<String, Object> plan, List<String> avoid)
    {
        List<Map<String, Object>> result = new ArrayList<>();
        List<String> localAvoid = new ArrayList<>(avoid);
        for (int attempt = 0; attempt < 2 && result.size() < count; attempt++)
        {
            List<Map<String, Object>> batch = examAiService.generateQuestionsByType(request, type,
                    count - result.size(), plan, localAvoid);
            for (Map<String, Object> question : batch)
            {
                String content = asString(question.get("content"));
                if (content.isEmpty() || containsStem(localAvoid, content))
                {
                    continue;
                }
                result.add(question);
                localAvoid.add(content);
                if (result.size() == count)
                {
                    break;
                }
            }
        }
        if (result.size() < count)
        {
            throw new ServiceException("AI 生成的" + TYPE_LABELS[type] + "题不足（需 " + count
                    + " 题，实际 " + result.size() + " 题），请重试");
        }
        return result;
    }

    private void acceptQuestion(Map<String, Object> question, List<Map<String, Object>> accepted,
            Map<Integer, Integer> acceptedCount, List<String> avoid)
    {
        accepted.add(question);
        acceptedCount.merge(asInt(question.get("type"), 0), 1, Integer::sum);
        avoid.add(asString(question.get("content")));
    }

    private boolean containsStem(List<String> stems, String content)
    {
        String normalized = content.replaceAll("\\s+", "");
        for (String stem : stems)
        {
            if (stem != null && stem.replaceAll("\\s+", "").equals(normalized))
            {
                return true;
            }
        }
        return false;
    }

    /** 自检失败时降级为不剔除，避免审校模型异常阻断整个组卷流程 */
    private List<Integer> reviewSafely(List<Map<String, Object>> questions, Map<String, Object> plan)
    {
        try
        {
            return examAiService.reviewQuestions(questions, plan);
        }
        catch (RuntimeException error)
        {
            return List.of();
        }
    }

    /** 直接从现有题库按题型/难度抽题，返回含默认分值的完整题目 */
    private List<Map<String, Object>> drawQuestionsByType(Long companyId, int difficulty,
            Map<Integer, Integer> counts)
    {
        List<Map<String, Object>> selected = new ArrayList<>();
        Integer filterDifficulty = difficulty == 0 ? null : difficulty;
        for (Map.Entry<Integer, Integer> entry : counts.entrySet())
        {
            int type = entry.getKey();
            int count = entry.getValue();
            if (count <= 0)
            {
                continue;
            }
            List<Map<String, Object>> picked = examMapper.drawQuestions(type, filterDifficulty, null,
                    null, count, null, companyId);
            if (picked.size() < count)
            {
                throw new ServiceException("题库中" + TYPE_LABELS[type] + "题不足（需 " + count
                        + " 题，仅 " + picked.size() + " 题），可减少题量或改用 AI 生成");
            }
            BigDecimal score = BigDecimal.valueOf(defaultScore(type));
            for (Map<String, Object> q : picked)
            {
                Map<String, Object> item = new LinkedHashMap<>();
                item.put("questionId", asLong(q.get("questionId")));
                item.put("type", asInt(q.get("type"), 0));
                item.put("typeName", q.get("typeName"));
                item.put("content", q.get("content"));
                item.put("options", parseJson(q.get("optionsJson")));
                item.put("answer", q.get("answer"));
                item.put("analysis", q.get("analysis"));
                item.put("difficulty", q.get("difficulty"));
                item.put("skillTag", q.get("skillTag"));
                item.put("score", score);
                selected.add(item);
            }
        }
        return selected;
    }

    /** 解析题型配额（键为题型 1-5），总题量限制 1~30 */
    private Map<Integer, Integer> parseTypeCounts(Object raw)
    {
        Map<String, Object> source = asMap(raw);
        Map<Integer, Integer> counts = new LinkedHashMap<>();
        int total = 0;
        for (int type = TYPE_MIN; type <= TYPE_MAX; type++)
        {
            int count = asInt(source.get(String.valueOf(type)), 0);
            if (count < 0)
            {
                throw new ServiceException("题型题量不能为负数");
            }
            counts.put(type, count);
            total += count;
        }
        if (total <= 0)
        {
            throw new ServiceException("请至少设置 1 道题");
        }
        if (total > 30)
        {
            throw new ServiceException("总题量不能超过 30 题");
        }
        return counts;
    }

    private int defaultScore(int type)
    {
        return DEFAULT_SCORES.getOrDefault(type, 5);
    }

    @Override
    public void updatePaper(Long userId, Long paperId, Map<String, Object> body)
    {
        Map<String, Object> paper = requirePaper(resolveCompanyId(userId), paperId);
        String name = asString(body.get("name"));
        Integer durationMin = asInt(body.get("durationMin"), null);
        if (StringUtils.isEmpty(name))
        {
            throw new ServiceException("试卷名称不能为空");
        }
        if (durationMin == null || durationMin <= 0)
        {
            throw new ServiceException("考试时长（分钟）必须大于0");
        }
        String mode = asString(body.get("mode"));
        BigDecimal totalScore;
        String ruleJson = null;
        List<Map<String, Object>> selected = new ArrayList<>();
        if ("random".equals(mode))
        {
            Map<String, Object> rule = asMap(body.get("rule"));
            totalScore = validateRandomRule(rule, resolveCompanyId(userId));
            ruleJson = JSON.toJSONString(rule);
        }
        else
        {
            selected = validateManualQuestions(resolveCompanyId(userId), body.get("questions"));
            totalScore = sumScore(selected);
            Map<String, Object> oldRule = asMap(parseJson(paper.get("ruleJson")));
            if (oldRule != null && "ai".equals(asString(oldRule.get("type"))))
            {
                ruleJson = JSON.toJSONString(oldRule);
            }
        }
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("id", paperId);
        params.put("name", name);
        params.put("totalScore", totalScore);
        params.put("durationMin", durationMin);
        params.put("ruleJson", ruleJson);
        params.put("status", asInt(body.get("status"), asInt(paper.get("status"), 1)));
        examMapper.updatePaper(params);
        examMapper.deletePaperQuestions(paperId);
        for (int i = 0; i < selected.size(); i++)
        {
            Map<String, Object> q = selected.get(i);
            examMapper.insertPaperQuestion(paperId, asLong(q.get("questionId")),
                    asDecimal(q.get("score")), i + 1);
        }
    }

    @Override
    public void updatePaperStatus(Long userId, Long paperId, Integer status)
    {
        if (status == null || (status != 0 && status != 1))
        {
            throw new ServiceException("试卷状态无效");
        }
        Long companyId = resolveCompanyId(userId);
        requirePaper(companyId, paperId);
        if (examMapper.updatePaperStatus(companyId, paperId, status) == 0)
        {
            throw new ServiceException("试卷不存在或无权访问");
        }
    }

    @Override
    public void deletePaper(Long userId, Long paperId)
    {
        requirePaper(resolveCompanyId(userId), paperId);
        if (examMapper.countActiveSchedulesByPaper(paperId) > 0)
        {
            throw new ServiceException("该试卷存在待生效或进行中的考试安排，不能删除");
        }
        examMapper.deletePaper(resolveCompanyId(userId), paperId);
    }

    @Override
    public Map<String, Object> previewDraw(Map<String, Object> rule, Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        String scope = resolveDrawScope(rule == null ? null : rule.get("scopes"));
        List<Map<String, Object>> rules = asRuleList(rule);
        List<Long> excludeIds = new ArrayList<>();
        List<Map<String, Object>> drawn = new ArrayList<>();
        BigDecimal total = BigDecimal.ZERO;
        for (Map<String, Object> item : rules)
        {
            Integer type = asInt(item.get("type"), null);
            Integer difficulty = asInt(item.get("difficulty"), null);
            String skillTag = asString(item.get("skillTag"));
            int count = asInt(item.get("count"), 0);
            BigDecimal score = asDecimal(item.get("score"));
            if (count <= 0 || score == null)
            {
                throw new ServiceException("抽题规则每题数量与分值必须大于0");
            }
            List<Map<String, Object>> picked = examMapper.drawQuestions(type, difficulty, skillTag,
                    excludeIds.isEmpty() ? null : excludeIds, count, scope, companyId);
            if (picked.size() < count)
            {
                throw new ServiceException("题库中满足条件的题目不足（需 " + count + " 题，仅 "
                        + picked.size() + " 题）");
            }
            for (Map<String, Object> q : picked)
            {
                q.put("score", score);
                q.put("options", parseJson(q.get("optionsJson")));
                excludeIds.add(asLong(q.get("questionId")));
                drawn.add(q);
                total = total.add(score);
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("questions", drawn);
        result.put("questionCount", drawn.size());
        result.put("totalScore", total);
        return result;
    }

    /**
     * 解析随机抽题的题库范围。null 表示未指定（兼容旧规则，平台+企业都参与）；
     * 仅选一个时返回 platform/enterprise，两个都选也返回 null。
     */
    static String resolveDrawScope(Object rawScopes)
    {
        if (rawScopes == null)
        {
            return null;
        }
        List<String> scopes = new ArrayList<>();
        if (rawScopes instanceof List<?> list)
        {
            for (Object item : list)
            {
                addScopeValues(scopes, item);
            }
        }
        else
        {
            addScopeValues(scopes, rawScopes);
        }
        if (scopes.isEmpty())
        {
            throw new ServiceException("请至少选择一个题库");
        }
        boolean platform = false;
        boolean enterprise = false;
        for (String scope : scopes)
        {
            if ("platform".equals(scope))
            {
                platform = true;
            }
            else if ("enterprise".equals(scope))
            {
                enterprise = true;
            }
            else
            {
                throw new ServiceException("题库范围不合法");
            }
        }
        if (platform && enterprise)
        {
            return null;
        }
        return platform ? "platform" : "enterprise";
    }

    private static void addScopeValues(List<String> scopes, Object raw)
    {
        if (raw == null)
        {
            return;
        }
        for (String part : String.valueOf(raw).split(","))
        {
            String scope = part.trim();
            if (!scope.isEmpty() && !scopes.contains(scope))
            {
                scopes.add(scope);
            }
        }
    }

    /** 校验随机抽题规则并返回预计总分 */
    private BigDecimal validateRandomRule(Map<String, Object> rule, Long companyId)
    {
        List<Map<String, Object>> rules = asRuleList(rule);
        if (rules.isEmpty())
        {
            throw new ServiceException("随机抽题规则不能为空");
        }
        String scope = resolveDrawScope(rule == null ? null : rule.get("scopes"));
        BigDecimal total = BigDecimal.ZERO;
        List<String> pickedKeys = new ArrayList<>();
        for (Map<String, Object> item : rules)
        {
            Integer type = asInt(item.get("type"), null);
            Integer difficulty = asInt(item.get("difficulty"), null);
            String skillTag = asString(item.get("skillTag"));
            int count = asInt(item.get("count"), 0);
            BigDecimal score = asDecimal(item.get("score"));
            if (type == null || count <= 0 || score == null || score.compareTo(BigDecimal.ZERO) <= 0)
            {
                throw new ServiceException("抽题规则需包含题型、每题数量与每题分值");
            }
            int available = examMapper.countDrawQuestions(type, difficulty, skillTag, scope, companyId);
            if (available < count)
            {
                throw new ServiceException("题型 " + type + " 可用题目不足（需 " + count + " 题，仅 "
                        + available + " 题）");
            }
            total = total.add(score.multiply(BigDecimal.valueOf(count)));
            pickedKeys.add(type + ":" + difficulty + ":" + skillTag);
        }
        if (pickedKeys.size() > 10)
        {
            throw new ServiceException("抽题规则分组过多");
        }
        return total;
    }

    /** 校验人工选题清单，返回规范化 [{questionId, score}] */
    private List<Map<String, Object>> validateManualQuestions(Long companyId, Object raw)
    {
        List<Map<String, Object>> questions = asList(raw);
        if (questions.isEmpty())
        {
            throw new ServiceException("人工组卷必须选择题");
        }
        List<Map<String, Object>> result = new ArrayList<>();
        for (Map<String, Object> q : questions)
        {
            Long questionId = asLong(q.get("questionId"));
            BigDecimal score = asDecimal(q.get("score"));
            requireVisibleQuestion(companyId, questionId);
            if (score == null || score.compareTo(BigDecimal.ZERO) <= 0)
            {
                throw new ServiceException("每题分值必须大于0");
            }
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("questionId", questionId);
            item.put("score", score);
            result.add(item);
        }
        return result;
    }

    private BigDecimal sumScore(List<Map<String, Object>> questions)
    {
        BigDecimal total = BigDecimal.ZERO;
        for (Map<String, Object> q : questions)
        {
            total = total.add((BigDecimal) q.get("score"));
        }
        return total;
    }

    // ==================== 考试安排 ====================

    @Override
    public List<Map<String, Object>> listSchedules(Long userId, Long positionId, Integer status,
            Integer pageNum, Integer pageSize)
    {
        // 先解析公司ID再开启分页，避免 PageHelper 把 LIMIT 附加到公司查询 SQL
        Long companyId = resolveCompanyId(userId);
        examMapper.syncScheduleStatuses();
        PageUtils.startPage(pageNum, pageSize);
        List<Map<String, Object>> list = examMapper.selectScheduleList(companyId, positionId, status);
        for (Map<String, Object> item : list)
        {
            decorateSchedule(item);
        }
        return list;
    }

    @Override
    public Map<String, Object> getSchedule(Long userId, Long scheduleId)
    {
        Map<String, Object> schedule = examMapper.selectScheduleById(resolveCompanyId(userId), scheduleId);
        if (schedule == null)
        {
            throw new ServiceException("考试安排不存在或无权访问");
        }
        decorateSchedule(schedule);
        return schedule;
    }

    @Override
    public Long createSchedule(Long userId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Long positionId = asLong(body.get("positionId"));
        if (positionId == null || examMapper.countPosition(companyId, positionId) == 0)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        Map<String, Object> scheduleParams = buildScheduleParams(body, null, companyId);
        examMapper.insertSchedule(scheduleParams);
        Long scheduleId = asLong(scheduleParams.get("id"));
        if (scheduleId == null)
        {
            throw new ServiceException("考试安排创建失败，请重试");
        }
        return scheduleId;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> assignCandidates(Long userId, Long scheduleId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> schedule = requireSchedule(companyId, scheduleId);
        int status = asInt(schedule.get("status"), 0);
        if (status >= 2)
        {
            throw new ServiceException("考试安排已结束或已取消，不能加入候选人");
        }
        LocalDateTime endTime = parseScheduleTime(asString(schedule.get("endAt")));
        int durationMin = asInt(schedule.get("durationMin"), 0);
        if (endTime != null && durationMin > 0
                && java.time.Duration.between(LocalDateTime.now(), endTime).toMinutes() < durationMin)
        {
            throw new ServiceException("场次剩余时间不足一份试卷时长，请创建新的考试安排");
        }
        Long positionId = asLong(schedule.get("positionId"));
        Long stageId = asLong(schedule.get("stageId"));
        if (stageId == null)
        {
            throw new ServiceException("考试安排缺少笔试阶段，请重新创建场次");
        }
        Map<String, Object> stage = examMapper.selectExamStage(companyId, positionId, stageId);
        if (stage == null)
        {
            throw new ServiceException("笔试阶段已变更，不能加入候选人");
        }
        Object raw = body == null ? null : body.get("candidateIds");
        if (!(raw instanceof List<?> ids) || ids.isEmpty())
        {
            throw new ServiceException("请选择要加入笔试的候选人");
        }
        if (ids.size() > 500)
        {
            throw new ServiceException("单次最多加入 500 名候选人");
        }
        int assigned = 0;
        int skipped = 0;
        List<Map<String, Object>> rejected = new ArrayList<>();
        for (Object rawId : ids)
        {
            Long candidateId = asLong(rawId);
            if (candidateId == null)
            {
                skipped++;
                continue;
            }
            Long appId = applicationStatusMapper.selectAppId(candidateId, positionId);
            if (appId == null)
            {
                rejected.add(Map.of("candidateId", candidateId, "reason", "未投递该岗位"));
                continue;
            }
            Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
            Long instanceId = app == null ? null : asLong(app.get("instanceId"));
            if (instanceId == null)
            {
                rejected.add(Map.of("candidateId", candidateId, "reason", "投递流程实例缺失，请先修复流程"));
                continue;
            }
            Object currentStage = applicationStatusMapper.selectCurrentStageId(appId);
            if (currentStage != null && !String.valueOf(stageId).equals(String.valueOf(currentStage)))
            {
                rejected.add(Map.of("candidateId", candidateId, "reason", "候选人尚未进入该笔试阶段"));
                continue;
            }
            Map<String, Object> params = new LinkedHashMap<>();
            params.put("scheduleId", scheduleId);
            params.put("applicationId", appId);
            params.put("candidateId", candidateId);
            params.put("processInstanceId", instanceId);
            params.put("stageId", stageId);
            params.put("templateVersion", schedule.get("templateVersion"));
            params.put("source", body.getOrDefault("source", "manual"));
            params.put("createdBy", userId);
            examMapper.upsertScheduleCandidate(params);
            assigned++;
        }
        return Map.of("assigned", assigned, "skipped", skipped, "rejected", rejected);
    }

    @Override
    public void updateSchedule(Long userId, Long scheduleId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> existing = requireSchedule(companyId, scheduleId);
        int status = asInt(existing.get("status"), 0);
        if (status >= 2)
        {
            throw new ServiceException("已结束或已取消的考试安排不能修改");
        }
        if (examMapper.countStartedRecords(scheduleId) > 0)
        {
            Long paperId = asLong(body.get("paperId"));
            Integer attempts = asInt(body.get("maxAttempts"), null);
            BigDecimal threshold = asDecimal(body.get("passThreshold"));
            BigDecimal oldThreshold = asDecimal(existing.get("passThreshold"));
            String start = normalizeTime(asString(body.get("startAt")));
            String end = normalizeTime(asString(body.get("endAt")));
            String oldStart = normalizeTime(asString(existing.get("startAt")));
            String oldEnd = normalizeTime(asString(existing.get("endAt")));
            boolean changed = (paperId != null && !paperId.equals(asLong(existing.get("paperId"))))
                    || (attempts != null && attempts.intValue() != asInt(existing.get("maxAttempts"), 1))
                    || (threshold != null && (oldThreshold == null || threshold.compareTo(oldThreshold) != 0))
                    || (start != null && !start.equals(oldStart))
                    || (end != null && !end.equals(oldEnd));
            if (changed)
            {
                throw new ServiceException("已有候选人开始考试，试卷、阈值和次数规则已冻结");
            }
        }
        Map<String, Object> params = buildScheduleParams(body, scheduleId, companyId);
        examMapper.updateSchedule(params);
    }

    @Override
    public void cancelSchedule(Long userId, Long scheduleId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> existing = requireSchedule(companyId, scheduleId);
        int status = asInt(existing.get("status"), 0);
        if (status >= 2)
        {
            throw new ServiceException("考试安排已结束或已取消");
        }
        examMapper.updateScheduleStatus(scheduleId, 3);
    }

    /** 岗位流程必须配置笔试阶段（阶段类型 1）才允许创建或发送笔试 */
    private void requireExamStage(Long positionId)
    {
        boolean hasExamStage = false;
        for (Map<String, Object> stage : jobMapper.selectJobStages(positionId))
        {
            if (asInt(stage.get("type"), -1) == 1)
            {
                hasExamStage = true;
                break;
            }
        }
        if (!hasExamStage)
        {
            throw new ServiceException("该岗位流程未配置笔试阶段，无法创建或发送笔试");
        }
    }

    private Map<String, Object> buildScheduleParams(Map<String, Object> body, Long id, Long companyId)
    {
        Long paperId = asLong(body.get("paperId"));
        Map<String, Object> paper = requirePaper(companyId, paperId);
        if (asInt(paper.get("status"), 0) != 1)
        {
            throw new ServiceException("该试卷已禁用，请启用后再用于考试安排");
        }
        Long positionId = asLong(body.get("positionId"));
        if (positionId == null || !String.valueOf(positionId).equals(String.valueOf(paper.get("positionId"))))
        {
            throw new ServiceException("考试安排岗位与试卷关联岗位不一致");
        }
        requireExamStage(positionId);
        Long stageId = asLong(body.get("stageId"));
        Map<String, Object> stage = stageId == null ? null
                : examMapper.selectExamStage(companyId, positionId, stageId);
        if (stageId == null || stage == null)
        {
            throw new ServiceException("请选择该岗位流程中的具体笔试阶段");
        }
        String startAt = normalizeTime(asString(body.get("startAt")));
        String endAt = normalizeTime(asString(body.get("endAt")));
        if (startAt == null || endAt == null)
        {
            throw new ServiceException("开考/截止时间格式应为 yyyy-MM-dd HH:mm[:ss]");
        }
        if (endAt.compareTo(startAt) <= 0)
        {
            throw new ServiceException("截止时间必须晚于开考时间");
        }
        Integer maxAttempts = asInt(body.get("maxAttempts"), 1);
        if (maxAttempts > 1)
        {
            throw new ServiceException("当前版本单场考试仅支持 1 次作答");
        }
        BigDecimal totalScore = new BigDecimal(String.valueOf(paper.get("totalScore")));
        int durationMin = asInt(paper.get("durationMin"), 0);
        LocalDateTime startTime = parseScheduleTime(startAt);
        LocalDateTime endTime = parseScheduleTime(endAt);
        if (durationMin > 0 && startTime != null && endTime != null
                && java.time.Duration.between(startTime, endTime).toMinutes() < durationMin)
        {
            throw new ServiceException("考试时间窗必须至少覆盖一份试卷时长");
        }
        if (maxAttempts == null || maxAttempts < 1)
        {
            throw new ServiceException("最大考试次数至少为1");
        }
        BigDecimal passThreshold = resolvePassThreshold(totalScore, asDecimal(body.get("passThreshold")),
                asDecimal(body.get("passThresholdPercent")));
        Object dual = body.get("dualCameraConfig");
        Object submit = body.get("submitRule");
        Object autoFlow = body.get("autoFlow");
        Map<String, Object> params = new LinkedHashMap<>();
        params.put("id", id);
        params.put("positionId", positionId);
        params.put("paperId", paperId);
        params.put("stageId", stageId);
        params.put("templateVersion", stage.get("templateVersion"));
        params.put("stageSnapshotJson", JSON.toJSONString(Map.of(
                "stageId", stage.get("stageId"), "name", stage.get("stageName"),
                "type", stage.get("stageType"), "sortOrder", stage.get("stageOrder"))));
        params.put("startAt", startAt);
        params.put("endAt", endAt);
        params.put("maxAttempts", maxAttempts);
        params.put("passThreshold", passThreshold);
        params.put("forceDualCamera", asInt(body.get("forceDualCamera"), 0));
        params.put("dualCameraConfig", dual == null ? null
                : (dual instanceof String ? dual : JSON.toJSONString(dual)));
        params.put("submitRule", submit == null ? null
                : (submit instanceof String ? submit : JSON.toJSONString(submit)));
        params.put("autoFlow", autoFlow == null ? null
                : (autoFlow instanceof String ? autoFlow : JSON.toJSONString(autoFlow)));
        return params;
    }

    /**
     * 将流程中的百分比阈值按试卷总分折算为实际合格线。
     * 同时保留旧客户端直接传具体分数的兼容路径。
     */
    static BigDecimal resolvePassThreshold(BigDecimal totalScore, BigDecimal passThreshold,
            BigDecimal passThresholdPercent)
    {
        if (passThresholdPercent != null)
        {
            if (passThresholdPercent.compareTo(BigDecimal.ZERO) < 0
                    || passThresholdPercent.compareTo(new BigDecimal("100")) > 0)
            {
                throw new ServiceException("通过阈值百分比必须在0到100之间");
            }
            passThreshold = totalScore.multiply(passThresholdPercent)
                    .divide(new BigDecimal("100"), 2, RoundingMode.HALF_UP);
        }
        if (passThreshold == null || passThreshold.compareTo(BigDecimal.ZERO) < 0)
        {
            throw new ServiceException("通过阈值不能小于0");
        }
        if (passThreshold.compareTo(totalScore) > 0)
        {
            throw new ServiceException("通过阈值不能超过试卷总分 " + totalScore);
        }
        return passThreshold;
    }

    private void decorateSchedule(Map<String, Object> item)
    {
        item.put("dualCameraConfig", parseJson(item.get("dualCameraConfig")));
        item.put("submitRule", parseJson(item.get("submitRule")));
        item.put("notifyConfig", parseJson(item.get("notifyConfig")));
        item.put("autoFlow", parseJson(item.get("autoFlow")));
    }

    // ==================== 笔试通知 ====================

    /** 允许的通知渠道 */
    private static final List<String> NOTIFY_CHANNELS = java.util.Arrays.asList("email", "inapp");

    /** 候选人笔试入口允许的路径 */
    private static final List<String> EXAM_URL_PATHS = List.of("/exam", "/user/exam", "/agent/exam");

    @Override
    public void saveNotifyConfig(Long userId, Long scheduleId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> schedule = requireSchedule(companyId, scheduleId);
        if (asInt(schedule.get("status"), 0) >= 2)
        {
            throw new ServiceException("已结束或已取消的考试安排不能修改通知配置");
        }
        List<String> channels = normalizeChannels(body.get("channels"));
        Map<String, Object> config = new LinkedHashMap<>();
        config.put("channels", channels);
        config.put("title", limitText(asString(body.get("title")), 120, "通知标题不能超过120字"));
        config.put("content", limitText(asString(body.get("content")), 2000, "通知正文不能超过2000字"));
        config.put("examUrl", normalizeExamUrl(asString(body.get("examUrl")), scheduleId, true));
        examMapper.updateScheduleNotifyConfig(scheduleId, JSON.toJSONString(config));
    }

    @Override
    public List<Map<String, Object>> listNotifyTargets(Long userId, Long scheduleId)
    {
        Long companyId = resolveCompanyId(userId);
        requireSchedule(companyId, scheduleId);
        return examMapper.selectNotifyTargets(companyId, scheduleId);
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> sendNotify(Long userId, Long scheduleId, Map<String, Object> body)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> schedule = requireSchedule(companyId, scheduleId);
        requireExamStage(asLong(schedule.get("positionId")));
        if (asInt(schedule.get("status"), 0) >= 2)
        {
            throw new ServiceException("考试安排已结束或已取消，不能发送通知");
        }
        Map<String, Object> saved = asMap(parseJson(schedule.get("notifyConfig")));
        List<String> channels = body != null && body.containsKey("channels")
                ? normalizeChannels(body.get("channels")) : normalizeChannels(saved.get("channels"));
        String title = truncateText(pick(asString(body == null ? null : body.get("title")),
                asString(saved.get("title")), "笔试通知 - {positionTitle}"), 120);
        String content = truncateText(pick(asString(body == null ? null : body.get("content")),
                asString(saved.get("content")),
                "候选人{candidateName}您好：您受邀参加岗位「{positionTitle}」的在线笔试《{paperName}》，"
                        + "作答时间 {startAt} ~ {endAt}，试卷时长 {durationMin} 分钟。请在截止前进入笔试作答：{examUrl}"), 2000);
        String examUrl = normalizeExamUrl(pick(asString(body == null ? null : body.get("examUrl")),
                asString(saved.get("examUrl")), "/exam?scheduleId=" + scheduleId), scheduleId, false);

        List<Map<String, Object>> targets = examMapper.selectNotifyTargets(companyId, scheduleId);
        if (body != null && body.get("candidateIds") instanceof List && !((List<?>) body.get("candidateIds")).isEmpty())
        {
            List<Long> candidateIds = new ArrayList<>();
            for (Object raw : (List<?>) body.get("candidateIds"))
            {
                Long id = asLong(raw);
                if (id != null && !candidateIds.contains(id))
                {
                    candidateIds.add(id);
                }
            }
            if (!candidateIds.isEmpty())
            {
                List<Map<String, Object>> filtered = new ArrayList<>();
                for (Map<String, Object> t : targets)
                {
                    if (candidateIds.contains(asLong(t.get("talId"))))
                    {
                        filtered.add(t);
                    }
                }
                targets = filtered;
            }
        }
        if (targets.size() > 500)
        {
            throw new ServiceException("单次最多向 500 名候选人发送通知");
        }

        List<Map<String, Object>> results = new ArrayList<>();
        int sentCount = 0;
        for (Map<String, Object> target : targets)
        {
            Map<String, Object> vars = new LinkedHashMap<>();
            vars.put("candidateName", String.valueOf(target.getOrDefault("name", "")));
            vars.put("positionTitle", String.valueOf(schedule.getOrDefault("positionTitle", "")));
            vars.put("paperName", String.valueOf(schedule.getOrDefault("paperName", "")));
            vars.put("startAt", String.valueOf(schedule.getOrDefault("startAt", "")));
            vars.put("endAt", String.valueOf(schedule.getOrDefault("endAt", "")));
            vars.put("durationMin", String.valueOf(schedule.getOrDefault("durationMin", "")));
            vars.put("examUrl", examUrl);
            String renderTitle = renderTemplate(title, vars);
            String renderContent = renderTemplate(content, vars);

            Map<String, Object> channelsResult = new LinkedHashMap<>();
            if (channels.contains("email"))
            {
                String email = asString(target.get("email"));
                if (StringUtils.isEmpty(email))
                {
                    channelsResult.put("email", "skipped_no_email");
                }
                else
                {
                    channelsResult.put("email",
                            emailService.sendSimpleMail(email, renderTitle, renderContent) ? "sent" : "failed");
                }
            }
            else
            {
                channelsResult.put("email", "not_selected");
            }
            if (channels.contains("inapp"))
            {
                Long candidateUserId = asLong(target.get("userId"));
                if (candidateUserId == null)
                {
                    throw new ServiceException("笔试通知接收账号无效");
                }
                examMapper.insertExamNotifyMessage(candidateUserId, renderTitle, renderContent);
                examInvitationCards.sendCard(userId, candidateUserId,
                        examInviteCardText(schedule, examUrl), examInviteCardSummary(schedule));
                channelsResult.put("inapp", "sent");
            }
            else
            {
                channelsResult.put("inapp", "not_selected");
            }
            Map<String, Object> item = new LinkedHashMap<>();
            item.put("talId", target.get("talId"));
            item.put("name", target.get("name"));
            item.put("email", target.get("email"));
            item.put("channels", channelsResult);
            results.add(item);
            boolean channelSuccess = channelsResult.values().stream()
                    .anyMatch(value -> "sent".equals(String.valueOf(value)));
            if (channelSuccess) sentCount++;
            Map<String, Object> notify = new LinkedHashMap<>();
            notify.put("scheduleId", scheduleId);
            notify.put("candidateId", target.get("talId"));
            notify.put("success", channelSuccess ? 1 : 0);
            notify.put("status", channelSuccess ? "success" : "failed");
            notify.put("error", channelSuccess ? null : "所有通知渠道均未发送成功");
            notify.put("resultJson", JSON.toJSONString(channelsResult));
            examMapper.markScheduleCandidateNotify(notify);
        }
        // HR 正式发送第一场笔试通知 = 启动招聘流程：已投递(0)→招聘中(1)。
        // 多轮笔试/补考/改期全程保持招聘中，不重复流转；已终态(已录用/未录用)不动。
        Long schedulePositionId = asLong(schedule.get("positionId"));
        if (schedulePositionId != null)
        {
            for (Map<String, Object> item : results)
            {
                Long talId = asLong(item.get("talId"));
                if (talId == null)
                {
                    continue;
                }
                Long appId = applicationStatusMapper.selectAppId(talId, schedulePositionId);
                if (appId == null)
                {
                    continue;
                }
                Map<String, Object> app = applicationStatusMapper.selectApplicationById(appId);
                Integer currentStatus = app == null ? null : asInt(app.get("status"), null);
                ApplicationStatus cur = currentStatus == null ? null
                        : ApplicationStatus.fromCode(currentStatus);
                boolean active = cur != null && !cur.isTerminal();
                // 仅对仍在流程中的投递推进候选人状态；已淘汰/已撤回投递不参与笔试
                if (active)
                {
                    if (cur == ApplicationStatus.APPLIED)
                    {
                        try
                        {
                            applicationStatusService.startRecruitment(appId, userId);
                        }
                        catch (Exception ex)
                        {
                            // 并发或终态保护：不阻断通知发送，HR 可在投递管理页手动启动
                        }
                    }
                    talStatusService.change(talId, TalStatusService.TAL_PENDING_EXAM,
                            List.of(0, 1, 2, 5, 6, 7, 8, 9), schedulePositionId, null, "已发送笔试通知", userId);
                }
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("total", targets.size());
        result.put("sent", sentCount);
        result.put("channels", channels);
        result.put("results", results);
        return result;
    }

    /** 与求职者 PC 消息中心一致的笔试邀请卡片正文；URL 用完整候选人入口。 */
    private String examInviteCardText(Map<String, Object> schedule, String examUrl)
    {
        String paperName = cardText(schedule.get("paperName"), "在线笔试");
        String positionTitle = cardText(schedule.get("positionTitle"), "应聘岗位");
        String startAt = cardText(schedule.get("startAt"), "待定");
        String endAt = cardText(schedule.get("endAt"), "待定");
        String duration = cardText(schedule.get("durationMin"), "—");
        return "【笔试邀请·" + paperName + "】" + positionTitle
                + "，作答时间 " + startAt + " ~ " + endAt
                + "，试卷时长 " + duration + " 分钟。请点击链接进入：" + examUrl;
    }

    private String examInviteCardSummary(Map<String, Object> schedule)
    {
        return "【笔试邀请】" + cardText(schedule.get("paperName"), "在线笔试");
    }

    private String cardText(Object raw, String fallback)
    {
        String text = StringUtils.nvl(raw == null ? null : String.valueOf(raw), "")
                .replace("】", "").replace("\r", " ").replace("\n", " ").trim();
        if (text.isEmpty())
        {
            return fallback;
        }
        return text.length() > 80 ? text.substring(0, 80) : text;
    }

    private List<String> normalizeChannels(Object raw)
    {
        List<String> channels = new ArrayList<>();
        if (raw instanceof List)
        {
            for (Object item : (List<?>) raw)
            {
                String value = asString(item);
                if (NOTIFY_CHANNELS.contains(value) && !channels.contains(value))
                {
                    channels.add(value);
                }
            }
        }
        if (channels.isEmpty())
        {
            channels.add("inapp");
        }
        return channels;
    }

    private String pick(String first, String second, String fallback)
    {
        if (StringUtils.isNotEmpty(first))
        {
            return first;
        }
        return StringUtils.isNotEmpty(second) ? second : fallback;
    }

    private String renderTemplate(String template, Map<String, Object> vars)
    {
        String text = template;
        for (Map.Entry<String, Object> entry : vars.entrySet())
        {
            text = text.replace("{" + entry.getKey() + "}", entry.getValue() == null ? "" : String.valueOf(entry.getValue()));
        }
        return text;
    }

    // ==================== 通用 ====================

    private Map<String, Object> requirePaper(Long companyId, Long paperId)
    {
        Map<String, Object> paper = paperId == null ? null : examMapper.selectPaperById(companyId, paperId);
        if (paper == null)
        {
            throw new ServiceException("试卷不存在或无权访问");
        }
        return paper;
    }

    private Map<String, Object> requireSchedule(Long companyId, Long scheduleId)
    {
        Map<String, Object> schedule = scheduleId == null ? null : examMapper.selectScheduleById(companyId, scheduleId);
        if (schedule == null)
        {
            throw new ServiceException("考试安排不存在或无权访问");
        }
        return schedule;
    }

    /** 解析当前用户所属公司（未绑定企业时拒绝，避免回落默认企业造成跨租户访问） */
    private Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("当前账号未绑定企业");
        }
        return companyId;
    }

    /**
     * 规范化笔试通知地址：仅允许候选人笔试入口路径，且 scheduleId 必须与当前安排一致。
     * strict=true 时非法地址直接拒绝；false 时回落到默认相对地址，避免历史配置阻断发送。
     */
    private String normalizeExamUrl(String raw, Long scheduleId, boolean strict)
    {
        String fallback = "/exam?scheduleId=" + scheduleId;
        if (StringUtils.isEmpty(raw))
        {
            return fallback;
        }
        String value = raw.trim();
        if (value.length() > 512 || value.indexOf('\n') >= 0 || value.indexOf('\r') >= 0)
        {
            return invalidExamUrl(strict, fallback);
        }
        try
        {
            URI uri = new URI(value);
            String path = uri.getPath();
            if (path == null || !EXAM_URL_PATHS.contains(path))
            {
                return invalidExamUrl(strict, fallback);
            }
            Long parsedScheduleId = parseScheduleId(uri.getRawQuery());
            if (parsedScheduleId == null || !parsedScheduleId.equals(scheduleId))
            {
                return invalidExamUrl(strict, fallback);
            }
            String prefix = "";
            if (uri.isAbsolute())
            {
                String scheme = uri.getScheme();
                if (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))
                {
                    return invalidExamUrl(strict, fallback);
                }
                prefix = scheme.toLowerCase() + "://" + uri.getRawAuthority();
            }
            return prefix + path + "?scheduleId=" + scheduleId;
        }
        catch (URISyntaxException e)
        {
            return invalidExamUrl(strict, fallback);
        }
    }

    private String invalidExamUrl(boolean strict, String fallback)
    {
        if (strict)
        {
            throw new ServiceException("笔试通知地址无效，请使用候选人笔试入口并携带当前安排ID");
        }
        return fallback;
    }

    private Long parseScheduleId(String query)
    {
        if (StringUtils.isEmpty(query))
        {
            return null;
        }
        Long value = null;
        for (String part : query.split("&"))
        {
            String[] kv = part.split("=", 2);
            if (kv.length == 2 && "scheduleId".equals(kv[0]))
            {
                if (value != null)
                {
                    return null;
                }
                try
                {
                    value = Long.valueOf(kv[1]);
                }
                catch (NumberFormatException e)
                {
                    return null;
                }
            }
        }
        return value;
    }

    private String limitText(String value, int max, String message)
    {
        if (value == null)
        {
            return null;
        }
        String text = value.replace("\r", "");
        if (text.length() > max)
        {
            throw new ServiceException(message);
        }
        return text;
    }

    private String truncateText(String value, int max)
    {
        if (value == null)
        {
            return null;
        }
        String text = value.replace("\r", "");
        return text.length() > max ? text.substring(0, max) : text;
    }

    private String normalizeTime(String value)
    {
        if (StringUtils.isEmpty(value))
        {
            return null;
        }
        String text = value.trim().replace('T', ' ');
        try
        {
            if (text.length() == 16)
            {
                text = text + ":00";
            }
            LocalDateTime.parse(text, TIME_FORMAT);
            return text;
        }
        catch (Exception e)
        {
            return null;
        }
    }

    private LocalDateTime parseScheduleTime(String value)
    {
        if (StringUtils.isEmpty(value)) return null;
        String text = value.trim().replace('T', ' ');
        if (text.length() == 16) text += ":00";
        try { return LocalDateTime.parse(text, TIME_FORMAT); }
        catch (RuntimeException ignored) { return null; }
    }

    private Object parseJson(Object value)
    {
        if (value == null || StringUtils.isEmpty(String.valueOf(value)))
        {
            return null;
        }
        try
        {
            return JSON.parse(String.valueOf(value));
        }
        catch (Exception e)
        {
            return value;
        }
    }

    private Long asLong(Object v)
    {
        if (v == null)
        {
            return null;
        }
        if (v instanceof Number)
        {
            return ((Number) v).longValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : Long.valueOf(s);
    }

    private Integer asInt(Object v, Integer defaultValue)
    {
        if (v == null)
        {
            return defaultValue;
        }
        if (v instanceof Number)
        {
            return ((Number) v).intValue();
        }
        String s = v.toString().trim();
        return s.isEmpty() ? defaultValue : Integer.valueOf(s);
    }

    private BigDecimal asDecimal(Object v)
    {
        if (v == null)
        {
            return null;
        }
        if (v instanceof BigDecimal)
        {
            return (BigDecimal) v;
        }
        String s = v.toString().trim();
        return s.isEmpty() ? null : new BigDecimal(s);
    }

    private String asString(Object v)
    {
        return v == null ? null : String.valueOf(v).trim();
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> asMap(Object v)
    {
        return v instanceof Map ? (Map<String, Object>) v : new LinkedHashMap<>();
    }

    @SuppressWarnings("unchecked")
    private List<Map<String, Object>> asList(Object v)
    {
        if (v == null)
        {
            return new ArrayList<>();
        }
        if (v instanceof List)
        {
            List<Map<String, Object>> result = new ArrayList<>();
            for (Object item : (List<Object>) v)
            {
                result.add(asMap(item));
            }
            return result;
        }
        if (v instanceof String)
        {
            Object parsed = parseJson(v);
            return parsed instanceof List ? asList(parsed) : new ArrayList<>();
        }
        return new ArrayList<>();
    }

    private List<Map<String, Object>> asRuleList(Map<String, Object> rule)
    {
        return asList(rule == null ? null : rule.get("rules"));
    }
}
