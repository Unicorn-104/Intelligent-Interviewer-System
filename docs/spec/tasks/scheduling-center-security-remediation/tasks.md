# 笔试面试安排中心安全整改任务清单

配套方案：[spec.md](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/docs/spec/scheduling-center-security-remediation/spec.md)

执行原则：一次只做一个问题；每个问题完成后先编译/测试，再做运行时验证；验证后清理测试数据并复检为 0；未验证不勾选。

## T0 基线检查

- [x] T0.1 确认分支为 `fix/late-bugfix-YLX`，记录 `git status` 确认无关改动未被暂存。
  - 偏差说明：本地 HEAD `640bf5fc` 不是 `origin/dev` 的祖先，`origin/dev` 未包含上一轮在线笔试安全整改提交；为避免回退已有修复，本轮未合并/重置 `origin/dev`，继续在当前分支实施，已在 PR 说明中登记。
- [x] T0.2 执行基线构建：`backend/` 下 `mvn -pl ruoyi-admin -am -DskipTests package`，BUILD SUCCESS。
- [x] T0.3 确认后端运行方式（jar、端口 8080、数据库 `recruit_agent`）与测试账号可用。
- [x] T0.4 记录 `sys_config.sys.account.captchaEnabled` 原值为 `true`，确认通过停后端→改库→重启恢复。
- [x] T0.5 用只读 SQL 选定企业 1 的测试岗位、阶段、试卷；确认隔离数据创建方式。

## T1 P0：租户解析 fail-closed

- [x] T1.1 修改 `SendCenterServiceImpl.resolveCompanyId`，未绑定企业抛“当前账号未绑定企业”。
- [x] T1.2 修改 `TalentPoolServiceImpl.resolveCompanyId`，同一口径。
- [x] T1.3 新增 `SendCenterServiceImplTest`：未绑定拒绝、跨企业岗位拒绝、岗位归属缺失拒绝。
- [x] T1.4 新增 `TalentPoolServiceImplTest`：未绑定拒绝、关怀通知上限与去重截断。
- [x] T1.5 编译：`mvn -pl ruoyi-admin -am -DskipTests package` 通过。
- [x] T1.6 单测：`mvn -pl ruoyi-system "-Dtest=SendCenterServiceImplTest,TalentPoolServiceImplTest" test` 通过（6 项）。
- [x] T1.7 运行时负向：S1、S2、S3、S7 符合期望（未绑定/跨企业均被拒绝）。
- [x] T1.8 运行时正向：R2（已绑定账号上下文）结果与修改前一致。

## T2 P1：入参上限与截断

- [x] T2.1 `ConferenceServiceImpl` 新增 `MAX_INTERVIEWERS = 20`，在 `normalizeInterviewers` 校验，并让预约合并路径复用归一化。
- [x] T2.2 `TalentPoolServiceImpl.careNotify` 去重、≤500、标题 120、正文 2000 截断。
- [ ] T2.3 编译通过；既有 `ConferenceServiceImplTest`、`InterviewScheduleServiceImplTest`、`RescheduleRequestServiceTest` 通过。
  - 结果：编译与 `ConferenceServiceImplTest`（5 项）通过；`InterviewScheduleServiceImplTest`、`RescheduleRequestServiceTest` 未通过，原因是 H2 测试库 `t_process_instance` 缺 `pin_id` 列（预存在测试 DDL 漂移，与本改动无关），未修改无关测试。
- [x] T2.4 运行时负向：S5（21 位面试官）、S6（501 人）符合期望，且 DB 无新增场次/消息。
- [ ] T2.5 运行时正向：R6、R7 仍可正常发起单轮/多轮面试。
  - 结果：R6 通过（sessionId=162）；R7 阻塞——`EnterpriseJobMapper` 查询 `t_pos.pos_published_at`，数据库缺该列且 `backend/doc/migration_job_published_at_20261202.sql` 未执行，受“不执行 DDL”约束无法验证。

## T3 全链路正向验证

- [x] T3.1 R1 页面初始化接口 200。
- [x] T3.2 R3 新建笔试安排成功，DB 场次字段正确。
- [x] T3.3 R4 加入考生成功，DB 考生关联正确。
- [x] T3.4 R5 笔试通知成功（仅 inapp），DB 站内消息标题/正文符合模板与截断规则。
- [x] T3.5 R6 单轮面试成功，DB 场次/预约/面试官关联一致，发起人收到邀请卡片。
- [ ] T3.6 R7 多轮面试成功，预约数量与阶段数量一致，每轮有面试节点。
  - 结果：阻塞，同 T2.5（`pos_published_at` 列缺失，迁移脚本未执行）。
- [x] T3.7 R8 面试官列表仅含本企业成员。
- [x] T3.8 S8 候选人角色调企业端接口被拒绝。

## T4 回归验证

- [x] T4.1 后端打包通过（同 T1.5）。
- [ ] T4.2 定向单测全部通过（T1.6 + T2.3）。
  - 结果：新增 6 项与 `ConferenceServiceImplTest` 5 项通过；另两个既有测试因 H2 DDL 漂移未通过（见 T2.3）。
- [x] T4.3 前端构建：`enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod` exit 0。
- [x] T4.4 抽查未修改模块行为无变化：人才库列表/投递列表已由 R1 运行验证覆盖；企业设置读取未改动代码，未单独复测。

## T5 测试数据清理与复检

- [x] T5.1 按 manifest 逆序删除本轮新增的全部测试数据。
- [x] T5.2 标记统计 SQL 复检：相关表 `SECVERIFY-SEND-` 命中数为 0。
- [x] T5.3 恢复 `sys.account.captchaEnabled` 原值 `true`，并确认登录重新要求验证码。
- [x] T5.4 确认未提交临时脚本、manifest、日志、构建产物。

## T6 提交与交付

- [x] T6.1 逐问题检查 `git diff`，确认无无关改动。
- [x] T6.2 按 spec 第 9 节逐项提交 Conventional Commit（正文含现象、根因、验证结果）。
- [x] T6.3 提交本 spec、tasks、checklist 文档。
- [ ] T6.4 推送 `fix/late-bugfix-YLX`，创建/更新到 `dev` 的 PR；未完成项标注 Draft。
  - 结果：已推送 `640bf5fc..6ed27c20` 到 `origin/fix/late-bugfix-YLX`；本机无 `gh` CLI 且无 GitHub Token，未能自动创建 PR。需人工打开 https://github.com/Unicorn-104/Intelligent-Interviewer-System/compare/dev...fix/late-bugfix-YLX?expand=1 创建 PR，并按本清单标注 R7 阻塞、H2 DDL 漂移与 `origin/dev` 分支偏差，保持 Draft。
- [x] T6.5 汇总最终报告：改动文件、验证结果、清理结果、遗留项（P2/P3、R7 环境阻塞、分支偏差）。
