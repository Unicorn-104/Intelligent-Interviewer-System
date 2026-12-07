-- 企业端面试流程自动化：预约表增加自动化状态字段（幂等，可重复执行）
-- 目标表：t_sch_appointment
-- 自动化状态机（apt_auto_status，与 apt_status 正交，只描述自动化进度）：
--   0 未处理（默认）
--   1 已发送邀约（已建场并发送 IM 邀约）
--   2 已正常收口（纯AI 场次到点由系统结束）
--   3 未参加（窗口结束且无有效场次）
--   4 已失效（预约取消或手工重新发起后不再自动处理）
--   5 异常待人工处理（重试超限或缺少必要数据）
-- apt_auto_lock_at 处理中认领时间，用于多实例互斥与失败退避；
-- apt_auto_attempt 自动处理尝试次数；apt_auto_error 最近一次失败原因。

SET @col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND COLUMN_NAME = 'apt_auto_status'
);
SET @ddl := IF(
  @col = 0,
  'ALTER TABLE t_sch_appointment ADD COLUMN apt_auto_status tinyint NOT NULL DEFAULT 0 COMMENT ''自动化状态 0未处理 1邀约已发送 2已收口 3未参加 4已失效 5异常'' AFTER apt_status',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND COLUMN_NAME = 'apt_auto_lock_at'
);
SET @ddl := IF(
  @col = 0,
  'ALTER TABLE t_sch_appointment ADD COLUMN apt_auto_lock_at datetime DEFAULT NULL COMMENT ''自动化处理认领时间'' AFTER apt_auto_status',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND COLUMN_NAME = 'apt_auto_attempt'
);
SET @ddl := IF(
  @col = 0,
  'ALTER TABLE t_sch_appointment ADD COLUMN apt_auto_attempt int NOT NULL DEFAULT 0 COMMENT ''自动化处理尝试次数'' AFTER apt_auto_lock_at',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND COLUMN_NAME = 'apt_auto_error'
);
SET @ddl := IF(
  @col = 0,
  'ALTER TABLE t_sch_appointment ADD COLUMN apt_auto_error varchar(255) DEFAULT NULL COMMENT ''最近一次自动化失败原因'' AFTER apt_auto_attempt',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @idx := (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND INDEX_NAME = 'idx_apt_auto'
);
SET @ddl := IF(
  @idx = 0,
  'ALTER TABLE t_sch_appointment ADD INDEX idx_apt_auto (apt_auto_status, apt_start_time)',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 旧数据全部保持 apt_auto_status=0；调度器只处理未来窗口内的预约，不做历史回填。
-- 回滚见 rollback_interview_automation_20261207.sql；先停自动化任务再回滚结构。
