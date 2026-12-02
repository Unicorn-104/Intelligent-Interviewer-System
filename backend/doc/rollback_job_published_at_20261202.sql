-- 岗位发布标记迁移回滚（F5）
-- 与 migration_job_published_at_20261202.sql 成对使用。
-- 注意：列一旦删除，原首次发布时间信息不可恢复，执行前请先备份。

ALTER TABLE t_pos DROP COLUMN pos_published_at;
