-- 笔试 AI 报告字段：不改动现有判分字段，报告与系统判分分离存储
-- 目标库：recruit_agent
ALTER TABLE `t_exam_result`
    ADD COLUMN `ers_ai_status` tinyint NOT NULL DEFAULT 0 COMMENT 'AI报告状态：0未生成，1生成中，2成功，3失败' AFTER `ers_comment`,
    ADD COLUMN `ers_ai_error` varchar(500) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'AI报告失败错误码' AFTER `ers_ai_status`,
    ADD COLUMN `ers_ai_report` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci COMMENT 'AI笔试报告JSON' AFTER `ers_ai_error`,
    ADD COLUMN `ers_ai_generated_at` datetime DEFAULT NULL COMMENT 'AI报告生成时间' AFTER `ers_ai_report`;
