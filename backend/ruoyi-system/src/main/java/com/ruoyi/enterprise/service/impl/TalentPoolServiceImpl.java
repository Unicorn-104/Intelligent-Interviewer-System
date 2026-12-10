package com.ruoyi.enterprise.service.impl;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import com.ruoyi.enterprise.domain.TalentSearchCriteria;
import com.ruoyi.enterprise.domain.ProcessStageInstance;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.enums.ApplicationEndReason;
import com.ruoyi.common.enums.ApplicationStatus;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.PageUtils;
import com.ruoyi.enterprise.mapper.ApplicationStatusMapper;
import com.ruoyi.enterprise.mapper.TalentPoolMapper;
import com.ruoyi.enterprise.service.ApplicationStatusService;
import com.ruoyi.enterprise.service.IScreeningService;
import com.ruoyi.enterprise.service.ITalentPoolService;
import com.ruoyi.enterprise.service.TalStatusService;
import com.ruoyi.system.domain.app.AppResume;
import com.ruoyi.system.domain.app.AppResumePdfDocument;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.mapper.app.AppResumeMapper;
import com.ruoyi.system.service.IEnterpriseJobService;
import com.ruoyi.system.service.app.pdf.ResumePdfStorage;

/**
 * 企业端 - 人才库服务实现
 *
 * <p>依据《业务功能分析》UC-03：人才库检索与候选人详情；
 * UC-02 步骤5：完整度检查（比对必填项，计算完整度百分比并标记缺失字段）。</p>
 *
 * @author enterprise
 */
@Service
public class TalentPoolServiceImpl implements ITalentPoolService
{
    @Autowired
    private TalentPoolMapper talentPoolMapper;

    @Autowired
    private DashboardMapper dashboardMapper;

    @Autowired
    private IScreeningService screeningService;

    @Autowired
    private TalStatusService talStatusService;

    @Autowired
    private IEnterpriseJobService enterpriseJobService;

    @Autowired
    private AppResumeMapper appResumeMapper;

    @Autowired
    private ResumePdfStorage resumePdfStorage;

    @Autowired
    private ApplicationStatusService applicationStatusService;

    @Autowired
    private ApplicationStatusMapper applicationStatusMapper;

    @Autowired
    private com.ruoyi.enterprise.service.EntResumeSnapshotService entResumeSnapshotService;

    @Autowired
    private com.ruoyi.enterprise.service.ApplicationStageGateService applicationStageGateService;

    @Autowired
    private com.ruoyi.enterprise.service.ProcessStageInstanceService processStageInstanceService;

    @Override
    public List<Map<String, Object>> listTalents(Long userId, String keyword, String tag,
            String direction, Integer archiveSource, Integer status, Integer pageNum, Integer pageSize)
    {
        return listTalents(userId, keyword, tag, direction, archiveSource, status, pageNum, pageSize,
                new TalentSearchCriteria());
    }

    @Override
    public List<Map<String, Object>> listTalents(Long userId, String keyword, String tag,
            String direction, Integer archiveSource, Integer status, Integer pageNum, Integer pageSize,
            TalentSearchCriteria criteria)
    {
        PageUtils.clearPage();
        if (criteria == null) criteria = new TalentSearchCriteria();
        criteria.validate();
        if (status != null && !isTalentStatus(status)) throw new ServiceException("招聘状态不合法");
        if (archiveSource != null && (archiveSource < 0 || archiveSource > 5)) throw new ServiceException("归档来源不合法");
        if (pageNum == null || pageNum < 1 || pageSize == null || pageSize < 1 || pageSize > 100)
            throw new ServiceException("分页参数不合法");
        Long companyId = requireSearchCompany(userId);
        PageUtils.startPage(pageNum, pageSize);
        try
        {
            return talentPoolMapper.selectFilteredTalentList(companyId, keyword, tag, direction,
                    archiveSource, status, criteria);
        }
        finally { PageUtils.clearPage(); }
    }

    private Long requireSearchCompany(Long userId)
    {
        PageUtils.clearPage();
        if (userId == null) throw new ServiceException("登录已失效");
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null) throw new ServiceException("当前账号未绑定企业");
        return companyId;
    }

    @Override
    public Map<String, Object> getTalentOptions(Long userId)
    {
        Long companyId = requireSearchCompany(userId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("searchFilterVersion", 2);
        result.put("currentCities", talentPoolMapper.selectTalentCities(companyId, "current"));
        result.put("targetCities", talentPoolMapper.selectTalentCities(companyId, "target"));
        result.put("directions", talentPoolMapper.selectTalentDirections(companyId));
        result.put("tags", talentPoolMapper.selectTalentTagNames(companyId));
        return result;
    }

    @Override
    public Map<String, Object> archiveTalent(Long userId, Long talId, Boolean archived)
    {
        Map<String, Object> talent = talentPoolMapper.selectTalentById(resolveCompanyId(userId), talId);
        if (talent == null)
        {
            throw new ServiceException("候选人不存在");
        }
        int source = Boolean.TRUE.equals(archived) ? 3 : 0;
        // 系统归档来源（初筛/笔试/面试淘汰）由状态机写入，手动归档/取消归档都不得覆盖
        int currentSource = talent.get("archiveSource") == null ? 0
                : Integer.parseInt(String.valueOf(talent.get("archiveSource")));
        if (currentSource == 1 || currentSource == 2 || currentSource == 4 || currentSource == 5)
        {
            throw new ServiceException("该候选人已按淘汰流程自动归档，不能手动修改归档状态");
        }
        talentPoolMapper.updateArchiveSource(talId, source);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("talentId", talId);
        result.put("archiveSource", source);
        result.put("message", source == 3 ? "已主动归档" : "已取消归档");
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> updateStatus(Long userId, List<Long> talIds, Integer status)
    {
        Long companyId = resolveCompanyId(userId);
        if (talIds == null || talIds.isEmpty())
        {
            throw new ServiceException("请选择候选人");
        }
        if (status == null || !isTalentStatus(status))
        {
            throw new ServiceException("状态值不合法，仅支持已投递/待面试/已淘汰/已录用");
        }
        // 手动改状态统一走状态机，写入业务原因与操作人日志；已淘汰/已录用为终态，不可改写
        int updated = 0;
        int skipped = 0;
        for (Long talId : talIds)
        {
            // 企业隔离：候选人必须归属当前企业
            if (talentPoolMapper.selectTalentById(companyId, talId) == null)
            {
                skipped++;
                continue;
            }
            if (talStatusService.change(talId, status, MANUAL_ALLOWED_FROM, null, null, "手动调整", userId))
            {
                updated++;
            }
            else
            {
                skipped++;
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("updated", updated);
        result.put("skipped", skipped);
        result.put("status", status);
        result.put("message", skipped == 0
                ? "已更新 " + updated + " 位候选人的状态"
                : "已更新 " + updated + " 位候选人，" + skipped + " 位因终态或状态不允许被跳过");
        return result;
    }

    @Override
    public Map<String, Object> batchTags(Long userId, List<Long> talIds, String tagName, Integer source)
    {
        Long companyId = resolveCompanyId(userId);
        if (talIds == null || talIds.isEmpty())
        {
            throw new ServiceException("请选择候选人");
        }
        if (tagName == null || tagName.trim().isEmpty())
        {
            throw new ServiceException("请填写标签名称");
        }
        int inserted = talentPoolMapper.insertBatchTags(companyId, talIds, tagName.trim(),
                source == null ? 1 : source);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("inserted", inserted);
        result.put("tagName", tagName.trim());
        result.put("message", "已为 " + inserted + " 位候选人添加标签「" + tagName.trim() + "」");
        return result;
    }

    @Override
    @Transactional
    public Map<String, Object> reapplyTalent(Long userId, Long talId, Long positionId)
    {
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> talent = talentPoolMapper.selectTalentById(companyId, talId);
        if (talent == null)
        {
            throw new ServiceException("候选人不存在");
        }
        if (positionId == null)
        {
            throw new ServiceException("请选择转投岗位");
        }
        if (talentPoolMapper.selectPositionInCompany(companyId, positionId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        if (talentPoolMapper.selectApplicationExists(talId, positionId) != null)
        {
            throw new ServiceException("该候选人已投递此岗位");
        }
        Long resumeId = talent.get("resumeId") == null ? null : Long.valueOf(String.valueOf(talent.get("resumeId")));
        if (resumeId == null)
        {
            throw new ServiceException("候选人暂无关联简历，无法转投递");
        }
        // Map 承载本次插入，useGeneratedKeys 精确回填主键 appId，不再用 selectAppId 反查（重复投递下不唯一）
        Map<String, Object> newApplication = new LinkedHashMap<>();
        newApplication.put("talId", talId);
        newApplication.put("positionId", positionId);
        newApplication.put("resumeId", resumeId);
        int inserted = talentPoolMapper.insertApplication(newApplication);
        // 先校验 INSERT 影响行数与 useGeneratedKeys 回填的原始 appId，再做 Long 转换，避免对空值转换的异常路径不清晰
        Object rawAppId = newApplication.get("appId");
        if (inserted <= 0 || rawAppId == null)
        {
            throw new ServiceException("创建投递记录失败，请重试");
        }
        Long newAppId = Long.valueOf(String.valueOf(rawAppId));
        // 与求职者自主投递一致：为该投递创建企业快照，保证企业端读取与 AI 分析基于不可变原件
        Long candidateUserId = talent.get("userId") == null ? null
                : Long.valueOf(String.valueOf(talent.get("userId")));
        if (candidateUserId == null)
        {
            throw new ServiceException("候选人用户信息缺失，无法创建投递快照");
        }
        entResumeSnapshotService.createForApplication(
                newAppId, candidateUserId, talId, companyId, positionId, resumeId);
        // 同步创建流程实例供企业端岗位详情/漏斗/筛选使用
        enterpriseJobService.ensureProcessInstance(companyId, talId, positionId);
        // 转投递是显式重建投递流程：允许从任意状态（含已淘汰/已录用终态）重置为待筛选，并清空旧归档来源
        if (!talStatusService.change(talId, TalStatusService.TAL_NEW,
                List.of(TalStatusService.TAL_NEW, TalStatusService.TAL_SCREENED, TalStatusService.TAL_INTERVIEWING,
                        TalStatusService.TAL_REJECTED, TalStatusService.TAL_OFFERED, TalStatusService.TAL_PENDING_EXAM,
                        TalStatusService.TAL_EXAM_TAKING, TalStatusService.TAL_EXAM_PASSED,
                        TalStatusService.TAL_EXAM_FAILED, TalStatusService.TAL_EXAM_ABSENT),
                positionId, 0, "转投递重置状态", userId))
            throw new ServiceException("候选人状态重置失败，请重试");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("talentId", talId);
        result.put("positionId", positionId);
        result.put("message", "已为候选人创建投递记录，并重置为待筛选");
        return result;
    }

    @Override
    public Map<String, Object> careNotify(Long userId, List<Long> talIds, String title, String content)
    {
        Long companyId = resolveCompanyId(userId);
        if (talIds == null || talIds.isEmpty())
        {
            throw new ServiceException("请选择候选人");
        }
        List<Long> ids = talIds.stream().distinct().toList();
        if (ids.size() > 500)
        {
            throw new ServiceException("单次最多向 500 名候选人发送关怀通知");
        }
        String msgTitle = (title == null || title.trim().isEmpty()) ? "感谢参与，期待再会" : title.trim();
        if (msgTitle.length() > 120)
        {
            msgTitle = msgTitle.substring(0, 120);
        }
        String msgContent = (content == null || content.trim().isEmpty())
                ? "感谢您对本次招聘的关注，很遗憾本次未能与您携手。您的简历已存入我们的人才库，期待未来有合适的机会再与您联系。"
                : content.trim();
        if (msgContent.length() > 2000)
        {
            msgContent = msgContent.substring(0, 2000);
        }
        int sent = 0;
        for (Long talId : ids)
        {
            Map<String, Object> talent = talentPoolMapper.selectTalentById(companyId, talId);
            if (talent == null)
            {
                continue;
            }
            Long receiverId = talent.get("userId") == null ? null : Long.valueOf(String.valueOf(talent.get("userId")));
            if (receiverId == null)
            {
                continue;
            }
            talentPoolMapper.insertCareMessage(receiverId, msgTitle, msgContent);
            sent++;
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("sent", sent);
        result.put("message", "已发送 " + sent + " 条关怀通知");
        return result;
    }

    @Override
    public Map<String, Object> getTalentDetail(Long userId, Long talId)
    {
        Map<String, Object> talent = talentPoolMapper.selectTalentById(resolveCompanyId(userId), talId);
        if (talent == null)
        {
            throw new ServiceException("候选人不存在");
        }
        Long resumeId = talent.get("resumeId") == null ? null : Long.valueOf(String.valueOf(talent.get("resumeId")));
        Map<String, Object> result = new LinkedHashMap<>(talent);
        result.put("tags", talentPoolMapper.selectTalentTags(talId));
        if (resumeId != null)
        {
            result.put("educationCount", talentPoolMapper.countEducation(resumeId));
            result.put("workCount", talentPoolMapper.countWork(resumeId));
            result.put("projectCount", talentPoolMapper.countProject(resumeId));
            result.put("skillCount", talentPoolMapper.countSkill(resumeId));
        }
        return result;
    }

    @Override
    public Map<String, Object> getTalentResume(Long userId, Long talId)
    {
        Map<String, Object> talent = talentPoolMapper.selectTalentById(resolveCompanyId(userId), talId);
        if (talent == null)
        {
            throw new ServiceException("候选人不存在");
        }
        Long resumeId = talent.get("resumeId") == null ? null : Long.valueOf(String.valueOf(talent.get("resumeId")));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("talentId", talent.get("talentId"));
        result.put("name", talent.get("name"));
        result.put("phone", talent.get("phone"));
        result.put("email", talent.get("email"));
        result.put("jobDirection", talent.get("jobDirection"));

        List<Map<String, Object>> educationList = new ArrayList<>();
        List<Map<String, Object>> workList = new ArrayList<>();
        List<Map<String, Object>> projectList = new ArrayList<>();
        List<Map<String, Object>> skillList = new ArrayList<>();
        if (resumeId != null)
        {
            educationList = talentPoolMapper.selectEducation(resumeId);
            workList = talentPoolMapper.selectWork(resumeId);
            projectList = talentPoolMapper.selectProject(resumeId);
            skillList = talentPoolMapper.selectSkill(resumeId);
        }
        result.put("educationList", educationList);
        result.put("workList", workList);
        result.put("projectList", projectList);
        result.put("skills", skillList);

        // UC-02 步骤5：完整度检查（标记缺失的关键字段）
        List<String> missingFields = new ArrayList<>();
        if (talent.get("phone") == null || String.valueOf(talent.get("phone")).isEmpty())
        {
            missingFields.add("手机号");
        }
        if (talent.get("email") == null || String.valueOf(talent.get("email")).isEmpty())
        {
            missingFields.add("邮箱");
        }
        if (educationList.isEmpty())
        {
            missingFields.add("教育经历");
        }
        if (workList.isEmpty())
        {
            missingFields.add("工作经历");
        }
        if (skillList.isEmpty())
        {
            missingFields.add("技能标签");
        }
        int filled = 5 - missingFields.size();
        result.put("integrity", filled * 20);
        result.put("missingFields", missingFields);
        result.put("fileName", resumeFileName(resumeId));
        // 无岗位上下文：此处为人才库当前简历，不等同于某岗位投递原件，前端须明确区分
        result.put("resumeScope", "current_talent_resume");
        result.put("resumeScopeLabel", "人才库当前简历（非岗位投递原件）");
        return result;
    }

    @Override
    public AppResumePdfDocument getTalentResumePdf(Long userId, Long talId)
    {
        Map<String, Object> talent = talentPoolMapper.selectTalentById(resolveCompanyId(userId), talId);
        if (talent == null)
        {
            throw new ServiceException("候选人不存在");
        }
        Long resumeId = talent.get("resumeId") == null ? null
                : Long.valueOf(String.valueOf(talent.get("resumeId")));
        if (resumeId == null)
        {
            throw new ServiceException("该候选人暂无关联简历");
        }
        Long candidateUserId = talent.get("userId") == null ? null
                : Long.valueOf(String.valueOf(talent.get("userId")));
        if (candidateUserId == null || candidateUserId <= 0)
        {
            throw new ServiceException("候选人账号无效，无法读取原始简历");
        }
        // 不带用户条件的查询仅限此处：已先校验候选人归属本企业，再校验简历归属候选人本人
        AppResume resume = appResumeMapper.selectResumeById(resumeId);
        if (resume == null || !candidateUserId.equals(resume.getUserId()))
        {
            throw new ServiceException("简历不存在或无权访问");
        }
        if (resume.getFilePath() == null || resume.getFilePath().isBlank())
        {
            throw new ServiceException("该简历未保存原始 PDF");
        }
        return new AppResumePdfDocument(resumePdfStorage.readResource(candidateUserId, resume.getFilePath()),
                resume.getFileName());
    }

    /** 读取简历原始附件文件名；无附件或简历不可用时返回 null，不影响结构化数据展示。 */
    private String resumeFileName(Long resumeId)
    {
        if (resumeId == null)
        {
            return null;
        }
        AppResume resume = appResumeMapper.selectResumeById(resumeId);
        return resume == null || resume.getFilePath() == null || resume.getFilePath().isBlank()
                || resume.getFileName() == null || resume.getFileName().isBlank()
                ? null : resume.getFileName();
    }

    @Override
    public List<Map<String, Object>> listApplications(Long userId, Long positionId, Integer status,
            Long talentId, Integer pageNum, Integer pageSize)
    {
        // 新六态：0已投递/1招聘中/2待发Offer/3待确认Offer/4已录用/5未录用
        if (status != null && (status < 0 || status > 5))
        {
            throw new ServiceException("投递状态不合法");
        }
        if (pageNum == null || pageNum < 1 || pageSize == null || pageSize < 1 || pageSize > 100)
            throw new ServiceException("分页参数不合法");
        Long companyId = requireSearchCompany(userId);
        PageUtils.startPage(pageNum, pageSize);
        try
        {
            return talentPoolMapper.selectApplicationList(companyId, positionId, status, talentId);
        }
        finally { PageUtils.clearPage(); }
    }

    @Override
    public List<Map<String, Object>> listApplicationPositions(Long userId)
    {
        return talentPoolMapper.selectApplicationPositions(resolveCompanyId(userId));
    }

    @Override
    public Map<String, Object> getApplicationProcess(Long userId, Long applicationId)
    {
        if (applicationId == null)
        {
            throw new ServiceException("缺少投递ID");
        }
        Long companyId = resolveCompanyId(userId);
        Map<String, Object> header = talentPoolMapper.selectApplicationProcessHeader(companyId, applicationId);
        if (header == null)
        {
            throw new ServiceException("投递不存在或无权访问");
        }
        // 判定结果只来自 JobStageDecisionService，接口不重新实现通过逻辑
        Map<String, Object> evaluation = applicationStageGateService.evaluate(applicationId);
        Map<String, Object> gate = applicationStageGateService.check(applicationId);
        Map<String, Object> progress = asMap(evaluation.get("progress"));
        List<Map<String, Object>> items = asRows(progress.get("rows"));

        Long instanceId = asLong(header.get("instanceId"));
        List<ProcessStageInstance> nodes = instanceId == null ? List.of()
                : processStageInstanceService.listNodes(instanceId);
        Map<Long, List<ProcessStageInstance>> nodesByStage = new LinkedHashMap<>();
        List<Map<String, Object>> nodeViews = new ArrayList<>();
        for (ProcessStageInstance node : nodes)
        {
            if (node.getStageId() != null)
            {
                nodesByStage.computeIfAbsent(node.getStageId(), key -> new ArrayList<>()).add(node);
            }
            nodeViews.add(nodeView(node));
        }
        for (Map<String, Object> item : items)
        {
            Long stageId = asLong(item.get("stageId"));
            List<ProcessStageInstance> stageNodes = stageId == null ? List.of()
                    : nodesByStage.getOrDefault(stageId, List.of());
            item.put("attempts", stageNodes.size());
            ProcessStageInstance latest = stageNodes.isEmpty() ? null
                    : stageNodes.stream().max((left, right) -> Long.compare(
                            left.getId() == null ? 0L : left.getId(),
                            right.getId() == null ? 0L : right.getId())).orElse(null);
            if (latest != null)
            {
                item.put("startAt", formatTime(latest.getStartAt()));
                item.put("endAt", formatTime(latest.getEndAt()));
                item.put("refId", latest.getRefId());
                item.put("nodeResult", latest.getResult());
                item.put("resultNote", latest.getResultNote());
                item.put("nodeStatus", latest.getStatus());
            }
        }

        Integer appStatus = asInt(header.get("appStatus"));
        ApplicationStatus status = ApplicationStatus.fromCode(appStatus);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("applicationId", applicationId);
        result.put("talentId", asLong(header.get("candidateId")));
        result.put("candidateName", header.get("candidateName"));
        result.put("positionId", asLong(header.get("positionId")));
        result.put("positionTitle", header.get("positionTitle"));
        result.put("positionCity", header.get("positionCity"));
        result.put("appStatus", appStatus);
        result.put("appStatusLabel", status == null ? null : status.getLabel());
        result.put("appliedAt", header.get("appliedAt"));
        result.put("instanceId", instanceId);
        result.put("templateId", asLong(header.get("templateId")));
        result.put("templateName", header.get("templateName"));
        result.put("templateVersion", header.get("templateVersion"));
        result.put("currentStage", header.get("currentStage"));
        result.put("progress", progress);
        result.put("gate", gate);
        result.put("items", items);
        result.put("nodes", nodeViews);
        Map<String, Object> offer = new LinkedHashMap<>();
        offer.put("offerId", asLong(header.get("offerId")));
        offer.put("status", asInt(header.get("offerStatus")));
        result.put("offer", offer);
        return result;
    }

    private Map<String, Object> nodeView(ProcessStageInstance node)
    {
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("nodeId", node.getId());
        view.put("stageId", node.getStageId());
        view.put("nodeName", node.getNodeName());
        view.put("nodeType", node.getNodeType());
        view.put("round", node.getRound());
        view.put("status", node.getStatus());
        view.put("result", node.getResult());
        view.put("resultNote", node.getResultNote());
        view.put("refId", node.getRefId());
        view.put("startAt", formatTime(node.getStartAt()));
        view.put("endAt", formatTime(node.getEndAt()));
        return view;
    }

    private String formatTime(java.time.LocalDateTime time)
    {
        return time == null ? null : time.format(java.time.format.DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"));
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> asMap(Object value)
    {
        return value instanceof Map ? (Map<String, Object>) value : new LinkedHashMap<>();
    }

    @SuppressWarnings("unchecked")
    private List<Map<String, Object>> asRows(Object value)
    {
        List<Map<String, Object>> rows = new ArrayList<>();
        if (value instanceof List)
        {
            for (Object item : (List<?>) value)
            {
                if (item instanceof Map) rows.add((Map<String, Object>) item);
            }
        }
        return rows;
    }

    private Long asLong(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.longValue();
        try { return Long.valueOf(String.valueOf(value).trim()); }
        catch (NumberFormatException ignored) { return null; }
    }

    private Integer asInt(Object value)
    {
        if (value == null) return null;
        if (value instanceof Number number) return number.intValue();
        try { return Integer.valueOf(String.valueOf(value).trim()); }
        catch (NumberFormatException ignored) { return null; }
    }

    @Override
    public Map<String, Object> updateApplicationStatus(Long userId, List<Long> applicationIds,
            Integer status, String endReason)
    {
        Long companyId = resolveCompanyId(userId);
        ApplicationStatus target = ApplicationStatus.fromCode(status);
        if (target == null)
        {
            throw new ServiceException("投递状态不合法");
        }
        if (applicationIds == null || applicationIds.isEmpty())
        {
            throw new ServiceException("请选择要更新的投递");
        }
        // 逐条经状态机：合法流转、终态保护、终止原因校验、日志与流程实例收尾统一由状态机承担
        ApplicationEndReason reason = null;
        if (target == ApplicationStatus.NOT_HIRED)
        {
            reason = ApplicationEndReason.fromCode(endReason);
            if (reason == null) reason = ApplicationEndReason.HR_REJECTED;
        }
        int updated = 0;
        List<Long> skipped = new ArrayList<>();
        for (Long applicationId : applicationIds)
        {
            try
            {
                // 跨企业越权防护：投递必须属于当前企业
                if (applicationId == null
                        || talentPoolMapper.countOwnedApplicationByCompany(companyId, applicationId) == 0)
                {
                    skipped.add(applicationId);
                    continue;
                }
                if (target == ApplicationStatus.NOT_HIRED)
                {
                    applicationStatusService.terminate(applicationId, reason, userId,
                            ApplicationStatusService.SOURCE_HR, "HR 批量更新投递状态");
                }
                else
                {
                    applicationStatusService.transition(applicationId, target, userId,
                            ApplicationStatusService.SOURCE_HR, null, "HR 批量更新投递状态");
                }
                updated++;
            }
            catch (ServiceException error)
            {
                // 终态/非法流转/并发冲突的行跳过，不影响其余投递
                skipped.add(applicationId);
            }
        }
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("updated", updated);
        result.put("skipped", skipped);
        result.put("message", "已更新 " + updated + " 条投递的状态"
                + (skipped.isEmpty() ? "" : "，" + skipped.size() + " 条因终态或非法流转跳过"));
        return result;
    }

    @Override
    public Map<String, Object> terminateApplication(Long userId, Long candidateId,
            Long positionId, Long applicationId, String endReason)
    {
        Long companyId = resolveCompanyId(userId);
        if (candidateId == null || positionId == null)
        {
            throw new ServiceException("候选人或岗位信息缺失，无法淘汰");
        }
        // 当前投递ID由调用方明确传入，禁止用 LIMIT 1 无 ORDER BY 反查猜测
        if (applicationId == null || applicationId <= 0)
        {
            throw new ServiceException("缺少当前投递ID，无法淘汰");
        }
        // 跨企业越权防护：投递必须属于当前企业
        if (talentPoolMapper.countOwnedApplicationByCompany(companyId, applicationId) == 0)
        {
            throw new ServiceException("投递不存在或无权访问");
        }
        ApplicationEndReason reason = ApplicationEndReason.fromCode(endReason);
        if (reason == null)
        {
            reason = ApplicationEndReason.HR_REJECTED;
        }
        applicationStatusService.terminate(applicationId, reason, userId,
                ApplicationStatusService.SOURCE_HR, "HR 主动淘汰（企业端快捷操作）");
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("applicationId", applicationId);
        result.put("endReason", reason.getCode());
        result.put("message", "已终止该投递为未录用（" + reason.getLabel() + "）");
        return result;
    }

    @Override
    public Map<String, Object> getUnscreenedPositions(Long userId)
    {
        Long companyId = resolveCompanyId(userId);
        List<Map<String, Object>> rows = talentPoolMapper.selectUnscreenedPositions(companyId);
        Integer candidateCount = talentPoolMapper.selectUnscreenedCandidateCount(companyId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("rows", rows);
        result.put("positionCount", rows.size());
        result.put("candidateCount", candidateCount == null ? 0 : candidateCount);
        return result;
    }

    @Override
    public List<Map<String, Object>> listUnscreenedApplicants(Long userId, Long positionId, String keyword,
            Integer pageNum, Integer pageSize)
    {
        if (pageNum == null || pageNum < 1 || pageSize == null || pageSize < 1 || pageSize > 100)
        {
            throw new ServiceException("分页参数不合法");
        }
        Long companyId = resolveCompanyId(userId);
        PageUtils.startPage(pageNum, pageSize);
        try
        {
            return talentPoolMapper.selectUnscreenedApplicants(companyId, positionId, keyword);
        }
        finally
        {
            PageUtils.clearPage();
        }
    }

    @Override
    public Map<String, Object> screenUnscreenedPosition(Long userId, Long positionId)
    {
        if (positionId == null)
        {
            throw new ServiceException("请先选择要初筛的岗位");
        }
        Long companyId = resolveCompanyId(userId);
        if (talentPoolMapper.selectPositionOfCompany(positionId, companyId) == null)
        {
            throw new ServiceException("岗位不存在或无权访问");
        }
        return screeningService.screenPendingApplications(userId, positionId);
    }

    /** 解析当前用户所属公司；未绑定企业时拒绝访问，禁止回落默认公司造成跨租户越权 */
    private Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("当前账号未绑定企业");
        }
        return companyId;
    }

    /** 人才库列表按投递全局状态（新六态）筛选：0已投递/1招聘中/2待发Offer/3待确认Offer/4已录用/5未录用 */
    private boolean isTalentStatus(int status)
    {
        return status >= 0 && status <= 5;
    }

    /** 手动改状态允许的起始状态：已淘汰(3)/已录用(4)为终态，不可改写 */
    private static final List<Integer> MANUAL_ALLOWED_FROM = List.of(
            TalStatusService.TAL_NEW, TalStatusService.TAL_SCREENED, TalStatusService.TAL_INTERVIEWING,
            TalStatusService.TAL_PENDING_EXAM, TalStatusService.TAL_EXAM_TAKING, TalStatusService.TAL_EXAM_PASSED,
            TalStatusService.TAL_EXAM_FAILED, TalStatusService.TAL_EXAM_ABSENT, TalStatusService.TAL_PENDING_OFFER);
}
