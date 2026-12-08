-- 回滚笔试 AI 报告字段
ALTER TABLE `t_exam_result`
    DROP COLUMN `ers_ai_generated_at`,
    DROP COLUMN `ers_ai_report`,
    DROP COLUMN `ers_ai_error`,
    DROP COLUMN `ers_ai_status`;
