package com.ruoyi.system.service.impl;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.alibaba.fastjson2.JSON;
import com.ruoyi.common.constant.ErrorCode;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.mapper.EnterpriseJdMapper;
import com.ruoyi.enterprise.util.JobPassScoreSupport;
import com.ruoyi.enterprise.util.PassScoreDefaultsSupport;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.mapper.EnterpriseJobMapper;
import com.ruoyi.system.service.IEnterpriseJobService;
import com.ruoyi.system.service.IEnterpriseSettingsService;
import com.ruoyi.system.mapper.app.AppCompanyMapper;

/**
 * 企业端岗位管理 服务实现
 *
 * @author ruoyi
 */
@Service
public class EnterpriseJobServiceImpl implements IEnterpriseJobService
{
    private static final Logger log = LoggerFactory.getLogger(EnterpriseJobServiceImpl.class);

    @Autowired
    private EnterpriseJobMapper jobMapper;

    @Autowired
    private DashboardMapper dashboardMapper;

    @Autowired
    private EnterpriseJdMapper jdMapper;

    @Autowired
    private AppCompanyMapper companyMapper;

    @Autowired
    private IEnterpriseSettingsService settingsService;

    @Override
    public Long requireCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        // 仅管理员在无绑定时保留演示企业 1，普通用户未绑定企业直接拒绝，避免越权访问他人数据
        if (companyId == null && SecurityUtils.isAdmin(userId))
        {
            log.warn("管理员未绑定企业，使用演示企业 1：userId={}", userId);
            companyId = 1L;
        }
        if (companyId == null)
        {
            throw new ServiceException("请先完成企业绑定并通过审核", ErrorCode.FORBIDDEN);
        }
        return companyId;
    }

    @Override
    public List<Map<String, Object>> selectJobList(Long companyId, String keyword, String dept, Integer status,
            Boolean draftOnly)
    {
        return jobMapper.selectJobList(companyId, keyword, dept, status, draftOnly);
    }

    @Override
    public List<String> selectJobDepartments(Long userId)
    {
        return jobMapper.selectJobDepartments(requireCompanyId(userId));
    }

    @Override
    @Transactional
    public int changeJobStatus(Long userId, Long posId, Integer status)
    {
        if (status == null || status < 0 || status > 2)
        {
            throw new ServiceException("非法岗位状态");
        }
        // 复用发布会话校验：企业须存在且处于正常状态，避免企业停用后绕过校验直接上架
        Long companyId = ((Number) publishingCompany(userId).get("id")).longValue();
        Integer previous = companyMapper.lockPositionStatus(companyId, posId);
        int changed = jobMapper.updateJobStatus(posId, companyId, status);
        if (changed > 0 && status == 1 && previous != null && previous != 1)
        {
            jobMapper.insertFirstPublishLog(posId, userId);
            companyMapper.notifyFollowers(companyId, posId);
        }
        return changed;
    }

    @Override
    public Map<String, Object> publishingOptions(Long userId)
    {
        Map<String, Object> company = publishingCompany(userId);
        Map<String, Object> options = new LinkedHashMap<>();
        options.put("company", company);
        options.put("departments", jobMapper.selectJobDepartments(((Number) company.get("id")).longValue()));
        return options;
    }

    private Map<String, Object> publishingCompany(Long userId)
    {
        Long companyId = requireCompanyId(userId);
        Map<String, Object> company = jobMapper.selectPublishingCompany(companyId);
        if (company == null || company.get("id") == null)
        {
            throw new ServiceException("所属企业不存在或已停用，暂时无法发布岗位", ErrorCode.FORBIDDEN);
        }
        return company;
    }

    @Override
    @Transactional
    public Map<String, Object> createJob(Long userId, Map<String, Object> form)
    {
        if (form == null)
        {
            throw new ServiceException("请填写岗位信息", ErrorCode.BAD_REQUEST);
        }
        Map<String, Object> company = publishingCompany(userId);
        Long companyId = ((Number) company.get("id")).longValue();
        List<PositionSkill> skills = positionSkills(form.get("skills"));
        Map<String, Object> job = validatedJob(form, Map.of());
        job.put("companyId", companyId);
        job.put("publisherId", userId);
        int status = choice(form.get("status"), 1, 0, 2, "岗位状态");
        job.put("status", status);
        // 首次发布时间：草稿（status=0）为空，进入招聘/暂停视为已发布，用于区分草稿与已下线
        job.put("publishedAt", status == 0 ? null : new java.util.Date());
        if (jobMapper.insertJob(job) != 1 || job.get("posId") == null)
        {
            throw new ServiceException("岗位发布失败，请稍后重试");
        }
        Long positionId = ((Number) job.get("posId")).longValue();
        for (PositionSkill skill : skills)
        {
            if (jdMapper.insertPositionSkill(positionId, skill.name(), skill.required()) != 1)
            {
                throw new ServiceException("岗位技能保存失败，请稍后重试");
            }
        }
        if (status == 1)
        {
            jobMapper.insertFirstPublishLog(positionId, userId);
            companyMapper.notifyFollowers(companyId, positionId);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("posId", positionId);
        result.put("title", job.get("title"));
        result.put("status", job.get("status"));
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> updateJob(Long userId, Long posId, Map<String, Object> form)
    {
        if (form == null || posId == null || posId <= 0)
        {
            throw new ServiceException("请填写有效的岗位信息", ErrorCode.BAD_REQUEST);
        }
        Long companyId = ((Number) publishingCompany(userId).get("id")).longValue();
        Map<String, Object> existing = jobMapper.selectJobForUpdate(posId, companyId);
        if (existing == null)
        {
            throw new ServiceException("岗位不存在或无权修改", ErrorCode.FORBIDDEN);
        }
        Map<String, Object> existingJd;
        try
        {
            String json = str(existing.get("jdJson"));
            existingJd = StringUtils.isEmpty(json) ? new LinkedHashMap<>() : JSON.parseObject(json);
            if (existingJd == null) throw new IllegalArgumentException();
        }
        catch (RuntimeException error)
        {
            throw new ServiceException("原岗位描述格式异常，请先核对岗位数据");
        }
        Map<String, Object> job = validatedJob(form, existingJd);
        List<PositionSkill> skills = form.containsKey("skills") ? positionSkills(form.get("skills")) : null;
        job.put("posId", posId);
        job.put("companyId", companyId);
        if (jobMapper.updateJob(job) != 1)
        {
            throw new ServiceException("岗位保存失败，请刷新后重试");
        }
        if (skills != null)
        {
            jdMapper.deletePositionSkills(posId);
            for (PositionSkill skill : skills)
            {
                if (jdMapper.insertPositionSkill(posId, skill.name(), skill.required()) != 1)
                {
                    throw new ServiceException("岗位技能保存失败，请稍后重试");
                }
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("posId", posId);
        result.put("title", job.get("title"));
        result.put("status", existing.get("status"));
        return result;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public Map<String, Object> duplicateJob(Long userId, Long posId)
    {
        Map<String, Object> source = jobMapper.selectJobById(posId, requireCompanyId(userId));
        if (source == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        Map<String, Object> form = new LinkedHashMap<>();
        String title = str(source.get("title")) + "（副本）";
        form.put("title", title.length() > 100 ? title.substring(0, 100) : title);
        form.put("dept", source.get("dept"));
        form.put("city", source.get("city"));
        form.put("experience", source.get("experience"));
        form.put("salaryMin", source.get("salaryMin"));
        form.put("salaryMax", source.get("salaryMax"));
        form.put("education", source.get("education"));
        form.put("jobType", source.get("jobType"));
        Map<String, Object> jd = new LinkedHashMap<>();
        String jdJson = str(source.get("jdJson"));
        if (StringUtils.isNotEmpty(jdJson))
        {
            Map<String, Object> parsed = JSON.parseObject(jdJson);
            if (parsed != null)
            {
                jd = parsed;
            }
        }
        for (String key : List.of("description", "responsibilities", "requirements"))
        {
            if (jd.get(key) != null && !String.valueOf(jd.get(key)).isEmpty())
            {
                form.put(key, jd.get(key));
            }
        }
        List<Map<String, Object>> skills = new ArrayList<>();
        for (Map<String, Object> skill : jdMapper.selectPositionSkills(posId))
        {
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("name", skill.get("name"));
            row.put("required", skill.get("required"));
            skills.add(row);
        }
        form.put("skills", skills);
        // 副本强制保存为草稿，避免直接进入在招状态
        form.put("status", 0);
        Map<String, Object> result = createJob(userId, form);
        result.put("sourcePosId", posId);
        result.put("message", "已复制为草稿岗位，请核对后发布");
        return result;
    }

    private Map<String, Object> validatedJob(Map<String, Object> form, Map<String, Object> existingJd)
    {
        Map<String, Object> job = new LinkedHashMap<>();
        job.put("title", requiredText(form.get("title"), "岗位名称", 100));
        job.put("dept", requiredText(form.get("dept"), "所属部门", 50));
        job.put("city", requiredText(form.get("city"), "工作城市", 50));
        String experience = form.get("experience") == null ? "经验不限"
                : requiredText(form.get("experience"), "经验要求", 20);
        job.put("experience", experience);
        BigDecimal min = salary(form.get("salaryMin"));
        BigDecimal max = salary(form.get("salaryMax"));
        if ((min == null) != (max == null) || (min != null && min.compareTo(max) > 0))
        {
            throw new ServiceException("请填写完整薪资范围，且最高月薪不得低于最低月薪", ErrorCode.BAD_REQUEST);
        }
        job.put("salaryMin", min);
        job.put("salaryMax", max);
        job.put("education", choice(form.get("education"), null, 1, 5, "学历要求"));
        job.put("jobType", choice(form.get("jobType"), 1, 1, 3, "工作性质"));
        Map<String, Object> jd = new LinkedHashMap<>(existingJd);
        if (form.containsKey("description"))
        {
            jd.put("description", str(form.get("description")));
        }
        jd.put("responsibilities", jobLines(form.get("responsibilities"), "工作职责"));
        jd.put("requirements", jobLines(form.get("requirements"), "任职要求"));
        job.put("jdJson", JSON.toJSONString(jd));
        return job;
    }

    @Override
    @Transactional
    public Map<String, Object> deleteDraftJob(Long userId, Long posId)
    {
        if (posId == null)
        {
            throw new ServiceException("请选择要删除的岗位", ErrorCode.BAD_REQUEST);
        }
        Long companyId = requireCompanyId(userId);
        Map<String, Object> job = jobMapper.selectJobById(posId, companyId);
        if (job == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        // 仅允许删除从未发布的草稿，避免物理级联删除在招/已下线岗位的投递、面试、Offer 数据
        Object statusValue = job.get("status");
        int currentStatus = statusValue instanceof Number ? ((Number) statusValue).intValue() : -1;
        if (currentStatus != 0 || job.get("publishedAt") != null)
        {
            throw new ServiceException("仅可删除未发布的草稿岗位，请先下线并确认业务影响", ErrorCode.FORBIDDEN);
        }
        // 显式清理无外键约束、数据库级联覆盖不到的业务数据，避免残留孤儿记录
        jobMapper.deleteAiAnalysisByPosition(posId);
        jobMapper.deleteScreeningResultByPosition(posId);
        jobMapper.deleteScreeningTaskByPosition(posId);
        jobMapper.deleteRescheduleRequestsByPosition(posId);
        jobMapper.deleteInterviewMeetingStatesByPosition(posId);
        jobMapper.deleteInterviewParticipantStatesByPosition(posId);
        jobMapper.deleteInterviewCopilotsByPosition(posId);
        // 面试官时段外键为 SET NULL，须显式删除；只影响本岗位时段，不影响其他岗位预约
        jobMapper.deleteSlotsByPosition(posId);
        // 人才档案属于公司人才池，仅解除与本岗位流程实例/笔试记录的关联，不删除档案本身
        jobMapper.detachTalentFromPosition(posId);
        try
        {
            // 岗位技能关联与岗位本体显式删除；投递、流程实例、预约、面试、笔试、Offer
            // 等业务数据由数据库外键 ON DELETE CASCADE 级联删除
            jdMapper.deletePositionSkills(posId);
            if (jobMapper.deleteJob(posId, companyId) != 1)
            {
                throw new ServiceException("岗位删除失败，请稍后重试");
            }
        }
        catch (DataIntegrityViolationException e)
        {
            // 删除时仍有未知外键引用则兜底保护，事务回滚保证前置清理不被误删
            throw new ServiceException("该岗位已有关联的业务数据，无法删除");
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("posId", posId);
        result.put("title", job.get("title"));
        return result;
    }

    private record PositionSkill(String name, Integer required) { }

    private List<PositionSkill> positionSkills(Object value)
    {
        if (value == null)
        {
            return List.of();
        }
        if (!(value instanceof List<?> source))
        {
            throw new ServiceException("技能标签须为数组", ErrorCode.BAD_REQUEST);
        }
        Map<String, PositionSkill> skills = new LinkedHashMap<>();
        for (Object item : source)
        {
            String name;
            Integer required;
            if (item instanceof String text)
            {
                name = requiredText(text, "技能名称", 50);
                required = 1;
            }
            else if (item instanceof Map<?, ?> entry)
            {
                name = requiredText(entry.get("name"), "技能名称", 50);
                required = entry.containsKey("required")
                        ? choice(entry.get("required"), null, 0, 1, "技能必备标识") : Integer.valueOf(1);
            }
            else
            {
                throw new ServiceException("技能标签须为名称字符串或包含name的对象", ErrorCode.BAD_REQUEST);
            }
            String key = name.toLowerCase(Locale.ROOT);
            PositionSkill previous = skills.get(key);
            if (previous == null)
            {
                skills.put(key, new PositionSkill(name, required));
            }
            else if (Integer.valueOf(1).equals(required)
                    || previous.required() == null && required != null)
            {
                skills.put(key, new PositionSkill(previous.name(), required));
            }
        }
        return new ArrayList<>(skills.values());
    }

    private String requiredText(Object value, String label, int maxLength)
    {
        if (!(value instanceof String) || ((String) value).trim().isEmpty())
        {
            throw new ServiceException("请填写" + label, ErrorCode.BAD_REQUEST);
        }
        String text = ((String) value).trim();
        if (text.length() > maxLength)
        {
            throw new ServiceException(label + "最多" + maxLength + "个字符", ErrorCode.BAD_REQUEST);
        }
        return text;
    }

    private Integer choice(Object value, Integer fallback, int min, int max, String label)
    {
        if (value == null)
        {
            return fallback;
        }
        try
        {
            int number = new BigDecimal(String.valueOf(value)).intValueExact();
            if (number >= min && number <= max)
            {
                return number;
            }
        }
        catch (NumberFormatException | ArithmeticException ignored)
        {
        }
        throw new ServiceException(label + "无效", ErrorCode.BAD_REQUEST);
    }

    private BigDecimal salary(Object value)
    {
        if (value == null)
        {
            return null;
        }
        try
        {
            BigDecimal amount = new BigDecimal(String.valueOf(value));
            if (amount.signum() > 0 && amount.compareTo(new BigDecimal("100000000")) < 0
                    && amount.stripTrailingZeros().scale() <= 2)
            {
                return amount;
            }
        }
        catch (NumberFormatException ignored)
        {
        }
        throw new ServiceException("月薪须为大于0且小于1亿元的金额，最多两位小数", ErrorCode.BAD_REQUEST);
    }

    private List<String> jobLines(Object value, String label)
    {
        List<?> source = value instanceof String text ? List.of(text.split("\\R"))
                : value instanceof List<?> items ? items : List.of();
        if (source.isEmpty() || source.size() > 30)
        {
            throw new ServiceException(label + "须填写1至30条", ErrorCode.BAD_REQUEST);
        }
        List<String> lines = new ArrayList<>();
        for (Object item : source)
        {
            lines.add(requiredText(item, label + "条目", 1000));
        }
        if (String.join("\n", lines).length() > 10000)
        {
            throw new ServiceException(label + "总长度不能超过10000个字符", ErrorCode.BAD_REQUEST);
        }
        return lines;
    }

    @Override
    @Transactional
    public Map<String, Object> jobDetail(Long userId, Long posId)
    {
        Long companyId = requireCompanyId(userId);
        Map<String, Object> job = jobMapper.selectJobById(posId, companyId);
        if (job == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        repairMissingProcessInstances(companyId, posId);
        // 兼容历史数据：投递早于流程配置时实例阶段为空，进入详情页时补到当前模板首阶段。
        repairNullStageInstances(companyId, posId);
        // 兼容旧版本已保存的流程删除/重排：无节点活动的旧阶段实例接到当前首阶段。
        repairStaleStageInstances(companyId, posId);
        Map<String, Object> result = new java.util.LinkedHashMap<>();
        result.put("job", job);
        result.put("skills", jdMapper.selectPositionSkills(posId));
        result.put("funnel", jobMapper.selectJobFunnel(posId));
        result.put("candidates", jobMapper.selectJobCandidates(posId));
        result.put("stages", jobMapper.selectJobStages(posId));
        return result;
    }

    /**
     * 历史投递兜底：漏斗与候选人列表以流程实例为来源，为缺实例的投递记录补建实例。
     * 单条失败只记录告警不阻断详情页，避免个别脏数据影响整个岗位查看。
     */
    private void repairMissingProcessInstances(Long companyId, Long posId)
    {
        for (Map<String, Object> application : jobMapper.selectApplicationsMissingInstance(posId))
        {
            Object candidateValue = application.get("candidateId");
            if (candidateValue == null)
            {
                continue;
            }
            Long candidateId = Long.valueOf(String.valueOf(candidateValue));
            try
            {
                ensureProcessInstance(companyId, candidateId, posId);
            }
            catch (ServiceException error)
            {
                log.warn("补建投递流程实例失败 positionId={} candidateId={} reason={}", posId, candidateId, error.getMessage());
            }
        }
    }

    /**
     * 提交的新流程首个阶段是否仍是原首阶段：优先按 stageId，旧客户端无 stageId 时按名称+类型。
     */
    private boolean keepsFirstStage(List<Map<String, Object>> stages, Map<String, Object> oldFirstStage)
    {
        if (stages == null || stages.isEmpty() || oldFirstStage == null)
        {
            return false;
        }
        Map<String, Object> newFirst = stages.get(0);
        Long oldId = longValue(oldFirstStage.get("stageId"));
        Long newId = longValue(newFirst.get("stageId"));
        if (oldId != null && newId != null)
        {
            return oldId.equals(newId);
        }
        String oldName = str(oldFirstStage.get("name")).trim();
        String newName = str(newFirst.get("name")).trim();
        Integer oldType = intValue(oldFirstStage.get("type"), 0);
        Integer newType = intValue(newFirst.get("type"), 0);
        return !oldName.isEmpty() && oldName.equals(newName) && oldType.equals(newType);
    }

    private Long longValue(Object value)
    {
        if (value == null)
        {
            return null;
        }
        try
        {
            return Long.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ignored)
        {
            return null;
        }
    }

    private Integer intValue(Object value, int fallback)
    {
        if (value == null)
        {
            return fallback;
        }
        try
        {
            return Integer.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ignored)
        {
            return fallback;
        }
    }

    /**
     * 历史投递实例可能绑定在空模板上，当前阶段为 null；统一补到当前岗位模板首阶段。
     * 已有阶段的实例保持原进度，不重置候选人。
     */
    private void repairNullStageInstances(Long companyId, Long posId)
    {
        Map<String, Object> template = jobMapper.selectTemplateByPos(posId, companyId);
        if (template == null || template.get("templateId") == null)
        {
            return;
        }
        Long stageId = jobMapper.selectFirstStageIdByPosition(posId);
        if (stageId == null)
        {
            return;
        }
        Object version = template.get("version");
        jobMapper.repairNullStageInstances(posId,
                ((Number) template.get("templateId")).longValue(),
                version == null ? null : String.valueOf(version),
                stageId);
    }

    /**
     * 旧版本流程删除/重排后，实例可能仍停在已不属于当前模板的阶段。
     * 仅在实例没有任何节点活动时迁移，避免覆盖已开始/已完成的候选人进度。
     */
    private void repairStaleStageInstances(Long companyId, Long posId)
    {
        Map<String, Object> template = jobMapper.selectTemplateByPos(posId, companyId);
        if (template == null || template.get("templateId") == null)
        {
            return;
        }
        Long stageId = jobMapper.selectFirstStageIdByPosition(posId);
        if (stageId == null)
        {
            return;
        }
        Object version = template.get("version");
        jobMapper.repairStaleStageInstances(posId,
                ((Number) template.get("templateId")).longValue(),
                version == null ? null : String.valueOf(version),
                stageId);
    }

    @Override
    public Map<String, Object> workflow(Long userId, Long posId)
    {
        Long companyId = requireCompanyId(userId);
        if (jobMapper.selectJobById(posId, companyId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        Map<String, Object> template = jobMapper.selectTemplateByPos(posId, companyId);
        Map<String, Object> result = new java.util.LinkedHashMap<>();
        result.put("template", template);
        result.put("stages", template == null ? new java.util.ArrayList<>() : jobMapper.selectStagesByTemplate(((Number) template.get("templateId")).longValue()));
        return result;
    }

    @Override
    public Map<String, Object> scoreWeights(Long userId, Long posId)
    {
        Long companyId = requireCompanyId(userId);
        if (jobMapper.selectJobById(posId, companyId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        List<Map<String, Object>> stages = jobMapper.selectJobStages(posId);
        Map<String, Object> stored = jobMapper.selectScoreWeightConfig(posId);
        String storedJson = stored == null || stored.get("configJson") == null
                ? null : String.valueOf(stored.get("configJson"));
        List<JobPassScoreSupport.Item> items = JobPassScoreSupport.resolveItems(stages, storedJson);
        return scoreWeightResult(items, !JobPassScoreSupport.parseStored(storedJson).isEmpty(),
                settingsService.passScoreDefaults(companyId));
    }

    @Override
    @Transactional
    public Map<String, Object> saveScoreWeights(Long userId, Long posId, Map<String, Object> body)
    {
        Long companyId = requireCompanyId(userId);
        if (jobMapper.selectJobForUpdate(posId, companyId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        List<Map<String, Object>> stages = jobMapper.selectJobStages(posId);
        List<JobPassScoreSupport.Item> current = JobPassScoreSupport.defaultItems(stages);
        Object rawItems = body == null ? null : body.get("items");
        List<?> submitted = rawItems instanceof List<?> list ? list : null;
        List<JobPassScoreSupport.Item> saved = JobPassScoreSupport.applySubmittedPassScores(current, submitted);
        jobMapper.upsertScoreWeightConfig(posId, JobPassScoreSupport.toJson(saved), userId);
        return scoreWeightResult(saved, true, settingsService.passScoreDefaults(companyId));
    }

    private Map<String, Object> scoreWeightResult(List<JobPassScoreSupport.Item> items,
            boolean configured, Map<String, Object> defaults)
    {
        Map<String, Integer> defaultValues = new LinkedHashMap<>();
        for (String category : PassScoreDefaultsSupport.defaults().keySet())
        {
            Object raw = defaults == null ? null : defaults.get(category);
            if (raw instanceof Number number) defaultValues.put(category, number.intValue());
        }
        List<Map<String, Object>> rows = new ArrayList<>();
        for (JobPassScoreSupport.Item item : items)
        {
            Map<String, Object> row = item.toMap();
            Integer fallback = PassScoreDefaultsSupport.forCategory(defaultValues, item.category);
            if (fallback != null) row.put("defaultPassScore", fallback);
            rows.add(row);
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("items", rows);
        result.put("stageCount", Math.max(0, rows.size() - 1));
        result.put("maxScore", JobPassScoreSupport.MAX_SCORE);
        result.put("configured", configured);
        result.put("defaults", defaultValues);
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> saveWorkflow(Long userId, Long posId, String templateName, List<Map<String, Object>> stages)
    {
        Long companyId = requireCompanyId(userId);
        // 锁岗位行，串行化同一岗位的流程保存，避免并发错绑模板
        if (jobMapper.selectJobForUpdate(posId, companyId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        if (StringUtils.isNotEmpty(templateName) && templateName.trim().length() > 100)
        {
            throw new ServiceException("流程模板名称不能超过100个字符", ErrorCode.BAD_REQUEST);
        }
        if (stages == null || stages.isEmpty())
        {
            throw new ServiceException("流程至少需要一个阶段");
        }
        for (Map<String, Object> stage : stages)
        {
            int type;
            try
            {
                type = stage.get("type") == null ? 3 : Integer.parseInt(String.valueOf(stage.get("type")));
            }
            catch (NumberFormatException e)
            {
                throw new ServiceException("招聘阶段类型无效", ErrorCode.BAD_REQUEST);
            }
            if (type != 1 && type != 3)
            {
                throw new ServiceException("招聘流程只能使用笔试和面试两种阶段", ErrorCode.BAD_REQUEST);
            }
        }
        Map<String, Object> template = jobMapper.selectTemplateByPos(posId, companyId);
        Map<String, Object> oldFirstStage = template == null ? null : jobMapper.selectFirstStageByPosition(posId);
        Long oldFirstStageId = oldFirstStage == null ? null : longValue(oldFirstStage.get("stageId"));
        int oldFirstStageType = oldFirstStage == null ? 3 : intValue(oldFirstStage.get("type"), 3);
        int firstStageActivity = 0;
        if (oldFirstStageId != null)
        {
            if (jobMapper.countStageNodes(posId, oldFirstStageId, oldFirstStageType, true) > 0)
            {
                throw new ServiceException("已有求职者完成第一阶段，招聘流程不可再编辑", ErrorCode.BAD_REQUEST);
            }
            firstStageActivity = jobMapper.countStageNodes(posId, oldFirstStageId, oldFirstStageType, false);
            if (firstStageActivity > 0 && !keepsFirstStage(stages, oldFirstStage))
            {
                throw new ServiceException("已有求职者进入第一阶段，不能删除或调整第一阶段", ErrorCode.BAD_REQUEST);
            }
        }
        Long templateId;
        if (template == null)
        {
            String name = StringUtils.isEmpty(templateName) ? "岗位招聘流程" : templateName;
            jobMapper.insertTemplate(companyId, posId, name);
            templateId = jobMapper.selectLatestTemplateIdByPos(posId, companyId);
            jobMapper.bindPosTemplate(posId, companyId, templateId);
        }
        else
        {
            String previousVersion = String.valueOf(template.getOrDefault("version", "v1.0"));
            String nextVersion = nextTemplateVersion(previousVersion);
            String name = StringUtils.isEmpty(templateName)
                    ? String.valueOf(template.getOrDefault("name", "岗位招聘流程")) : templateName;
            jobMapper.insertTemplateVersion(companyId, posId, name, nextVersion);
            templateId = jobMapper.selectLatestTemplateIdByPos(posId, companyId);
            jobMapper.bindPosTemplate(posId, companyId, templateId);
        }
        int order = 1;
        for (Map<String, Object> s : stages)
        {
            int type = s.get("type") == null ? 3 : Integer.parseInt(String.valueOf(s.get("type")));
            String name = str(s.get("name"));
            if (StringUtils.isEmpty(name) || name.trim().isEmpty())
            {
                name = type == 1 ? "在线笔试" : "HR综合面试";
            }
            name = name.trim();
            if (name.length() > 100)
            {
                throw new ServiceException("阶段名称不能超过100个字符", ErrorCode.BAD_REQUEST);
            }
            // 所有阶段按顺序必做，不再接受客户端传入的可跳过配置。
            int required = 1;
            int threshold;
            try
            {
                threshold = s.get("threshold") == null ? 70 : Integer.parseInt(String.valueOf(s.get("threshold")));
            }
            catch (NumberFormatException e)
            {
                throw new ServiceException("阶段通过比例无效", ErrorCode.BAD_REQUEST);
            }
            if (threshold < 0 || threshold > 100)
            {
                throw new ServiceException("阶段通过比例必须在0至100之间", ErrorCode.BAD_REQUEST);
            }
            jobMapper.insertStage(templateId, name, type, order++, required, threshold, buildStageConfig(s));
        }
        Map<String, Object> fresh = jobMapper.selectTemplateByPos(posId, companyId);
        // 流程后配置：把流程设置前已投递、阶段为空的历史实例补到新流程首阶段。
        repairNullStageInstances(companyId, posId);
        // 首阶段无人开始时，删除/调整首阶段需把候选人直接接到新首阶段（即原来的第二阶段）。
        if (oldFirstStageId != null && firstStageActivity == 0)
        {
            Long newFirstStageId = jobMapper.selectFirstStageIdByPosition(posId);
            if (newFirstStageId != null && fresh != null)
            {
                Object version = fresh.get("version");
                jobMapper.remapStageInstances(posId, oldFirstStageId, newFirstStageId,
                        templateId, version == null ? null : String.valueOf(version));
            }
        }
        Map<String, Object> result = new java.util.LinkedHashMap<>();
        result.put("templateId", templateId);
        result.put("version", fresh == null ? null : fresh.get("version"));
        return result;
    }

    private String nextTemplateVersion(String raw)
    {
        try
        {
            String text = raw == null ? "v1.0" : raw.trim().replaceFirst("^[vV]", "");
            java.math.BigDecimal value = new java.math.BigDecimal(text).add(new java.math.BigDecimal("0.1"));
            return "v" + value.setScale(1, java.math.RoundingMode.HALF_UP).toPlainString();
        }
        catch (RuntimeException ignored)
        {
            return "v2.0";
        }
    }

    @Override
    @Transactional
    public Long ensureProcessInstance(Long companyId, Long candidateId, Long positionId)
    {
        if (companyId == null || companyId <= 0 || candidateId == null || candidateId <= 0 || positionId == null || positionId <= 0)
        {
            throw new ServiceException("投递流程参数无效");
        }
        // 锁岗位行，避免并发投递重复建模板/实例
        Map<String, Object> job = jobMapper.selectJobForUpdate(positionId, companyId);
        if (job == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        Map<String, Object> existing = jobMapper.selectProcessInstance(candidateId, positionId);
        if (existing != null)
        {
            return ((Number) existing.get("pinId")).longValue();
        }
        Long templateId = job.get("templateId") == null ? null : Long.valueOf(String.valueOf(job.get("templateId")));
        if (templateId == null)
        {
            // 岗位尚未配置招聘流程时建空模板并绑定，保证实例模板外键成立；
            // 企业后续编辑流程会走版本+1 重建阶段的既有逻辑。
            jobMapper.insertTemplate(companyId, positionId, "岗位招聘流程");
            templateId = jobMapper.selectLatestTemplateIdByPos(positionId, companyId);
            jobMapper.bindPosTemplate(positionId, companyId, templateId);
        }
        Map<String, Object> instance = new LinkedHashMap<>();
        instance.put("candidateId", candidateId);
        instance.put("positionId", positionId);
        instance.put("templateId", templateId);
        Map<String, Object> currentTemplate = jobMapper.selectTemplateByPos(positionId, companyId);
        instance.put("templateVersion", currentTemplate == null ? null : currentTemplate.get("version"));
        instance.put("stageId", jobMapper.selectFirstStageIdByPosition(positionId));
        if (jobMapper.insertProcessInstance(instance) != 1 || instance.get("pinId") == null)
        {
            throw new ServiceException("投递流程实例创建失败，请稍后重试");
        }
        Long pinId = ((Number) instance.get("pinId")).longValue();
        jobMapper.updateApplicationInstance(candidateId, positionId, pinId);
        jobMapper.updateTalentInstanceIfAbsent(candidateId, pinId);
        return pinId;
    }

    private String buildStageConfig(Map<String, Object> s)
    {
        StringBuilder sb = new StringBuilder("{");
        // 在线笔试时长来自试卷，流程阶段不再保存 duration。
        if (!"1".equals(number(s.get("type"), 3)))
        {
            sb.append("\"duration\":").append(number(s.get("duration"), 45)).append(",");
        }
        sb.append("\"interviewer\":").append(jsonStr(str(s.get("interviewer"))));
        sb.append(",\"target\":").append(jsonStr(str(s.get("target"))));
        sb.append(",\"mode\":").append(jsonStr(str(s.get("mode"))));
        // 阶段规则固定为“所有阶段必做、未通过即终止流程”，不再由前端配置 skip/terminate。
        sb.append(",\"skip\":false");
        sb.append(",\"terminate\":true");
        sb.append("}");
        return sb.toString();
    }

    private String number(Object v, int def)
    {
        if (v == null)
        {
            return String.valueOf(def);
        }
        try
        {
            return String.valueOf(Integer.parseInt(String.valueOf(v)));
        }
        catch (NumberFormatException e)
        {
            return String.valueOf(def);
        }
    }

    private String str(Object v)
    {
        return v == null ? null : String.valueOf(v);
    }

    private String jsonStr(String v)
    {
        if (v == null)
        {
            return "null";
        }
        return "\"" + v.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\r", "") + "\"";
    }
}
