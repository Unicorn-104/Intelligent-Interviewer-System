-- 面试录制对象存储（MinIO / S3）迁移（2026-12-14）
-- 目的：记录每条录制使用的存储类型与对象 key；默认 s3，录像由 Egress 直传 MinIO，local 仅作显式回退。
-- 执行顺序：先备份 t_int_recording，再执行本脚本，最后部署新后端。先迁移再部署。
-- 本脚本可重复执行（列/索引已存在时跳过）。

SET @db := DATABASE();

-- 存储类型：local-服务器本地目录；s3-MinIO/RustFS 对象存储
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_int_recording' AND column_name='rcd_storage')=0,
    'ALTER TABLE t_int_recording ADD COLUMN rcd_storage varchar(16) NOT NULL DEFAULT ''local'' COMMENT ''存储类型：local本地/s3对象存储'' AFTER rcd_url',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 对象存储 key，例如 recordings/1/2026/12/14/REC-20261214-180-01.mp4
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_int_recording' AND column_name='rcd_object_key')=0,
    'ALTER TABLE t_int_recording ADD COLUMN rcd_object_key varchar(500) DEFAULT NULL COMMENT ''对象存储 key，rcd_storage=s3 时使用'' AFTER rcd_storage',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 对象 key 查询索引，便于按对象定位与清理
SET @sql := IF((SELECT COUNT(*) FROM information_schema.statistics
    WHERE table_schema=@db AND table_name='t_int_recording' AND index_name='idx_int_recording_object_key')=0,
    'ALTER TABLE t_int_recording ADD KEY idx_int_recording_object_key (rcd_object_key(191))',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SELECT 'interview_recording_s3 migration prepared; deploy backend after this script' AS migration_status;
