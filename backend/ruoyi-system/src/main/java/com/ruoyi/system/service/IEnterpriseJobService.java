package com.ruoyi.system.service;

import java.util.List;
import java.util.Map;

/**
 * 企业端岗位管理 服务层
 *
 * @author ruoyi
 */
public interface IEnterpriseJobService
{
    /**
     * 严格解析当前用户所属公司；未绑定企业抛 403（管理员无绑定时保留演示企业 1）
     */
    public Long requireCompanyId(Long userId);

    /**
     * 分页查询指定公司岗位（keyword/dept/status 过滤）
     */
    public List<Map<String, Object>> selectJobList(Long companyId, String keyword, String dept, Integer status,
            Boolean draftOnly);

    /**
     * 当前用户公司岗位部门选项
     */
    public List<String> selectJobDepartments(Long userId);

    /**
     * 切换岗位状态（0下线/1在招/2暂停）
     */
    public int changeJobStatus(Long userId, Long posId, Integer status);

    /**
     * 新增岗位，返回岗位信息
     */
    public Map<String, Object> createJob(Long userId, Map<String, Object> form);

    /** 更新当前企业岗位信息，保留岗位状态及招聘流程。 */
    public Map<String, Object> updateJob(Long userId, Long posId, Map<String, Object> form);

    /**
     * 复制岗位（主体与技能关联复制为草稿，不改动原岗位）
     */
    public Map<String, Object> duplicateJob(Long userId, Long posId);

    /**
     * 删除岗位（任何状态可删，投递、面试、笔试等相关业务数据一并级联删除）
     */
    public Map<String, Object> deleteDraftJob(Long userId, Long posId);

    /** 发布前读取真实企业信息和部门选项。 */
    public Map<String, Object> publishingOptions(Long userId);

    /**
     * 岗位详情聚合（岗位信息+漏斗+候选人+流程阶段）
     */
    public Map<String, Object> jobDetail(Long userId, Long posId);

    /**
     * 岗位流程配置（模板+阶段富字段）
     */
    public Map<String, Object> workflow(Long userId, Long posId);

    /** 岗位综合分阶段权重：AI初筛 + 当前流程可评分阶段。 */
    public Map<String, Object> scoreWeights(Long userId, Long posId);

    /** 保存岗位综合分阶段权重；必须覆盖当前全部评分阶段且合计100%。 */
    public Map<String, Object> saveScoreWeights(Long userId, Long posId, Map<String, Object> body);

    /**
     * 保存岗位流程配置（无模板则创建，有则版本+1 重建阶段）
     */
    public Map<String, Object> saveWorkflow(Long userId, Long posId, String templateName, List<Map<String, Object>> stages);

    /**
     * 确保候选人+岗位存在投递流程实例，返回实例 id。
     * 岗位无模板时先建空模板并绑定；已有实例时幂等返回，不重复创建。
     */
    public Long ensureProcessInstance(Long companyId, Long candidateId, Long positionId);
}
