-- 回滚聊天一对一通话表（2026-11-27）
-- 仅在确认无通话记录依赖时执行；执行前先备份 t_im_call。
DROP TABLE IF EXISTS `t_im_call`;
