-- 聊天一对一语音/视频通话表（与岗位、面试场次和招聘流程无关）
-- 2026-11-27
CREATE TABLE IF NOT EXISTS `t_im_call` (
  `call_id` bigint NOT NULL AUTO_INCREMENT COMMENT '通话ID',
  `call_session_id` bigint NOT NULL COMMENT '聊天会话ID',
  `call_caller_id` bigint NOT NULL COMMENT '主叫用户ID',
  `call_callee_id` bigint NOT NULL COMMENT '被叫用户ID',
  `call_media_type` tinyint NOT NULL COMMENT '1-语音 2-视频',
  `call_status` varchar(16) NOT NULL COMMENT 'ringing/active/ended/rejected/missed/cancelled/busy',
  `call_room` varchar(96) DEFAULT NULL COMMENT 'LiveKit房间',
  `call_started_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '发起时间',
  `call_connected_at` datetime DEFAULT NULL COMMENT '接通时间',
  `call_ended_at` datetime DEFAULT NULL COMMENT '结束时间',
  `call_duration` int NOT NULL DEFAULT 0 COMMENT '通话时长（秒）',
  `call_recorded` tinyint NOT NULL DEFAULT 0 COMMENT '是否已写聊天记录',
  `call_record_message_id` bigint DEFAULT NULL COMMENT '聊天记录消息ID',
  `call_created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `call_updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`call_id`),
  KEY `idx_call_callee_status` (`call_callee_id`, `call_status`, `call_updated_at`),
  KEY `idx_call_caller_status` (`call_caller_id`, `call_status`, `call_updated_at`),
  KEY `idx_call_session` (`call_session_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci COMMENT='IM一对一通话';
