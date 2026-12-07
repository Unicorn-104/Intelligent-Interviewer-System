-- 回滚面试预约阶段类型回填（幂等，可重复执行）
-- 仅将备份表中的预约恢复到回填前的 NULL 值，不影响其他预约。
-- 注意：回填后被业务修改过 apt_stage_type 的预约也会被恢复到 NULL，回滚前请确认。

UPDATE t_sch_appointment a
JOIN bak_apt_stage_type_20261207 b ON b.apt_id = a.apt_id
SET a.apt_stage_type = b.apt_stage_type;

DROP TABLE IF EXISTS bak_apt_stage_type_20261207;
