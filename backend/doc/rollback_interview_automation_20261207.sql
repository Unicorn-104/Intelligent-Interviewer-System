-- 回滚企业端面试流程自动化字段（幂等，可重复执行）
-- 执行前必须先关闭 ruoyi.interview.automation-enabled 并停止旧版本调度任务，
-- 避免回滚结构后仍有任务引用 apt_auto_* 字段。
-- 已发送的邀约消息与已结束场次不回滚。

SET @idx := (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND INDEX_NAME = 'idx_apt_auto'
);
SET @ddl := IF(
  @idx > 0,
  'ALTER TABLE t_sch_appointment DROP INDEX idx_apt_auto',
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
  @col > 0,
  'ALTER TABLE t_sch_appointment DROP COLUMN apt_auto_error',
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
  @col > 0,
  'ALTER TABLE t_sch_appointment DROP COLUMN apt_auto_attempt',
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
  @col > 0,
  'ALTER TABLE t_sch_appointment DROP COLUMN apt_auto_lock_at',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col := (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 't_sch_appointment'
    AND COLUMN_NAME = 'apt_auto_status'
);
SET @ddl := IF(
  @col > 0,
  'ALTER TABLE t_sch_appointment DROP COLUMN apt_auto_status',
  'SELECT 1'
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
