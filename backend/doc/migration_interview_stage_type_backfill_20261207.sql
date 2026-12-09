-- 面试预约阶段类型回填（幂等，可重复执行）
-- 背景：历史预约的 apt_stage_type 为空，自动化任务只能回退查询流程阶段类型，
--       遇到流程阶段被修改时会产生错误模式（如纯AI 被识别为 AI+HR）。
-- 目标：将 apt_stage_type 为空且 apt_stage_id 存在的预约，按 t_process_stage.psg_type 回填固化。
-- 备份：回填前先备份受影响行的原值到 bak_apt_stage_type_20261207，回滚见同目录 rollback 脚本。

CREATE TABLE IF NOT EXISTS bak_apt_stage_type_20261207 (
  apt_id BIGINT NOT NULL PRIMARY KEY COMMENT '预约ID',
  apt_stage_type TINYINT NULL COMMENT '回填前的阶段类型（应为 NULL）'
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = '面试预约阶段类型回填前备份';

-- 只备份首次回填前的 NULL 行，重复执行不会覆盖已备份的原值
INSERT IGNORE INTO bak_apt_stage_type_20261207 (apt_id, apt_stage_type)
SELECT a.apt_id, a.apt_stage_type
FROM t_sch_appointment a
WHERE a.apt_stage_type IS NULL
  AND a.apt_stage_id IS NOT NULL;

UPDATE t_sch_appointment a
JOIN t_process_stage psg ON psg.psg_id = a.apt_stage_id
SET a.apt_stage_type = psg.psg_type
WHERE a.apt_stage_type IS NULL
  AND a.apt_stage_id IS NOT NULL;

-- 校验：回填后仍有 apt_stage_type 为空的预约应只剩流程阶段不存在或本身未配置类型的历史数据
SELECT COUNT(*) AS remaining_null_stage_type
FROM t_sch_appointment
WHERE apt_stage_type IS NULL
  AND apt_stage_id IS NOT NULL;
