package com.ruoyi.system.service.impl;

import java.security.SecureRandom;
import java.util.Date;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.enterprise.util.PassScoreDefaultsSupport;
import com.ruoyi.system.mapper.DashboardMapper;
import com.ruoyi.system.mapper.CompanyMapper;
import com.ruoyi.system.mapper.EnterpriseSettingsMapper;
import com.ruoyi.system.service.IEnterpriseSettingsService;
import com.ruoyi.system.service.IInterviewNotificationService;

/**
 * 企业系统设置 服务实现
 *
 * @author ruoyi
 */
@Service
public class EnterpriseSettingsServiceImpl implements IEnterpriseSettingsService
{
    private static final String EXAM_FORCE_REGENERATE = "enterprise.exam.analysis.force-regenerate";
    private static final String SCREENING_ANALYSIS_MODE = "enterprise.screening.analysis.mode";
    private static final String PASS_SCORE_DEFAULTS = "enterprise.pass-score.defaults";

    private static final SecureRandom RANDOM = new SecureRandom();
    @Autowired
    private EnterpriseSettingsMapper settingsMapper;

    @Autowired
    private DashboardMapper dashboardMapper;
    @Autowired private EnterpriseMemberRoleService memberRoles;
    @Autowired private IInterviewNotificationService interviewNotifications;
    @Autowired private CompanyMapper companyMapper;

    @Override
    public Long resolveCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        return companyId == null ? 1L : companyId;
    }

    @Override
    public Long requireCompanyId(Long userId)
    {
        Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
        if (companyId == null)
        {
            throw new ServiceException("请先完成企业绑定", 403);
        }
        return companyId;
    }

    @Override
    public List<Map<String, Object>> listTemplates(Long companyId)
    {
        interviewNotifications.ensureDefaultTemplates(companyId);
        return settingsMapper.selectTemplates(companyId);
    }

    @Override
    public int saveTemplate(Long companyId, Long id, String title, String content, Integer channel, Integer status)
    {
        if (StringUtils.isEmpty(title) || StringUtils.isEmpty(content))
        {
            throw new ServiceException("模板标题与内容不能为空");
        }
        if (id == null)
        {
            String code = "custom_" + new Date().getTime();
            return settingsMapper.insertTemplate(companyId, code, title, content, channel == null ? 1 : channel);
        }
        return settingsMapper.updateTemplate(id, companyId, title, content, channel == null ? 1 : channel, status == null ? 1 : status);
    }

    @Override
    public int removeTemplate(Long companyId, Long id)
    {
        Map<String, Object> template = settingsMapper.selectTemplateById(id, companyId);
        String code = template == null ? null : String.valueOf(template.get("code"));
        if (code != null && (code.startsWith("interview_invite") || code.startsWith("interview_remind")))
        {
            throw new ServiceException("面试通知/提醒为系统模板，不能删除；可停用或修改内容");
        }
        return settingsMapper.deleteTemplate(id, companyId);
    }

    @Override
    public Map<String, Object> deptOverview(Long companyId)
    {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("depts", settingsMapper.selectDepts(companyId));
        result.put("deptCount", settingsMapper.countDepts(companyId));
        result.put("memberCount", settingsMapper.countMembers(companyId));
        result.put("positionCount", settingsMapper.countActivePositions(companyId));
        return result;
    }

    @Override
    public int saveDept(Long companyId, Long id, Long parentId, String deptName, String leader, Integer orderNum, Integer status)
    {
        if (StringUtils.isEmpty(deptName))
        {
            throw new ServiceException("部门名称不能为空");
        }
        if (id == null)
        {
            return settingsMapper.insertDept(companyId, parentId == null ? 0L : parentId, deptName, leader, orderNum == null ? 0 : orderNum);
        }
        return settingsMapper.updateDept(id, companyId, deptName, leader, orderNum == null ? 0 : orderNum, status == null ? 1 : status);
    }

    @Override
    public void removeDept(Long companyId, Long id)
    {
        if (settingsMapper.countDeptChildren(id) > 0)
        {
            throw new ServiceException("该部门存在子部门，请先删除子部门");
        }
        if (settingsMapper.countDeptMembers(id, companyId) > 0)
        {
            throw new ServiceException("该部门下仍有成员，无法删除");
        }
        settingsMapper.deleteDept(id, companyId);
    }

    @Override
    public List<Map<String, Object>> listMembers(Long companyId)
    {
        return settingsMapper.selectMembers(companyId);
    }

    @Override
    @Transactional
    public int changeMemberRole(Long companyId, Long userId, Long roleId)
    {
        memberRoles.save(companyId, SecurityUtils.getUserId(), userId,
                new com.ruoyi.system.domain.EnterpriseRoleEdit(roleId, null, null));
        return 1;
    }

    @Override
    public int changeMemberStatus(Long companyId, Long userId, boolean enabled)
    {
        return settingsMapper.updateUserStatus(userId, companyId, enabled ? "0" : "1");
    }

    @Override
    @Transactional
    public Map<String, Object> inviteMember(Long companyId, String userName, String nickName, String email, String dept, Long roleId)
    {
        if (StringUtils.isEmpty(userName) || StringUtils.isEmpty(nickName))
        {
            throw new ServiceException("登录账号与姓名不能为空");
        }
        if (settingsMapper.selectUserIdByName(userName) != null)
        {
            throw new ServiceException("登录账号已存在");
        }
        memberRoles.validateInvitation(companyId, SecurityUtils.getUserId(), roleId);
        String initPassword = "Recruit@" + (100000 + RANDOM.nextInt(900000));
        settingsMapper.insertUser(userName, nickName, email, SecurityUtils.encryptPassword(initPassword));
        Long userId = settingsMapper.selectUserIdByName(userName);
        settingsMapper.insertBinding(userId, companyId, StringUtils.isEmpty(dept) ? "未分配" : dept);
        memberRoles.assignInvitation(companyId, userId, roleId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("userId", userId);
        result.put("initPassword", initPassword);
        return result;
    }

    @Override
    public List<Map<String, Object>> listBindings(Long companyId, Integer status)
    {
        return companyMapper.selectCompanyBindings(companyId, status);
    }

    @Override
    @Transactional
    public int auditBinding(Long companyId, Long actorId, Long bndId, Integer status)
    {
        if (status == null || (status != 1 && status != 2))
        {
            throw new ServiceException("审核状态无效");
        }
        memberRoles.requireManager(companyId, actorId);
        int rows = companyMapper.updateBindingAudit(bndId, companyId, status, actorId);
        if (rows == 0)
        {
            throw new ServiceException("该申请已处理或不存在");
        }
        return rows;
    }

    @Override
    public Map<String, Object> companyInfo(Long companyId)
    {
        Map<String, Object> company = settingsMapper.selectOwnCompany(companyId);
        if (company == null)
        {
            throw new ServiceException("企业信息不存在，请先完成企业绑定");
        }
        return company;
    }

    @Override
    @Transactional
    public Map<String, Object> updateCompanyInfo(Long companyId, Map<String, Object> form)
    {
        if (form == null)
        {
            throw new ServiceException("请填写企业信息");
        }
        String name = cleanField(form.get("name"), 100);
        if (StringUtils.isEmpty(name))
        {
            throw new ServiceException("企业名称不能为空");
        }
        String industry = cleanField(form.get("industry"), 50);
        String size = cleanField(form.get("size"), 20);
        String city = cleanField(form.get("city"), 1000);
        String address = cleanField(form.get("address"), 200);
        String website = cleanField(form.get("website"), 255);
        String intro = cleanField(form.get("intro"), 4000);
        String logoUrl = cleanField(form.get("logoUrl"), 255);
        String licenseUrl = cleanField(form.get("licenseUrl"), 255);
        if (settingsMapper.selectOwnCompany(companyId) == null)
        {
            throw new ServiceException("企业信息不存在，请先完成企业绑定");
        }
        try
        {
            if (settingsMapper.updateOwnCompany(companyId, name, industry, size, city, address, website, intro, logoUrl, licenseUrl) != 1)
            {
                throw new ServiceException("企业信息保存失败，请稍后重试");
            }
        }
        catch (org.springframework.dao.DataIntegrityViolationException e)
        {
            throw new ServiceException("企业名称已被使用或内容不合法，请核对后重试");
        }
        return companyInfo(companyId);
    }

    private String cleanField(Object value, int maxLength)
    {
        if (value == null)
        {
            return null;
        }
        String text = value.toString().trim();
        if (text.isEmpty())
        {
            return null;
        }
        if (text.length() > maxLength)
        {
            throw new ServiceException("字段长度超过限制（" + maxLength + " 字）");
        }
        return text;
    }

    @Override
    public Map<String, Object> examAnalysisSettings(Long companyId)
    {
        String value = settingsMapper.selectConfigValue(configKey(companyId));
        boolean force = "true".equalsIgnoreCase(value) || "1".equals(value);
        String screeningMode = settingsMapper.selectConfigValue(screeningModeKey(companyId));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("forceRegenerate", force);
        result.put("screeningAnalysisMode", normalizeScreeningMode(screeningMode));
        return result;
    }

    @Override
    public Map<String, Object> updateExamAnalysisSettings(Long companyId, boolean forceRegenerate)
    {
        return updateExamAnalysisSettings(companyId, forceRegenerate, null);
    }

    @Override
    public Map<String, Object> updateExamAnalysisSettings(Long companyId, boolean forceRegenerate,
            String screeningAnalysisMode)
    {
        String key = configKey(companyId);
        String value = Boolean.toString(forceRegenerate);
        if (settingsMapper.selectConfigValue(key) == null)
        {
            settingsMapper.insertConfig("笔试 AI 解析策略", key, value);
        }
        else
        {
            settingsMapper.updateConfigValue(key, value);
        }
        if (screeningAnalysisMode != null)
        {
            String mode = normalizeScreeningMode(screeningAnalysisMode);
            String modeKey = screeningModeKey(companyId);
            if (settingsMapper.selectConfigValue(modeKey) == null)
            {
                settingsMapper.insertConfig("人岗匹配分析策略", modeKey, mode);
            }
            else
            {
                settingsMapper.updateConfigValue(modeKey, mode);
            }
        }
        return examAnalysisSettings(companyId);
    }

    @Override
    public Map<String, Object> passScoreDefaults(Long companyId)
    {
        String key = passScoreDefaultsKey(companyId);
        Map<String, Integer> values = PassScoreDefaultsSupport.parse(
                settingsMapper.selectConfigValue(key));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put(PassScoreDefaultsSupport.AI, values.get(PassScoreDefaultsSupport.AI));
        result.put(PassScoreDefaultsSupport.EXAM, values.get(PassScoreDefaultsSupport.EXAM));
        result.put(PassScoreDefaultsSupport.INTERVIEW,
                values.get(PassScoreDefaultsSupport.INTERVIEW));
        return result;
    }

    @Override
    public Map<String, Object> updatePassScoreDefaults(Long companyId, Map<String, Object> body)
    {
        String key = passScoreDefaultsKey(companyId);
        Map<String, Integer> current = PassScoreDefaultsSupport.parse(
                settingsMapper.selectConfigValue(key));
        Map<String, Integer> values = PassScoreDefaultsSupport.apply(current, body);
        String json = PassScoreDefaultsSupport.toJson(values);
        if (settingsMapper.selectConfigValue(key) == null)
        {
            settingsMapper.insertConfig("招聘通过分默认比例", key, json);
        }
        else
        {
            settingsMapper.updateConfigValue(key, json);
        }
        return passScoreDefaults(companyId);
    }

    private String passScoreDefaultsKey(Long companyId)
    {
        return PASS_SCORE_DEFAULTS + "." + (companyId == null ? 1L : companyId);
    }

    private String configKey(Long companyId)
    {
        return EXAM_FORCE_REGENERATE + "." + (companyId == null ? 1L : companyId);
    }

    private String screeningModeKey(Long companyId)
    {
        return SCREENING_ANALYSIS_MODE + "." + (companyId == null ? 1L : companyId);
    }

    private String normalizeScreeningMode(String value)
    {
        return "full".equalsIgnoreCase(value) ? "full" : "incremental";
    }
}
