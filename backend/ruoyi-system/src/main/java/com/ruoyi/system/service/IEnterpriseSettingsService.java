package com.ruoyi.system.service;

import java.util.List;
import java.util.Map;

/**
 * 企业系统设置 服务层（模板/部门/集成/成员）
 *
 * @author ruoyi
 */
public interface IEnterpriseSettingsService
{
    /** 解析当前用户所属公司（未绑定默认公司1） */
    public Long resolveCompanyId(Long userId);

    /** 解析当前用户所属公司（未绑定直接报错，不回落默认公司） */
    public Long requireCompanyId(Long userId);

    public List<Map<String, Object>> listTemplates(Long companyId);

    public int saveTemplate(Long companyId, Long id, String title, String content, Integer channel, Integer status);

    public int removeTemplate(Long companyId, Long id);

    public Map<String, Object> deptOverview(Long companyId);

    public int saveDept(Long companyId, Long id, Long parentId, String deptName, String leader, Integer orderNum, Integer status);

    public void removeDept(Long companyId, Long id);

    public List<Map<String, Object>> listMembers(Long companyId);

    public int changeMemberRole(Long companyId, Long userId, Long roleId);

    public int changeMemberStatus(Long companyId, Long userId, boolean enabled);

    public Map<String, Object> inviteMember(Long companyId, String userName, String nickName, String email, String dept, Long roleId);

    /** 企业成员绑定/加入申请列表 */
    public List<Map<String, Object>> listBindings(Long companyId, Integer status);

    /** 企业管理员审批加入申请：1通过 2拒绝 */
    public int auditBinding(Long companyId, Long actorId, Long bndId, Integer status);

    /** 当前企业对外展示信息（求职者企业主页同源字段） */
    public Map<String, Object> companyInfo(Long companyId);

    /** 更新当前企业对外展示信息，返回最新企业信息 */
    public Map<String, Object> updateCompanyInfo(Long companyId, Map<String, Object> form);

    /** 笔试 AI 解析策略：关闭时优先复用数据库已有解析，打开时强制重新生成。 */
    public Map<String, Object> examAnalysisSettings(Long companyId);

    public Map<String, Object> updateExamAnalysisSettings(Long companyId, boolean forceRegenerate);

    public Map<String, Object> updateExamAnalysisSettings(Long companyId, boolean forceRegenerate,
            String screeningAnalysisMode);

    /** 企业级通过分默认比例：AI、笔试、面试；岗位通过分设置「恢复默认」使用。 */
    public Map<String, Object> passScoreDefaults(Long companyId);

    public Map<String, Object> updatePassScoreDefaults(Long companyId, Map<String, Object> body);
}
