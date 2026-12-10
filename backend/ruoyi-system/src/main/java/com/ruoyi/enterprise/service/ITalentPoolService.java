package com.ruoyi.enterprise.service;

import java.util.List;
import com.ruoyi.enterprise.domain.TalentSearchCriteria;
import java.util.Map;

/**
 * 企业端 - 人才库服务层
 *
 * <p>依据《业务功能分析》UC-03（人才库简历检索与管理）、
 * UC-02（简历投递与智能解析）。</p>
 *
 * @author enterprise
 */
public interface ITalentPoolService
{
    /**
     * 人才库检索（UC-03）：关键词（姓名/电话）+ 标签 + 岗位方向 + 归档来源 + 流程状态 + 分页
     */
    public List<Map<String, Object>> listTalents(Long userId, String keyword, String tag,
            String direction, Integer archiveSource, Integer status, Integer pageNum, Integer pageSize);

    /** Advanced filters are optional; preserve the original Java entry point above. */
    List<Map<String, Object>> listTalents(Long userId, String keyword, String tag,
            String direction, Integer archiveSource, Integer status, Integer pageNum, Integer pageSize,
            TalentSearchCriteria criteria);

    /**
     * 人才库筛选项（岗位方向选项 + 标签选项）
     */
    public Map<String, Object> getTalentOptions(Long userId);

    /**
     * 主动归档 / 取消归档（tal_archive_source：3-主动归档，0-取消）
     */
    public Map<String, Object> archiveTalent(Long userId, Long talId, Boolean archived);

    /**
     * 批量更新候选人流程状态（tal_status），用于候选人管理的状态管理
     */
    public Map<String, Object> updateStatus(Long userId, List<Long> talIds, Integer status);

    /**
     * UC-03：批量为本企业候选人添加标签（写入 t_tal_tag）
     */
    public Map<String, Object> batchTags(Long userId, List<Long> talIds, String tagName, Integer source);

    /**
     * 一键转投递：为候选人创建投递记录（t_app_record）
     */
    public Map<String, Object> reapplyTalent(Long userId, Long talId, Long positionId);

    /**
     * 落选关怀通知：向选中的候选人批量写入系统消息（t_msg）
     */
    public Map<String, Object> careNotify(Long userId, List<Long> talIds, String title, String content);

    /**
     * 候选人详情（UC-03）：档案 + 标签 + 简历基础信息
     */
    public Map<String, Object> getTalentDetail(Long userId, Long talId);

    /**
     * 简历解析结果（UC-02 步骤4-5）：结构化字段 + 完整度检查
     */
    public Map<String, Object> getTalentResume(Long userId, Long talId);

    /**
     * 查看候选人原始简历 PDF：校验候选人归属本企业、简历归属候选人且已保存附件后，
     * 返回授权文件路径与原始文件名；无附件或未关联时抛出业务提示。
     */
    public com.ruoyi.system.domain.app.AppResumePdfDocument getTalentResumePdf(Long userId, Long talId);

    /**
     * 候选人列表（按投递 t_app_record 一行，状态按投递 + Offer 展示）
     */
    public List<Map<String, Object>> listApplications(Long userId, Long positionId, Integer status,
            Long talentId, Integer pageNum, Integer pageSize);

    /**
     * 候选人列表的岗位下拉选项（本企业有过投递的岗位，去重）
     */
    public List<Map<String, Object>> listApplicationPositions(Long userId);

    /**
     * 投递维度阶段通过详情：复用 JobStageDecisionService 的判定结果，
     * 返回 progress（淘汰/通过数/当前阶段）、逐项 rows 与流程节点历史。
     */
    public Map<String, Object> getApplicationProcess(Long userId, Long applicationId);

    /**
     * 批量更新投递状态：逐条经 ApplicationStatusService 状态机校验与记录，
     * 目标为未录用(5)时按 endReason 记录终止原因（HR 批量操作默认 HR_REJECTED）。
     */
    public Map<String, Object> updateApplicationStatus(Long userId, List<Long> applicationIds,
            Integer status, String endReason);

    /**
     * 单条投递 HR 主动淘汰：由调用方明确传入当前投递 applicationId，经 ApplicationStatusService
     * 状态机终止为未录用并记录原因（默认 HR_REJECTED），供企业端快捷淘汰按钮调用。
     */
    public Map<String, Object> terminateApplication(Long userId, Long candidateId,
            Long positionId, Long applicationId, String endReason);

    /**
     * 待初筛岗位：各岗位下尚未经过 AI 初筛的投递数量
     */
    public Map<String, Object> getUnscreenedPositions(Long userId);

    /**
     * 待初筛投递人选（岗位/关键词 + 分页）
     */
    public List<Map<String, Object>> listUnscreenedApplicants(Long userId, Long positionId, String keyword,
            Integer pageNum, Integer pageSize);

    /**
     * 对某岗位的待初筛投递执行 AI 初筛
     */
    public Map<String, Object> screenUnscreenedPosition(Long userId, Long positionId);
}
