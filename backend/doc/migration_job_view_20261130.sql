-- 岗位浏览记录（仅求职者、按岗位+用户去重）
-- 执行：mysql -h <host> -P <port> -u <user> -p recruit_agent < migration_job_view_20261130.sql
CREATE TABLE IF NOT EXISTS `t_pos_view` (
  `pvw_id` bigint NOT NULL AUTO_INCREMENT COMMENT '浏览记录ID',
  `pvw_pos_id` bigint NOT NULL COMMENT '岗位ID，关联 pos_id',
  `pvw_user_id` bigint NOT NULL COMMENT '浏览求职者用户ID，关联 user_id',
  `pvw_created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '首次浏览时间',
  PRIMARY KEY (`pvw_id`),
  UNIQUE KEY `uk_pvw_pos_user` (`pvw_pos_id`, `pvw_user_id`),
  KEY `idx_pvw_user_id` (`pvw_user_id`),
  CONSTRAINT `fk_pvw_pos_id` FOREIGN KEY (`pvw_pos_id`) REFERENCES `t_pos` (`pos_id`) ON DELETE CASCADE,
  CONSTRAINT `fk_pvw_user_id` FOREIGN KEY (`pvw_user_id`) REFERENCES `sys_user` (`user_id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='岗位浏览记录（求职者去重）';
