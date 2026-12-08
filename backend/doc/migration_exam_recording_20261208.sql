-- 笔试录制与屏幕共享状态（2026-12-08）
-- 目的：为在线笔试增加屏幕共享状态与整场录制信息，供监考卡片、详情与回放使用。
-- 执行顺序：先备份 t_exam_record，再执行本脚本，最后部署新后端。先迁移再部署。
-- 本脚本可重复执行（列/索引已存在时跳过）。

SET @db := DATABASE();

-- 录制状态：NULL 未录制；0 录制中；1 已完成；2 异常
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_status')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_status tinyint DEFAULT NULL COMMENT ''录制状态：NULL未录制/0录制中/1已完成/2异常''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 录制文件可访问地址（/profile/upload/recording/exam/...）
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_url')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_url varchar(512) DEFAULT NULL COMMENT ''录制文件地址''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- LiveKit Egress 任务 ID
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_egress_id')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_egress_id varchar(128) DEFAULT NULL COMMENT ''LiveKit Egress 任务ID''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 录制文件大小（字节），webhook 回填
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_size')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_size bigint DEFAULT NULL COMMENT ''录制文件大小（字节）''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 起录/停录异常原因
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_error')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_error varchar(500) DEFAULT NULL COMMENT ''录制异常原因''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 录制开始时间
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_started_at')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_started_at datetime DEFAULT NULL COMMENT ''录制开始时间''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 录制结束时间
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_recording_ended_at')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_recording_ended_at datetime DEFAULT NULL COMMENT ''录制结束时间''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 屏幕共享状态：0 未共享；1 共享中；2 已中断
SET @sql := IF((SELECT COUNT(*) FROM information_schema.columns
    WHERE table_schema=@db AND table_name='t_exam_record' AND column_name='erc_screen_share_status')=0,
    'ALTER TABLE t_exam_record ADD COLUMN erc_screen_share_status tinyint NOT NULL DEFAULT 0 COMMENT ''屏幕共享：0未共享/1共享中/2已中断''',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Egress 回查索引
SET @sql := IF((SELECT COUNT(*) FROM information_schema.statistics
    WHERE table_schema=@db AND table_name='t_exam_record' AND index_name='idx_exam_record_egress')=0,
    'ALTER TABLE t_exam_record ADD KEY idx_exam_record_egress (erc_egress_id)',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SELECT 'exam_recording migration prepared; deploy backend after this script' AS migration_status;
