package com.ruoyi.enterprise.mapper;

import java.util.List;
import java.util.Map;
import org.apache.ibatis.annotations.Param;

/**
 * 在线笔试 - 双机位监考数据层
 *
 * <p>对应表：t_exam_record（erc_sub_camera_token/url 副机位接入信息）、
 * t_exam_monitor（副机位状态与心跳）。主机位实时状态由 LiveKit 房间参与者
 * 呈现，本表仅持久化副机位加入状态。</p>
 *
 * @author enterprise
 */
public interface ExamMonitorMapper
{
    /** 考试记录 + 安排/试卷/岗位/候选人信息（限本人投递档案） */
    public Map<String, Object> selectRecordOwned(@Param("userId") Long userId,
            @Param("recordId") Long recordId);

    /** 考试记录 + 安排/试卷/岗位/候选人信息（含岗位归属企业，供副机位校验码与监考校验） */
    public Map<String, Object> selectRecordForMonitor(@Param("recordId") Long recordId);

    /** 写入副机位接入码与H5地址 */
    public int updateSubCamera(@Param("recordId") Long recordId, @Param("token") String token,
            @Param("url") String url);

    /** 监控行幂等创建 */
    public int insertMonitorIfAbsent(@Param("recordId") Long recordId);

    /** 当前监控状态（副机位） */
    public Map<String, Object> selectMonitor(@Param("recordId") Long recordId);

    /** 副机位加入：状态1、记录加入与心跳时间 */
    public int updateSubJoin(@Param("recordId") Long recordId);

    /** 副机位心跳：状态1、刷新心跳 */
    public int updateSubHeartbeat(@Param("recordId") Long recordId);

    /** 副机位断开：状态2 */
    public int updateSubLeave(@Param("recordId") Long recordId);

    /** 企业正在进行中的考试记录（status=1），含副机位状态与心跳 */
    public List<Map<String, Object>> selectOngoingRecords(@Param("companyId") Long companyId);

    /**
     * 监考总览：以「考生 × 场次」为粒度的全状态卡片，状态由 SQL 按优先级推导。
     *
     * @param companyId 当前企业
     * @param examState 可为空；pending/ongoing/finished/cancelled，为空或 all 表示不过滤
     * @param keyword 考生姓名/岗位/试卷模糊匹配，可为空
     */
    public List<Map<String, Object>> selectOverview(@Param("companyId") Long companyId,
            @Param("examState") String examState, @Param("keyword") String keyword);

    /** 指定考试安排下某候选人的最新考试记录（供笔试通知卡片展示待开始/笔试中状态） */
    public Map<String, Object> selectLatestRecordBySchedule(@Param("companyId") Long companyId,
            @Param("scheduleId") Long scheduleId, @Param("candidateUserId") Long candidateUserId);

    /** 考试安排基础信息（岗位/试卷/开放时间/时长），用于笔试通知卡片在未开考时也能展示 */
    public Map<String, Object> selectScheduleInfo(@Param("companyId") Long companyId,
            @Param("scheduleId") Long scheduleId);

    // ==================== 笔试录制与屏幕共享（P4） ====================

    /** 起录认领：仅当未录制或上次异常时可认领，返回 1 表示本次由我起录 */
    public int claimRecording(@Param("recordId") Long recordId);

    /** 起录成功：回写 Egress 任务ID与文件地址（仅录制中生效） */
    public int attachRecordingEgress(@Param("recordId") Long recordId,
            @Param("egressId") String egressId, @Param("url") String url);

    /** 起录失败：状态置异常并记录原因（仅录制中生效） */
    public int failRecording(@Param("recordId") Long recordId, @Param("error") String error);

    /** 停录标记结束时间（仅录制中生效），最终状态由 webhook 收敛 */
    public int markRecordingStopped(@Param("recordId") Long recordId);

    /** webhook 收敛：按 Egress 任务ID回填结束状态/文件大小/结束时间，幂等 */
    public int finishRecordingByEgressId(@Param("egressId") String egressId,
            @Param("status") Integer status, @Param("url") String url,
            @Param("size") Long size, @Param("error") String error);

    /** 录制查询（起录/停录内部使用） */
    public Map<String, Object> selectRecording(@Param("recordId") Long recordId);

    /** 回放鉴权上下文：岗位归属企业、录制状态与文件信息 */
    public Map<String, Object> selectRecordingAccess(@Param("recordId") Long recordId);

    /** 回写屏幕共享状态（0未共享/1共享中/2已中断） */
    public int updateScreenShareStatus(@Param("recordId") Long recordId, @Param("status") Integer status);
}
