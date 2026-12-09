-- 回滚：笔试录制与屏幕共享状态（2026-12-08）
-- 说明：删除本功能新增的列与索引。回滚会丢失录制文件映射，请先确认无需回放再执行。
-- 本脚本可重复执行（列/索引不存在时跳过）。

SET @db := DATABASE();

SET @sql := IF((SELECT COUNT(*) FROM information_schema.statistics
    WHERE table_schema=@db AND table_name='t_exam_record' AND index_name='idx_exam_record_egress')>0,
    'ALTER TABLE t_exam_record DROP INDEX idx_exam_record_egress',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_screen_share_status')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_screen_share_status',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_ended_at')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_ended_at',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_started_at')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_started_at',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_error')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_error',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_size')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_size',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_egress_id')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_egress_id',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_url')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_url',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_status')>0,
    'ALTER TABLE t_exam_record DROP COLUMN erc_recording_status',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SELECT 'exam_recording rollback done' AS migration_status;
