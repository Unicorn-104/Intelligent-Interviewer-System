# 笔试面试安排中心安全整改验收清单

配套方案：[spec.md](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/docs/spec/scheduling-center-security-remediation/spec.md)
执行清单：[tasks.md](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/docs/spec/scheduling-center-security-remediation/tasks.md)

勾选规则：只有“已验证且留痕”的项才能勾选；环境阻塞项保持未勾选并注明原因，不得写成通过。

## 一、改动范围

- [x] 仅修改 `SendCenterServiceImpl.java`、`TalentPoolServiceImpl.java`、`ConferenceServiceImpl.java` 3 个源文件，新增 2 个单测类与 1 个文档目录。
- [x] 未修改 Controller 路径、请求/响应结构、错误码约定。
- [x] 未修改 `ExamServiceImpl`、`InterviewScheduleServiceImpl` 与 `enterprise_pc` 前端页面。
- [x] 未执行任何 DDL，未新增表/字段/索引。

## 二、P0：租户解析 fail-closed

- [x] `SendCenterServiceImpl.resolveCompanyId` 未绑定企业时抛 `ServiceException("当前账号未绑定企业")`，不再回落 `1L`。
- [x] `TalentPoolServiceImpl.resolveCompanyId` 同一口径 fail-closed。
- [x] `SendCenterServiceImplTest`：未绑定拒绝、跨企业岗位拒绝、岗位归属缺失拒绝 3 项通过。
- [x] `TalentPoolServiceImplTest`：未绑定 archive 拒绝、501 人上限拒绝、去重与截断 3 项通过。

## 三、P1：入参上限与截断

- [x] `ConferenceServiceImpl` 新增 `MAX_INTERVIEWERS = 20`，`normalizeInterviewers` 超限抛“单场面试最多选择20位面试官”。
- [x] 预约面试官合并路径改为复用 `normalizeInterviewers`，传入名单与合并名单受同一上限约束。
- [x] `careNotify` 去重后 ≤500，标题截断 120，正文截断 2000，按去重结果循环发送。

## 四、编译、单测与前端构建

- [x] `mvn -pl ruoyi-admin -am -DskipTests package` BUILD SUCCESS（JDK 17，Spring Boot 4.1.0）。
- [x] `mvn -pl ruoyi-system "-Dtest=SendCenterServiceImplTest,TalentPoolServiceImplTest" test`：6 项通过，0 失败。
- [x] `mvn -pl ruoyi-system "-Dtest=ConferenceServiceImplTest" test`：5 项通过，0 失败。
- [ ] `InterviewScheduleServiceImplTest`、`RescheduleRequestServiceTest` 回归通过 —— 未通过：H2 测试库 `t_process_instance` 缺 `pin_id` 列（预存在 DDL 漂移，与本改动无关），未修改无关测试。
- [x] `enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod` exit 0。

## 五、运行时全链路验证（20 PASS / 2 BLOCKED / 0 FAIL）

正向：

- [x] R1 页面初始化接口 200（`/enterprise/talent/list`、`/enterprise/talent/applications`）。
- [x] R2 发送上下文 200，含 `stages`、`appStatus`、`terminal=false`。
- [x] R3 新建笔试安排成功（scheduleId=43），DB 场次字段正确。
- [x] R4 加入考生成功（assigned=1），DB 考生关联正确。
- [x] R5 笔试通知成功（sent=1，仅 inapp），DB 站内消息标题/正文符合模板与截断规则。
- [x] R6 单轮面试成功（sessionId=162），DB 场次/预约/面试官关联一致，发起人收到邀请卡片（验证数据已随清理删除）。
- [ ] R7 多轮面试成功 —— 未验证（BLOCKED）：`EnterpriseJobMapper` 查询 `t_pos.pos_published_at`，数据库缺少该列，迁移脚本 `backend/doc/migration_job_published_at_20261202.sql` 未执行；受“不执行 DDL”约束无法继续，未修改业务代码。
- [x] R8 面试官列表仅含本企业成员。

负向：

- [x] S1 未绑定账号调发送上下文失败，文案“当前账号未绑定企业”。
- [x] S2a/S2b 未绑定账号调人才详情/归档、关怀通知失败，同文案。
- [x] S3 企业 2 访问企业 1 岗位上下文失败，文案“岗位不存在或无权访问”。
- [x] S4 企业 2 对企业 1 候选人发起面试失败，未创建场次。
- [x] S5 传入 21 位面试官失败，文案“单场面试最多选择20位面试官”，未创建场次。
- [x] S6 关怀通知 501 人失败，文案含“最多向 500 名候选人”，DB 无新增消息。
- [x] S7 跨企业候选人关怀通知 sent=0，无消息。
- [x] S8 候选人角色 `biz_4` 调企业端接口返回 403。
- [x] D1~D3 直接调用相关接口的越权/超限负向用例符合期望。

## 六、测试数据清理

- [x] 按 manifest 逆序删除并计数：消息 1、场次考生 1、笔试场次 1、面试场次/面试官关联、预约 1、流程节点 1、投递/流程实例/人才/账号 2。
- [x] 标记统计 SQL 复检：相关表 `SECVERIFY-SEND-` 命中数为 0。
- [x] `sys_config.sys.account.captchaEnabled` 已恢复原值 `true`，重启后确认登录重新要求验证码。
- [x] 临时脚本、manifest、日志、构建产物均未进入 Git。

## 七、提交与交付

- [x] 每个问题一个 Conventional Commit，正文含现象、根因、改动、验证结果。
- [x] 提交本目录 spec/tasks/checklist 文档。
- [x] 推送 `fix/late-bugfix-YLX`：`640bf5fc..6ed27c20` 已推送到 `origin/fix/late-bugfix-YLX`。
- [ ] 创建到 `dev` 的 PR —— 未完成：本机无 `gh` CLI 且无 GitHub Token；需人工通过 https://github.com/Unicorn-104/Intelligent-Interviewer-System/compare/dev...fix/late-bugfix-YLX?expand=1 创建，注明 `origin/dev` 未包含上一轮笔试整改提交、R7 环境阻塞、H2 测试 DDL 漂移，未完成项保持 Draft。
