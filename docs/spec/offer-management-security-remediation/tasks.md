# Offer 管理安全整改任务清单

配套方案：[spec.md](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/docs/spec/offer-management-security-remediation/spec.md)

执行原则：一次只做一个问题；每个问题完成后先编译/测试，再做运行时验证；验证后恢复邮箱与验证码、清理测试数据并复检为 0；未验证不勾选。

## T0 基线检查

- [x] T0.1 分支为 `fix/late-bugfix-YLX`；`git status` 仅本轮 Offer 改动，无关文件未暂存。
- [x] T0.2 基线构建：`mvn -pl ruoyi-admin -am -DskipTests clean package`，BUILD SUCCESS（JDK 17）。
- [x] T0.3 后端以 jar 运行于 8080，数据库 `recruit_agent`；admin/lina/recruit_admin/wangqiang 可用。
- [x] T0.4 `sys_config.sys.account.captchaEnabled` 原值 `true`，改 DB 后需重启生效，已记录恢复方式。
- [x] T0.5 只读 SQL 选定企业 1 的岗位/候选人/投递；采用隔离候选人（A/B/C/D）+ 现有 resume_id 创建测试数据。
- [x] T0.6 隔离候选人 `user_id` 与原邮箱记入 manifest；企业邮箱与全局 SMTP 可用。
- [x] T0.7 待发送用例 `deadline` 均在 24 小时以上，未触发到期提醒额外发信。

## T1 P0：触发 Offer 租户校验

- [x] T1.1 `triggerOffer` 先解析当前企业，再校验岗位 `pos_company_id`、候选人 `tal_company_id`。
- [x] T1.2 不满足时统一抛“岗位不存在或无权访问”/“候选人不存在或无权访问”，不插入 Offer。
- [x] T1.3 编译通过。
- [x] T1.4 运行时负向：S3、S4 符合期望，DB 无新增 Offer。
- [x] T1.5 运行时正向：R3 创建草稿不受影响。

## T2 P0：租户解析 fail-closed

- [x] T2.1 `OfferServiceImpl.resolveCompanyId` 未绑定企业抛“当前账号未绑定企业”。
- [x] T2.2 编译通过。
- [x] T2.3 运行时负向：S1、S2 符合期望。
- [x] T2.4 运行时正向：R1、R2 已绑定账号结果与修改前一致。

## T3 P1：入参、发信配置与状态迁移

- [x] T3.1 入参长度/格式校验：薪资 50、职级 50、福利 500、撤回原因 255（按真实列 `varchar(255)`）、日期格式校验。
- [x] T3.2 个人 SMTP 主机与端口限制：禁止协议/路径/loopback/link-local，端口仅 25/465/587。
- [x] T3.3 状态条件更新：`updateOfferSent`、`updateOfferWithdraw`、`updateOfferStatus` 增加期望状态，影响行数为 0 抛“Offer 状态已变化，请刷新后重试”。
- [x] T3.4 `selectLastOffer` 增加 `positionId` 条件，两个调用点同步。
- [x] T3.5 编译通过；新增 `OfferServiceImplTest` 6 项通过。
- [x] T3.6 运行时负向：S5、S7、S8 符合期望，DB 无脏数据。
- [x] T3.7 运行时正向：R4、R5、R10 正常。

## T4 全链路正向验证

- [x] T4.1 R1 列表、R2 候选人下拉 200。
- [x] T4.2 R3 创建草稿成功，DB `ofr_status=4`（offerId=30）。
- [x] T4.3 R4 提交审批成功，DB 有待审批节点（status=5）。
- [x] T4.4 R5 审批通过，DB `ofr_status=4`、`ofr_approval_status=2`。
- [x] T4.5 邮箱替换：采用隔离候选人方案，4 个新建账号 `sys_user.email` 直接设为 `3165429358@qq.com`。
- [x] T4.6 R6 企业邮箱发送成功，`intentMailSent=true`、`guideMailSent=true`、`status=0`，DB 有发送节点。
- [x] T4.7 R7 详情与审批跟踪字段一致。
- [x] T4.8 R8 标记接受，DB 候选人已录用（tal=4）、投递已录用（app=4）。
- [x] T4.9 R9 标记拒绝，DB 候选人已淘汰（tal=3）、归档来源 5、投递未录用（app=5）。
- [x] T4.10 R10 撤回，DB `ofr_status=6`、投递未录用、候选人收到站内消息。
- [x] T4.11 R11 过期收口，等待 ≤2 分钟，DB `ofr_status=3`、候选人收到过期消息。
- [x] T4.12 邮箱恢复：未修改任何现有邮箱，无需恢复；SQL 复核隔离账号邮箱与预期一致，账号已删除。

## T5 回归验证

- [x] T5.1 后端打包通过（`clean package`，BUILD SUCCESS）。
- [x] T5.2 `OfferServiceImplTest` 6 项全部通过。
- [ ] T5.3 `OfferServiceConcurrencyIT`：未执行。本机 `docker` CLI 可用（29.3.1），但 Testcontainers 2.0.5 报 `Could not find a valid Docker environment`，且 PATH 异常条目触发 `InvalidPathException`；属本机环境问题，非代码失败，未修改测试。
- [x] T5.4 前端构建：`enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod` exit 0。

## T6 测试数据清理与复检

- [x] T6.1 按 manifest 逆序删除：Offer 4、审批节点 5、站内消息 10（直接消息 2 + 申请入库触发的 HR 通知 8）、投递状态日志 12、人才状态日志 7、投递 4、场次 1、预约 1、人才 4、账号 4。
- [x] T6.2 测试期间未新增个人 SMTP 配置（仅验证非法输入被拒绝）。
- [x] T6.3 标记统计 SQL 复检：Offer、消息、账号、投递、人才、场次、预约等表 `SECVERIFY-OFFER-` 命中数均为 0。
- [x] T6.4 隔离测试候选人已删除，SQL 复检为 0；现有候选人邮箱未被修改。
- [x] T6.5 `sys.account.captchaEnabled` 恢复 `true`，重启后无验证码登录返回“验证码已失效”，确认生效。
- [x] T6.6 临时脚本、manifest、日志、构建产物均未进入 Git（仅 3 个源码/映射文件 + 1 个测试 + 3 个文档）。

## T7 提交与交付

- [x] T7.1 逐问题检查 `git diff`：仅 `OfferServiceImpl.java`、`OfferMapper.java`、`OfferMapper.xml` 修改，无无关改动。
- [x] T7.2 按验收规范提交：`fix(offer)` 合并 P0/P1（同组文件无法拆分编译）、`test(offer)`、`docs(spec)`，正文含现象、根因、验证结果。
- [x] T7.3 提交本 spec 与 tasks/checklist 文档。
- [ ] T7.4 推送 `fix/late-bugfix-YLX`；本机无 `gh`/Token，PR 需人工通过 compare 链接创建并保持 Draft。
- [x] T7.5 汇总最终报告：改动文件、验证结果、邮箱替换与恢复记录、清理结果、遗留项（P2/P3、未执行项）。
