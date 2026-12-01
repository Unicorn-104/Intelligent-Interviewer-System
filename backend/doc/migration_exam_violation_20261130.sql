-- 笔试违规记录表
-- 用途：记录考生答题过程中主机位姿态异常（距离过远/过近/未检测到人脸）且 10 秒内未恢复的违规事件，
--       供企业端监考与成绩查看；由考生端在倒计时结束后调用 /candidate/exam/record/{recordId}/violation 上报。
-- 执行顺序：部署新后端前先执行本脚本。

create table if not exists t_exam_violation (
  evl_id bigint not null auto_increment comment '违规记录ID',
  evl_record_id bigint not null comment '考试记录ID（t_exam_record.erc_id）',
  evl_schedule_id bigint default null comment '考试安排ID（t_exam_schedule.esd_id）',
  evl_candidate_id bigint default null comment '候选人ID（t_tal.tal_id）',
  evl_type varchar(20) not null comment '违规类型：far-距离过远 near-距离过近 none-未检测到人脸',
  evl_duration_seconds int not null default 10 comment '异常持续时长（秒）',
  evl_created_at datetime not null default current_timestamp comment '记录时间',
  primary key (evl_id),
  key idx_evl_record (evl_record_id)
) engine=innodb default charset=utf8mb4 comment='笔试违规记录';
