package com.ruoyi.web.controller.system;

import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.system.service.IEnterpriseSettingsService;
import com.ruoyi.system.domain.EnterpriseRoleEdit;
import com.ruoyi.system.service.impl.EnterpriseMemberRoleService;
import com.ruoyi.framework.web.service.TokenService;
import org.springframework.transaction.annotation.Transactional;

/**
 * 企业系统设置（通知模板/组织架构/面试集成/用户权限）
 *
 * @author ruoyi
 */
@RestController
@RequestMapping("/system/enterprise/settings")
public class EnterpriseSettingsController extends BaseController
{
    @Autowired
    private IEnterpriseSettingsService settingsService;
    @Autowired private EnterpriseMemberRoleService memberRoles;
    @Autowired private TokenService tokenService;

    private Long companyId()
    {
        return settingsService.resolveCompanyId(getUserId());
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

    private Integer asInt(Object v)
    {
        Long l = asLong(v);
        return l == null ? null : l.intValue();
    }

    // ==================== 通知模板 ====================

    @GetMapping("/templates")
    public AjaxResult templates()
    {
        return success(settingsService.listTemplates(companyId()));
    }

    @PostMapping("/templates")
    public AjaxResult addTemplate(@RequestBody Map<String, Object> body)
    {
        settingsService.saveTemplate(companyId(), null, str(body, "title"), str(body, "content"),
                asInt(body.get("channel")), null);
        return success();
    }

    @PutMapping("/templates/{id}")
    public AjaxResult editTemplate(@PathVariable Long id, @RequestBody Map<String, Object> body)
    {
        settingsService.saveTemplate(companyId(), id, str(body, "title"), str(body, "content"),
                asInt(body.get("channel")), asInt(body.get("status")));
        return success();
    }

    @DeleteMapping("/templates/{id}")
    public AjaxResult removeTemplate(@PathVariable Long id)
    {
        return toAjax(settingsService.removeTemplate(companyId(), id));
    }

    // ==================== 组织架构 ====================

    @GetMapping("/depts")
    public AjaxResult depts()
    {
        return success(settingsService.deptOverview(companyId()));
    }

    @PostMapping("/depts")
    public AjaxResult addDept(@RequestBody Map<String, Object> body)
    {
        settingsService.saveDept(companyId(), null, asLong(body.get("parentId")), str(body, "name"),
                str(body, "leader"), asInt(body.get("orderNum")), null);
        return success();
    }

    @PutMapping("/depts/{id}")
    public AjaxResult editDept(@PathVariable Long id, @RequestBody Map<String, Object> body)
    {
        settingsService.saveDept(companyId(), id, asLong(body.get("parentId")), str(body, "name"),
                str(body, "leader"), asInt(body.get("orderNum")), asInt(body.get("status")));
        return success();
    }

    @DeleteMapping("/depts/{id}")
    public AjaxResult removeDept(@PathVariable Long id)
    {
        settingsService.removeDept(companyId(), id);
        return success();
    }

    // ==================== 用户权限 ====================

    @GetMapping("/members")
    public AjaxResult members()
    {
        return success(settingsService.listMembers(memberRoles.companyForUser(getUserId())));
    }

    @GetMapping("/member-roles")
    public AjaxResult memberRoles()
    {
        return success(memberRoles.catalog(memberRoles.companyForUser(getUserId()), getUserId()));
    }

    @PutMapping("/members/{userId}/role-config")
    @Transactional
    public AjaxResult saveRoleConfiguration(@PathVariable Long userId, @RequestBody EnterpriseRoleEdit edit)
    {
        Map<String, Object> result = memberRoles.save(memberRoles.companyForUser(getUserId()), getUserId(), userId, edit);
        if (Boolean.TRUE.equals(result.get("permissionsChanged"))) tokenService.invalidateUserTokens(userId);
        return success(result);
    }

    @PutMapping("/members/{userId}/role")
    @Transactional
    public AjaxResult changeRole(@PathVariable Long userId, @RequestBody Map<String, Object> body)
    {
        Map<String, Object> result = memberRoles.save(memberRoles.companyForUser(getUserId()), getUserId(), userId,
                new EnterpriseRoleEdit(asLong(body.get("roleId")), null, null));
        if (Boolean.TRUE.equals(result.get("permissionsChanged"))) tokenService.invalidateUserTokens(userId);
        return success(result);
    }

    @PutMapping("/members/{userId}/status")
    public AjaxResult changeStatus(@PathVariable Long userId, @RequestBody Map<String, Object> body)
    {
        boolean enabled = Boolean.TRUE.equals(body.get("enabled"));
        return toAjax(settingsService.changeMemberStatus(memberRoles.companyForUser(getUserId()), userId, enabled));
    }

    @PostMapping("/members/invite")
    public AjaxResult invite(@RequestBody Map<String, Object> body)
    {
        Map<String, Object> result = settingsService.inviteMember(memberRoles.companyForUser(getUserId()), str(body, "userName"),
                str(body, "nickName"), str(body, "email"), str(body, "dept"), asLong(body.get("roleId")));
        return success(result);
    }

    // ==================== 加入申请审批 ====================

    @GetMapping("/bindings")
    public AjaxResult bindings(@RequestParam(value = "status", required = false) Integer status)
    {
        return success(settingsService.listBindings(memberRoles.companyForUser(getUserId()), status));
    }

    @PutMapping("/bindings/{bndId}/status")
    public AjaxResult auditBinding(@PathVariable Long bndId, @RequestBody Map<String, Object> body)
    {
        Long companyId = memberRoles.companyForUser(getUserId());
        return toAjax(settingsService.auditBinding(companyId, getUserId(), bndId, asInt(body.get("status"))));
    }

    // ==================== 企业信息 ====================

    @GetMapping("/company")
    public AjaxResult company()
    {
        // 企业资料归属严格校验，未绑定账号不回落默认公司
        return success(settingsService.companyInfo(settingsService.requireCompanyId(getUserId())));
    }

    @PutMapping("/company")
    public AjaxResult saveCompany(@RequestBody Map<String, Object> body)
    {
        return success(settingsService.updateCompanyInfo(settingsService.requireCompanyId(getUserId()), body));
    }

    // ==================== 绗旇瘯 AI 瑙ｆ瀽绛栫暐 ====================

    @GetMapping("/integrations")
    public AjaxResult integrations()
    {
        return success(settingsService.examAnalysisSettings(companyId()));
    }

    @PutMapping("/integrations")
    public AjaxResult saveIntegrations(@RequestBody Map<String, Object> body)
    {
        Long companyId = companyId();
        Map<String, Object> current = settingsService.examAnalysisSettings(companyId);
        boolean force = body != null && body.containsKey("forceRegenerate")
                ? Boolean.TRUE.equals(body.get("forceRegenerate"))
                : Boolean.TRUE.equals(current.get("forceRegenerate"));
        Object rawMode = body == null ? null : body.get("screeningAnalysisMode");
        String mode = rawMode == null ? null : String.valueOf(rawMode);
        return success(settingsService.updateExamAnalysisSettings(companyId, force, mode));
    }

    @GetMapping("/pass-defaults")
    public AjaxResult passScoreDefaults()
    {
        return success(settingsService.passScoreDefaults(companyId()));
    }

    @PutMapping("/pass-defaults")
    public AjaxResult savePassScoreDefaults(@RequestBody Map<String, Object> body)
    {
        return success(settingsService.updatePassScoreDefaults(companyId(), body));
    }

    private String str(Map<String, Object> body, String key)
    {
        Object v = body.get(key);
        return v == null ? null : v.toString();
    }
}
