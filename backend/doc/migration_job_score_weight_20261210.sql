-- 岗位综合分权重：AI 初筛 + 招聘流程中的每个可评分阶段。
-- 配置按阶段 key 保存（ai / stage:{stageId}），流程增减阶段时由后端按原比例重新归一。
-- Execute this migration before deploying the new backend JAR.
CREATE TABLE IF NOT EXISTS t_pos_score_weight (
  psw_position_id BIGINT NOT NULL COMMENT '岗位ID',
  psw_config_json JSON NOT NULL COMMENT '阶段权重，如 {"ai":30,"stage:101":10}',
  psw_updated_by BIGINT NULL COMMENT '最后修改人',
  psw_updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (psw_position_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='岗位综合分阶段权重';
