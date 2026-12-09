-- 岗位发布标记迁移（F5：区分草稿与已下线）
-- 执行环境：部署本次后端前，先在目标库执行本脚本；不随应用自动执行。
-- 说明：新增 pos_published_at 记录岗位首次发布时间。
--       草稿口径 = pos_status = 0 且 pos_published_at IS NULL；
--       已下线（发布过且状态 0）不会再被草稿箱当作草稿展示。

ALTER TABLE t_pos
    ADD COLUMN pos_published_at DATETIME NULL COMMENT '首次发布时间' AFTER pos_status;

-- 历史数据回填：在招/暂停的岗位视为已发布；状态为 0 但已有投递记录的岗位也视为已发布（历史上线后下线）。
-- 仅状态 0 且无任何投递的空岗位保留为草稿。
UPDATE t_pos p
SET p.pos_published_at = COALESCE(p.pos_created_at, NOW())
WHERE p.pos_status <> 0
   OR EXISTS (SELECT 1 FROM t_app_record a WHERE a.app_position_id = p.pos_id);
