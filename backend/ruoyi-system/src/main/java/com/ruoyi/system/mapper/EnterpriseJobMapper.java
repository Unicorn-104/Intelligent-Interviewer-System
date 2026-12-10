package com.ruoyi.system.mapper;

import java.util.List;
import java.util.Map;
import org.apache.ibatis.annotations.Param;

/**
 * 企业端岗位管理 数据层
 *
 * @author ruoyi
 */
public interface EnterpriseJobMapper
{
    /**
     * 按条件查询公司岗位列表（配合 PageHelper 分页）
     */
    public List<Map<String, Object>> selectJobList(@Param("companyId") Long companyId, @Param("keyword") String keyword,
            @Param("dept") String dept, @Param("status") Integer status, @Param("draftOnly") Boolean draftOnly);

    /**
     * 公司下岗位的部门选项
     */
    public List<String> selectJobDepartments(@Param("companyId") Long companyId);

    /**
     * 更新岗位状态（0下线/1在招/2暂停），限本公司
     */
    public int updateJobStatus(@Param("posId") Long posId, @Param("companyId") Long companyId, @Param("status") Integer status);

    /**
     * 新增岗位
     */
    public int insertJob(Map<String, Object> job);

    /** The caller holds the position lock; one first-publication log per position. */
    public int insertFirstPublishLog(@Param("posId") Long posId, @Param("operatorId") Long operatorId);

    public Map<String, Object> selectJobForUpdate(@Param("posId") Long posId, @Param("companyId") Long companyId);

    public int updateJob(Map<String, Object> job);

    /**
     * 物理删除草稿岗位（限本公司）
     */
    public int deleteJob(@Param("posId") Long posId, @Param("companyId") Long companyId);

    public Map<String, Object> selectPublishingCompany(@Param("companyId") Long companyId);

    /**
     * 岗位详情（限本公司）
     */
    public Map<String, Object> selectJobById(@Param("posId") Long posId, @Param("companyId") Long companyId);

    /**
     * 岗位招聘漏斗（按候选人 tal_status 聚合）
     */
    public Map<String, Object> selectJobFunnel(@Param("posId") Long posId);

    /**
     * 岗位候选人列表（含当前阶段名与状态标签）
     */
    public List<Map<String, Object>> selectJobCandidates(@Param("posId") Long posId);

    /**
     * 岗位流程模板阶段列表
     */
    public List<Map<String, Object>> selectJobStages(@Param("posId") Long posId);

    /** 岗位综合分阶段权重 JSON；未配置返回 null。 */
    public Map<String, Object> selectScoreWeightConfig(@Param("posId") Long posId);

    /** 新增或覆盖岗位综合分阶段权重。 */
    public int upsertScoreWeightConfig(@Param("posId") Long posId,
            @Param("configJson") String configJson, @Param("operatorId") Long operatorId);

    /**
     * 查询岗位绑定的流程模板（限本公司）
     */
    public Map<String, Object> selectTemplateByPos(@Param("posId") Long posId, @Param("companyId") Long companyId);

    /**
     * 新建流程模板，返回自增 id
     */
    public int insertTemplate(@Param("companyId") Long companyId, @Param("posId") Long posId, @Param("name") String name);

    /** 新建不可变流程版本。 */
    public int insertTemplateVersion(@Param("companyId") Long companyId, @Param("posId") Long posId,
            @Param("name") String name, @Param("version") String version);

    /**
     * 岗位最新流程模板 id（新建后回查，限本公司）
     */
    public Long selectLatestTemplateIdByPos(@Param("posId") Long posId, @Param("companyId") Long companyId);

    /**
     * 绑定岗位与模板
     */
    public int bindPosTemplate(@Param("posId") Long posId, @Param("companyId") Long companyId, @Param("templateId") Long templateId);

    /**
     * 模板版本号自增
     */
    public int bumpTemplateVersion(@Param("templateId") Long templateId);

    /**
     * 重命名流程模板
     */
    public int renameTemplate(@Param("templateId") Long templateId, @Param("name") String name);

    /**
     * 删除模板下全部阶段
     */
    public int deleteStagesByTemplate(@Param("templateId") Long templateId);

    /**
     * 插入流程阶段
     */
    public int insertStage(@Param("templateId") Long templateId, @Param("name") String name, @Param("type") Integer type,
                           @Param("sortOrder") Integer sortOrder, @Param("required") Integer required,
                           @Param("threshold") Integer threshold, @Param("configJson") String configJson);

    /**
     * 查询模板阶段（含富配置 json）
     */
    public List<Map<String, Object>> selectStagesByTemplate(@Param("templateId") Long templateId);

    /**
     * 候选人+岗位的流程实例（幂等检查）
     */
    public Map<String, Object> selectProcessInstance(@Param("candidateId") Long candidateId, @Param("positionId") Long positionId);

    /**
     * 岗位模板的首个阶段（按排序），无模板或无阶段返回 null
     */
    public Long selectFirstStageIdByPosition(@Param("positionId") Long positionId);

    /**
     * 岗位模板首个阶段的完整信息（id/name/type/order），无阶段返回 null
     */
    public Map<String, Object> selectFirstStageByPosition(@Param("positionId") Long positionId);

    /**
     * 统计岗位下指定阶段的流程节点数；completedOnly=true 时只统计已完成节点
     */
    public int countStageNodes(@Param("positionId") Long positionId,
                               @Param("stageId") Long stageId,
                               @Param("stageType") Integer stageType,
                               @Param("completedOnly") boolean completedOnly);

    /**
     * 将岗位下停留在旧首阶段的流程实例迁移到新模板首阶段
     */
    public int remapStageInstances(@Param("positionId") Long positionId,
                                   @Param("oldStageId") Long oldStageId,
                                   @Param("newStageId") Long newStageId,
                                   @Param("templateId") Long templateId,
                                   @Param("templateVersion") String templateVersion);

    /**
     * 插入投递流程实例；回填自增 pinId 到入参 map
     */
    public int insertProcessInstance(Map<String, Object> instance);

    /**
     * 投递记录回填流程实例 id
     */
    public int updateApplicationInstance(@Param("candidateId") Long candidateId, @Param("positionId") Long positionId, @Param("instanceId") Long instanceId);

    /**
     * 候选人主档回填流程实例 id（已有实例时保持不变）
     */
    public int updateTalentInstanceIfAbsent(@Param("talentId") Long talentId, @Param("instanceId") Long instanceId);

    /**
     * 缺少流程实例的投递记录（历史数据兜底：漏斗与候选人列表以流程实例为来源）
     */
    public List<Map<String, Object>> selectApplicationsMissingInstance(@Param("posId") Long posId);

    /**
     * 将岗位下当前阶段为空的历史实例补到指定模板的首个阶段
     */
    public int repairNullStageInstances(@Param("positionId") Long positionId,
                                        @Param("templateId") Long templateId,
                                        @Param("templateVersion") String templateVersion,
                                        @Param("stageId") Long stageId);

    /**
     * 将岗位下停留在旧模板阶段、且没有任何节点活动的实例迁移到当前模板首阶段
     */
    public int repairStaleStageInstances(@Param("positionId") Long positionId,
                                         @Param("templateId") Long templateId,
                                         @Param("templateVersion") String templateVersion,
                                         @Param("stageId") Long stageId);

    /**
     * 删除岗位前清理无外键约束的 AI 分析结果（按岗位）
     */
    public int deleteAiAnalysisByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理无外键约束的 AI 筛选结果（按岗位）
     */
    public int deleteScreeningResultByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理无外键约束的 AI 筛选任务（按岗位）
     */
    public int deleteScreeningTaskByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理该岗位预约的改期申请（无外键约束）
     */
    public int deleteRescheduleRequestsByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理该岗位面试会话的会议状态（无外键约束）
     */
    public int deleteInterviewMeetingStatesByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理该岗位面试会话的参会人状态（无外键约束）
     */
    public int deleteInterviewParticipantStatesByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理该岗位面试会话的 AI 副驾记录（无外键约束）
     */
    public int deleteInterviewCopilotsByPosition(@Param("posId") Long posId);

    /**
     * 删除岗位前清理该岗位的面试官时段（t_sch_slot.slt_position_id 为 ON DELETE SET NULL，
     * 数据库级联不会删除时段，直接删除否则会残留永久占用的孤儿时段）
     */
    public int deleteSlotsByPosition(@Param("posId") Long posId);

    /**
     * 人才档案保留在公司人才池，仅解除与本岗位流程实例/笔试记录的关联
     */
    public int detachTalentFromPosition(@Param("posId") Long posId);
}
