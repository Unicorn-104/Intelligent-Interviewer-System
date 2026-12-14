-- 回滚面试录制对象存储字段（2026-12-14）
-- 仅在确认没有 s3 类型录制、且已回退后端 JAR 后执行。

SET @db := DATABASE();

SET @sql := IF((SELECT COUNT(*) FROM information_schema.statistics
    WHERE table_schema=@db AND table_name='t_int_recording' AND index_name='idx_int_recording_object_key')>0,
    'ALTER TABLE t_int_recording DROP INDEX idx_int_recording_object_key',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_int_recording' AND column_name='rcd_object_key')>0,
    'ALTER TABLE t_int_recording DROP COLUMN rcd_object_key',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_int_recording' AND column_name='rcd_storage')>0,
    'ALTER TABLE t_int_recording DROP COLUMN rcd_storage',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
