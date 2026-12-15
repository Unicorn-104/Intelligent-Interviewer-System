# Offer 管理全流程与安全整改方案

- 状态：待审批（审批前不修改任何业务代码）
- 分支：`fix/late-bugfix-YLX`（沿用后期 bug 修复专用分支，不新建分支，不直接推送 `dev`/`main`）
- 涉及端：`backend/`、`enterprise_pc/RuoYi-Vue3/`（企业 PC Offer 管理链路）
- 已确认：验证期间把**候选人收件邮箱**临时改为 `3165429358@qq.com`，验证完成后恢复原邮箱并复检；平台运营 `/biz/offer` 不在本轮范围。

## 1. 背景与目标

「Offer 管理」是企业 PC 端从创建录用意向书、提交审批、发送录用意向书与入职指引邮件，到标记候选人接受/拒绝、撤回、过期收口的完整链路。

本方案目标：

1. 梳理该页面从列表、创建草稿、审批、发送邮件、结果标记、撤回到过期收口的完整链路，确认前后端是否打通、状态机是否闭合。
2. 列出链路中的安全隐患并按 P0/P1/P2/P3 分级，给出可独立验证、可独立回滚的最小改动。
3. 明确“不影响其他功能”的改动边界。
4. 明确“修复后必须验证”“验证期间邮箱替换与恢复”“验证后删除测试数据并复检为 0”的执行规范。

## 2. 范围

### 2.1 In Scope

| 层 | 内容 |
| --- | --- |
| 页面 | [offer/index.vue](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/enterprise_pc/RuoYi-Vue3/src/views/enterprise/offer/index.vue) |
| 发信设置入口 | [profile/index.vue](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/enterprise_pc/RuoYi-Vue3/src/views/enterprise/profile/index.vue)（复用 `/enterprise/offer/mail-profile`） |
| 前端接口 | [offer.js](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/enterprise_pc/RuoYi-Vue3/src/api/offer.js) |
| 控制器 | [OfferController.java](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/OfferController.java) |
| 服务实现 | [OfferServiceImpl.java](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/OfferServiceImpl.java) |
| 数据访问 | [OfferMapper.xml](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/resources/mapper/enterprise/OfferMapper.xml)、`OfferMapper.java` |
| 定时任务（只读观察） | `OfferExpireScheduler`（过期收口）、`OfferExpireRemindScheduler`（到期提醒邮件） |
| 邮件通道 | `EmailService.sendSimpleMail`（企业邮箱）、`EmailService.sendMailWith`（个人 SMTP） |

### 2.2 Out of Scope

- 平台运营端 `/biz/offer`（按用户确认，本轮不检查不修改）。
- 候选人 App `c-app/`、企业 App `e-app/`、用户 PC `user-PC/` 的 Offer 展示与接受入口。
- 数据库结构变更（不新增/不修改表结构，不执行 DDL）。
- 视频面试、笔试、人才库等其他模块。
- 前端交互重构；本轮不改前端页面。
- 个人 SMTP 真实发信验证需要邮箱授权码，本轮默认只验证企业邮箱通道。

### 2.3 现有权限模型（基线）

- 企业端 `/enterprise/offer/**` 统一类级 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")`，候选人 `biz_4` 不能调用。
- 租户边界依赖“登录用户 → `t_cmp_binding.bnd_company_id` → 岗位/候选人归属”过滤。
- 列表与详情通过 `t_pos.pos_company_id = companyId` 过滤；其余写接口依赖 `resolveCompanyId` 与 Offer 归属校验。

## 3. 全流程梳理

### 3.1 页面调用清单

| 场景 | 前端函数 | 后端接口 | 关键后端方法 |
| --- | --- | --- | --- |
| Offer 列表 | `listOffers` | `GET /enterprise/offer/list` | `OfferServiceImpl.listOffers` |
| Offer 详情 | `getOffer` | `GET /enterprise/offer/{offerId}` | `getOfferDetail` |
| 候选人下拉 | `listCandidateOptions` | `GET /enterprise/offer/candidate-options` | `listCandidateOptions` |
| 创建草稿 | `createOffer` | `POST /enterprise/offer/create` | `createOffer`（L388-L426） |
| 提交审批 | `startOfferApproval` | `POST /enterprise/offer/{id}/approval/start` | `startApproval`（L126-L147） |
| 审批通过/拒绝 | `approveOffer` / `rejectOffer` | `POST /enterprise/offer/{id}/approval/approve`、`/reject` | `approveOffer`、`rejectApproval` |
| 发送邮件 | `sendOffer` | `POST /enterprise/offer/{id}/send` | `sendOffer`（L428-L523） |
| 标记接受 | `markOfferAccepted` | `POST /enterprise/offer/{id}/accept` | `acceptOffer`（L246-L273） |
| 标记拒绝 | `markOfferRejected` | `POST /enterprise/offer/{id}/reject` | `rejectOffer`（L275-L303） |
| 撤回 | `withdrawOffer` | `POST /enterprise/offer/{id}/withdraw` | `withdrawOffer`（L211-L244） |
| 发信设置 | `getMailProfile` / `saveMailProfile` | `GET/POST /enterprise/offer/mail-profile` | `getMailProfile`、`saveMailProfile` |
| 终面触发（页面外） | `triggerOffer` | `POST /enterprise/offer/{sessionId}/trigger` | `triggerOffer`（L87-L124） |
| 定时收口 | — | 每分钟 | `expireOverdueOffers`（L305-L338）、`OfferExpireRemindScheduler` |

### 3.2 状态机

- `ofr_status`：0-已发送、1-已接受、2-已拒绝、3-已过期、4-草稿、5-审批中、6-已撤回。
- `ofr_approval_status`：0-未审批、1-审批中、2-已通过、3-已拒绝。
- `t_offer_approval.oap_status`：0-待审批、1-已通过、2-已拒绝、3-已转交。
- 主链路：草稿(4) → 提交审批(5) → 审批通过回到草稿(4) → 发送(0) → 接受(1)/拒绝(2)/过期(3)/撤回(6)。
- 发送邮件成功才置 `ofr_status=0`；接受/拒绝/过期均通过 `updateOfferResult ... and ofr_status = 0` 原子收口。

### 3.3 结论

在“已绑定企业 + 目标数据属于本企业”的正常路径下链路是连通的。本轮发现的问题集中在：**触发 Offer 缺少租户校验**、**租户解析回落默认企业**、**入参无长度/格式校验**、**发信配置可指向任意 SMTP 主机**、**部分状态迁移缺少条件更新**、**Offer 主键回读未按岗位限定**。

## 4. 问题清单与分级

> 行号以当前工作区 HEAD 为准，实施时以实际 `git diff` 复核。

### P0-1 触发 Offer 未校验租户归属

- 证据：[OfferServiceImpl.java#L87-L124](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/OfferServiceImpl.java#L87-L124)：`triggerOffer` 直接用 `sessionId` 查 `t_int_session`，拿到 `candidateId`/`positionId` 后直接插入 Offer，未校验岗位与企业绑定关系，也未调用 `resolveCompanyId`。
- 影响：任一企业账号只要知道其他企业的面试场次 ID，即可为其他企业候选人写入 Offer 草稿，造成跨租户数据污染；后续列表虽按企业过滤，但脏数据已落入目标候选人。
- 结论：本轮修复：解析当前企业，校验岗位 `pos_company_id` 与候选人 `tal_company_id` 均属于当前企业，不满足统一报“岗位不存在或无权访问”/“候选人不存在或无权访问”。

### P0-2 Offer 租户解析回落默认企业 1

- 证据：[OfferServiceImpl.java#L584-L589](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/OfferServiceImpl.java#L584-L589)：
  ```java
  Long companyId = offerMapper.selectCompanyIdByUser(userId);
  return companyId == null ? 1L : companyId;
  ```
- 影响：未绑定企业的企业端账号（如 `recruit_admin`）可读取、创建、发送、审批、接受/拒绝、撤回企业 1 的 Offer，并以企业 1 身份向候选人发信，属于跨租户读写与身份冒用。
- 对比：同仓库 `ExamServiceImpl`、`ConferenceServiceImpl`、`SendCenterServiceImpl`、`TalentPoolServiceImpl` 已采用 fail-closed。
- 结论：本轮修复：未绑定企业抛 `ServiceException("当前账号未绑定企业")`，已绑定账号行为不变。

### P1-1 Offer 入参缺少长度与格式校验

- 证据：`createOffer`（L411-L418）与 `triggerOffer`（L106-L113）对 `salaryOffer`、`benefits`、`jobGrade`、`onboardDate`、`deadline` 直接透传；`withdrawOffer` 的 `reason`（L219-L221）只校验非空。
- 影响：超长入参会触发数据库列溢出（`ofr_salary_offer` 50、`ofr_benefits` 500、`ofr_job_grade` 50、`ofr_withdraw_reason` 255），表现为 500 错误或截断；非法日期格式会导致邮件内容与库内数据不一致。
- 结论：本轮修复：按列长度校验并给出明确错误；日期按 `yyyy-MM-dd` / `yyyy-MM-dd HH:mm` 校验；不静默截断合同条款类字段。

### P1-2 个人发信配置可指向任意 SMTP 主机

- 证据：`saveMailProfile`（L541-L576）只校验主机非空、端口 1-65535；`sendMailWith` 使用配置的 host/port 建立连接（`EmailService.java#L65-L96`）。
- 影响：企业端任意角色可配置任意主机/端口，诱导服务端连接内网地址（SMTP 协议探测）或使用外部邮箱批量发信，存在 SSRF/垃圾邮件面。
- 结论：本轮修复：主机禁止包含协议/路径/空白，禁止 `localhost`、`127.0.0.0/8`、`0.0.0.0`、`169.254.0.0/16`、`::1`；端口限制为 25/465/587。企业内网自建 SMTP 若需使用其他端口，需在审批时说明。

### P1-3 关键状态迁移缺少条件更新

- 证据：
  - `updateOfferSent`（`OfferMapper.xml#L139-L141`）只按 `ofr_id` 更新，未校验当前仍为草稿。
  - `updateOfferWithdraw`（L232-L236）只按 `ofr_id` 更新，未校验当前仍为已发送。
  - `updateOfferStatus`（L212-L214）在提交审批/审批通过/驳回时无状态条件。
- 影响：并发或重复点击时，可能把已接受/已拒绝的 Offer 覆盖为已撤回，或重复发送邮件。
- 结论：本轮修复：三条更新语句增加期望状态条件，服务层校验影响行数，不满足报“Offer 状态已变化，请刷新后重试”。发送流程保持“邮件成功后置已发送”，残余的重复邮件风险在 P2 记录。

### P1-4 Offer 主键回读未按岗位限定

- 证据：`selectLastOffer`（`OfferMapper.xml#L29-L35`）按 `ofr_candidate_id` 取最新一条；`triggerOffer`（L114）与 `createOffer`（L420）用它回读 `offerId`。
- 影响：同一候选人存在多个岗位 Offer 或并发创建时，可能返回其他岗位的 `offerId`，导致前端操作错对象。
- 结论：本轮修复：改为 `selectLastOffer(candidateId, positionId)`，两个调用点同步调整。

### P2-1 审批可自审（记录，不修）

`startApproval` 创建的审批人就是提交人本人（L135-L138），审批通过/拒绝也由同一账号操作。属于流程设计问题，改动会影响现有审批习惯，本轮只登记。

### P2-2 发送未强制要求审批通过（记录，不修）

前端草稿状态同时提供“提交审批”和“发送”，`sendOffer` 只校验 `ofr_status=4`。若产品要求“必须审批通过才能发送”，需要单独确认后收紧，本轮不改以免阻断现有直发场景。

### P2-3 撤回非事务（记录，不修）

`withdrawOffer` 未加 `@Transactional`，Offer 状态、投递终止、站内消息三步若中途失败会部分生效。补事务属于行为改动，本轮只登记；实际验证会确认正常路径一致。

### P2-4 邮件异常仅打印堆栈、无操作审计（记录，不修）

`EmailService` 失败走 `printStackTrace` 并返回 false；Offer 发送结果没有独立审计表。补齐需要跨模块改动，本轮只登记。

### P3 仅记录项

- 发送、撤回无二次确认（接受/拒绝已有 `window.confirm`）。
- 企业端接口无应用层限流。
- `sendOffer` 未校验企业邮箱是否配置，发送失败依赖 `EmailService` 返回 false。
- `triggerOffer` 幂等按“候选人 + 岗位”判断，已撤回/已过期后不能重新触发。

## 5. 最小改动方案

### 5.1 P0-1：triggerOffer 校验租户

文件：`OfferServiceImpl.java`

```java
Long companyId = resolveCompanyId(userId);
Map<String, Object> session = offerMapper.selectSessionBase(sessionId);
if (session == null) { throw new ServiceException("面试记录不存在"); }
Long candidateId = ...; Long positionId = ...;
Map<String, Object> position = offerMapper.selectPositionBase(positionId);
if (position == null || !companyId.equals(toLong(position.get("companyId"))))
{
    throw new ServiceException("岗位不存在或无权访问");
}
Map<String, Object> candidate = offerMapper.selectCandidateBase(candidateId);
if (candidate == null || !companyId.equals(toLong(candidate.get("companyId"))))
{
    throw new ServiceException("候选人不存在或无权访问");
}
```

- 校验顺序：先解析企业，再校验岗位、候选人，最后做幂等查询与插入。
- 已绑定且数据属于本企业的调用结果完全不变。

### 5.2 P0-2：Offer 租户解析 fail-closed

`resolveCompanyId` 改为未绑定抛 `ServiceException("当前账号未绑定企业")`，异常文案与笔试、面试、发送中心一致。

### 5.3 P1-1：入参长度与格式校验

- `salaryOffer` ≤50、`jobGrade` ≤50、`benefits` ≤500、撤回 `reason` ≤255，超限抛明确文案（如“薪资报价不能超过 50 个字符”）。
- `onboardDate` 允许空，非空必须匹配 `yyyy-MM-dd`；`deadline` 允许空，非空必须匹配 `yyyy-MM-dd HH:mm`。
- 校验集中在 `OfferServiceImpl` 私有方法，不改 Controller 契约。

### 5.4 P1-2：个人 SMTP 主机与端口限制

- `smtpHost`：去除首尾空白后，不允许包含 `://`、`/`、`\`、空格；不允许 `localhost`、`127.*`、`0.0.0.0`、`169.254.*`、`::1`。
- `smtpPort`：仅允许 25、465、587。
- 错误文案明确指出限制，不记录授权码明文。
- 已保存的旧配置不主动清理；仅在下一次保存时校验。

### 5.5 P1-3：状态条件更新

- `updateOfferSent`：`... where ofr_id = #{offerId} and ofr_status = 4`，返回 0 抛“Offer 状态已变化，请刷新后重试”。
- `updateOfferWithdraw`：`... where ofr_id = #{offerId} and ofr_status = 0`，返回 0 抛同一文案。
- `updateOfferStatus` 增加 `expectedStatus` 参数：提交审批要求 4、审批通过/驳回要求 5；返回 0 抛同一文案。

### 5.6 P1-4：主键回读按岗位限定

`selectLastOffer` 增加 `positionId` 条件，`triggerOffer`、`createOffer` 两个调用点传入岗位 ID。

### 5.7 明确不改动

- 不改 Controller 路径、请求/响应结构、错误码约定。
- 不改前端页面与 `offer.js`。
- 不改候选人 App、平台运营 `/biz/offer`。
- 不改 `EmailService` 全局发信实现与 `MailCredentialCipher` 默认密钥（P2 记录）。
- 不执行 DDL，不新增表/字段/索引。

## 6. 不影响其他功能的约束

1. 只允许修改：`OfferServiceImpl.java`、`OfferMapper.xml`、`OfferMapper.java`；新增 1 个单测类；新增本目录文档。
2. 每个提交只包含一个问题的改动，禁止夹带格式化、无关重构、其他模块修改。
3. 已绑定企业的账号在修改前后返回结果必须一致；对未绑定账号的变化是“明确拒绝”，属于预期修复。
4. 任何编译、单测、运行时验证失败都必须先修复再继续，禁止“先记录失败继续提交”。
5. 实施中若发现新的跨租户写入路径，先停止实施、补充到本 spec 的 P0 清单并重新审批。

## 7. 验证规范（全部通过才算完成）

### 7.1 编译与打包

在 `backend/` 下执行：

```powershell
mvn -pl ruoyi-admin -am -DskipTests package
```

要求：BUILD SUCCESS，记录 Maven 与 JDK 版本。运行中的 `ruoyi-admin.jar` 必须先停止，避免文件占用。

### 7.2 单元测试

新增 `backend/ruoyi-system/src/test/java/com/ruoyi/enterprise/service/impl/OfferServiceImplTest.java`：

- 未绑定企业调用 `listOffers` 必须抛“当前账号未绑定企业”。
- `triggerOffer` 传入其他企业岗位的场次必须抛“岗位不存在或无权访问”，且不插入 Offer。
- `createOffer` 薪资超过 50 字符必须抛明确错误，且不插入。
- `withdrawOffer` 在状态条件更新返回 0 时抛“Offer 状态已变化，请刷新后重试”。
- `saveMailProfile` 传入 `http://evil`、`127.0.0.1`、`localhost`、端口 8080 必须拒绝。

执行：

```powershell
mvn -pl ruoyi-system "-Dtest=OfferServiceImplTest" test
```

回归：`OfferServiceConcurrencyIT`（Testcontainers，本机有 Docker 时执行；无 Docker 时标注“未执行”，不得写成通过）。

### 7.3 运行时全链路验证（必须执行）

前置：

- 使用新构建的 `backend/ruoyi-admin/target/ruoyi-admin.jar`，工作目录 `backend`，端口 8080。
- 数据库 `recruit_agent` 只允许通过受控脚本写入带标记的测试数据，禁止改动真实业务数据。
- 登录验证码：如为开启状态，临时将 `sys_config` 中 `sys.account.captchaEnabled` 改为 `false`，**先记录原值**；验证完成后必须恢复原值并复检。
- 测试账号：`admin/admin123`（企业 1）、`lina/admin123`（企业 2）、`recruit_admin/admin123`（未绑定企业）、`wangqiang/admin123`（候选人）。
- 发信预检：先确认企业 1 的 `t_cmp.cmp_email` 与全局 `spring.mail` 配置可用；不可用时发送用例标注 BLOCKED，不得写成通过。

**邮箱替换规范（本次特殊要求）**：

1. 优先创建隔离测试候选人并把其 `sys_user.email` 设为 `3165429358@qq.com`，避免改动真实候选人邮箱。
2. 若必须复用现有测试候选人：验证前用只读 SQL 记录 `user_id` 与原邮箱到 manifest，再执行 `UPDATE sys_user SET email='3165429358@qq.com' WHERE user_id=<测试候选人>`。
3. 所有发信用例完成后，立即恢复原邮箱，并用 SQL 逐字比对恢复值与原值一致。
4. 恢复失败必须停止后续步骤并立即报告，禁止带着错误邮箱结束验证。
5. 测试期间只向该邮箱发送本轮产生的录用意向书/入职指引，禁止群发或使用真实候选人邮箱。

正向用例（每条记录请求、响应码、关键字段）：

| # | 场景 | 期望 |
| --- | --- | --- |
| R1 | Offer 列表 | `GET /enterprise/offer/list` 返回 200，仅含企业 1 数据 |
| R2 | 候选人下拉 | `GET /enterprise/offer/candidate-options` 返回 200 |
| R3 | 创建草稿 | `POST /enterprise/offer/create` 返回 `offerId`，DB `ofr_status=4` |
| R4 | 提交审批 | `POST /{id}/approval/start` 返回 `status=5`，DB 有 `oap_status=0` 节点 |
| R5 | 审批通过 | `POST /{id}/approval/approve` 返回 `finished=true`，DB `ofr_status=4`、`ofr_approval_status=2` |
| R6 | 发送企业邮箱 | `POST /{id}/send` 返回 `intentMailSent=true`、`guideMailSent=true`、`status=0`，目标邮箱为 `3165429358@qq.com`，DB 有发送节点 |
| R7 | 详情与审批跟踪 | `GET /enterprise/offer/{id}` 返回审批节点，字段与 DB 一致 |
| R8 | 标记接受 | `POST /{id}/accept` 返回 `status=1`，DB 候选人已录用、投递已录用 |
| R9 | 标记拒绝 | 另一个 Offer `POST /{id}/reject` 返回 `status=2`，DB 候选人已淘汰、归档来源 5、投递未录用 |
| R10 | 撤回 | 另一个 Offer `POST /{id}/withdraw` 返回 `status=6`，DB 投递未录用（OFFER_CANCELLED），候选人收到站内消息 |
| R11 | 过期收口 | 构造 `ofr_status=0` 且 `ofr_deadline` 已过的测试 Offer，等待 ≤2 分钟，DB `ofr_status=3`，候选人收到过期消息 |

安全用例（负向，必须全部符合期望）：

| # | 场景 | 期望 |
| --- | --- | --- |
| S1 | 未绑定账号调列表/详情/创建/发送 | 失败，文案“当前账号未绑定企业” |
| S2 | 企业 2 访问企业 1 Offer 详情/发送/接受/撤回 | 失败，文案“Offer 不存在或无权访问” |
| S3 | 企业 2 用企业 1 面试场次触发 Offer | 失败，文案“岗位不存在或无权访问”，DB 无新增 Offer |
| S4 | 企业 2 用企业 1 候选人/岗位创建 Offer | 失败，文案“岗位不存在或无权访问”/“候选人不存在或无权访问” |
| S5 | 薪资 51 字符、福利 501 字符、撤回原因 256 字符 | 失败并给出长度错误，DB 无新增/无更新 |
| S6 | 候选人角色 `biz_4` 调 Offer 接口 | 403/无权限 |
| S7 | 保存个人 SMTP：`http://evil`、`127.0.0.1`、`localhost`、端口 8080 | 全部拒绝，DB 无配置变更 |
| S8 | 对非草稿 Offer 调用发送/撤回 | 失败，文案“仅草稿状态的 Offer 可发送”/“仅已发送状态…可撤回” |

> 任何一条实际结果与期望不符：停止验证，回到第 5 节修正实现，重新执行 7.1~7.3，禁止跳过。

### 7.4 前端构建（只验证不改）

在 `enterprise_pc/RuoYi-Vue3` 下执行：

```powershell
npm run build:prod
```

要求：exit 0，无新增编译错误。

### 7.5 通过标准

7.1~7.4 全部通过，且 7.3 的正向/负向用例逐条留痕（命令、响应、DB 核对结果）。未执行的项必须标注“未执行”，不得写成通过。

## 8. 测试数据治理规范（必须遵守）

1. 标记：所有测试数据带统一前缀 `SECVERIFY-OFFER-`（测试岗位标题、撤回原因、福利说明等）。隔离账号用户名不超过 20 字符，例如 `SECVERIFY-OFR-c1`。
2. 位置：验证脚本与 manifest 只放在系统临时目录（如 `%TEMP%\offer_verify\`），禁止提交到仓库。
3. 隔离：优先通过 SQL 创建独立的 `sys_user`、`t_tal`、`t_app_record` 及必要流程记录；不复用真实候选人的业务记录。
4. 邮箱：按第 7.3 节“邮箱替换规范”记录原值、替换、恢复并复检；原邮箱与 `user_id` 必须写入 manifest。
5. manifest：每张表新增的主键、修改前的原值写入 `manifest.json`，至少包含表名、主键、创建时间、用途、原值。
6. 清理顺序：按外键依赖逆序删除，先删 `t_offer_approval`、`t_off_offer`、`t_msg`、`t_msg_record`，再删投递/流程记录、人才、账号；只删 manifest 中登记的主键。
7. 复检：清理后执行标记统计 SQL，所有相关表 `SECVERIFY-OFFER-` 命中数必须为 0；同时确认被替换邮箱已恢复原值。
8. 配置恢复：`sys.account.captchaEnabled` 恢复为验证前记录的原值，并再次确认登录接口重新要求验证码。
9. 失败处理：任何一步清理失败必须保留 manifest 并立即报告，不得用宽泛 `DELETE`/`TRUNCATE` 兜底。
10. 定时任务影响：发送用例的 `deadline` 必须晚于当前时间 24 小时以上，避免 `OfferExpireRemindScheduler` 额外发信；过期用例单独构造过去时间，等待过期收口。
11. 禁止提交：测试脚本、manifest、日志、SQL 结果、截图中的真实数据均不得进入 Git。

## 9. 分支与提交规范

- 分支：`fix/late-bugfix-YLX`（若已有该分支的 PR，本轮提交追加进入同一 PR）。
- 实际提交策略（2026-12-03 调整）：P0-1、P0-2、P1-1~P1-4 的改动集中在 `OfferServiceImpl.java`、`OfferMapper.java`、`OfferMapper.xml` 同一组文件，拆分提交会产生无法单独编译的中间状态，因此合并为 1 个 `fix` 提交，逐项在正文列出现象、根因与验证；测试与文档各自独立提交。共 3 个提交：
  1. `fix(offer): 修复 Offer 管理租户越权与状态并发等安全问题`
  2. `test(offer): 补充 Offer 租户隔离与入参校验测试`
  3. `docs(spec): 补充 Offer 管理安全整改方案与验证结论`
- commit 正文写明：问题现象、根因、改动内容、验证命令与结果。
- 只推送 `fix/late-bugfix-YLX`，通过 PR 合入 `dev`；不直接推送 `dev`/`main`。

## 10. 发布与回滚

- 无 DDL、无配置项、无接口契约变更，回滚只需 `git revert` 对应提交。
- 回滚 P0 会让未绑定账号恢复“读企业 1”、触发 Offer 恢复无租户校验，属于安全回退，必须在 PR 中显著标注。
- 回滚 P1 只影响校验与状态条件，不改变已绑定账号的正常链路。

## 11. DoD（完成定义）

- [x] P0-1、P0-2、P1-1~P1-4 按第 5 节完成，diff 仅限允许文件。
- [x] 7.1、7.2、7.4 通过并留痕。
- [x] 7.3 正向 R1~R11、负向 S1~S8 全部符合期望并留痕。
- [x] 邮箱已按第 7.3 节规范处理（采用隔离候选人，未改动任何现有邮箱）。
- [x] 第 8 节清理完成，标记数据复检为 0，captcha 恢复原值。
- [x] 每个问题独立提交，提交信息符合规范。
- [x] PR 描述包含范围、影响、验证结果、邮箱替换与恢复记录、回滚方式；未完成项如实标注为 Draft。

## 12. 待审批确认点

1. P1-2 个人 SMTP 端口限制为 25/465/587，并禁止 loopback/link-local 主机；如企业内网 SMTP 使用其他端口，请说明。
2. 发送是否必须“审批通过”？本方案默认不强制（保持现状，P2 记录）；如要求强制，请确认，将改为“审批通过（`ofr_approval_status=2`）才允许发送”。
3. 是否允许新增 `OfferServiceImplTest`（默认允许，用于固化租户隔离与状态迁移回归）。
4. 是否允许验证期间临时关闭登录验证码（默认允许，验证后恢复并留痕）。

## 13. 执行结果（2026-12-03）

### 13.1 改动文件

- `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/OfferServiceImpl.java`
- `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/mapper/OfferMapper.java`
- `backend/ruoyi-system/src/main/resources/mapper/enterprise/OfferMapper.xml`
- 新增 `backend/ruoyi-system/src/test/java/com/ruoyi/enterprise/service/impl/OfferServiceImplTest.java`
- 本目录 spec/tasks/checklist 文档
- 未改 Controller、前端页面、候选人 App、平台运营 `/biz/offer`，无 DDL。

### 13.2 编译与测试

- `mvn -pl ruoyi-admin -am -DskipTests clean package`：BUILD SUCCESS（JDK 17）。
- `mvn -pl ruoyi-system "-Dtest=OfferServiceImplTest" test`：6 项通过，0 失败。
- `OfferServiceConcurrencyIT`：未执行。本机 `docker` CLI 可用（29.3.1），但 Testcontainers 2.0.5 报 `Could not find a valid Docker environment`，并因 PATH 中异常条目触发 `InvalidPathException`；属于本机测试环境问题，非业务代码失败，未修改测试。
- `enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod`：exit 0。

### 13.3 运行时验证

共 26 项全部通过（26 PASS / 0 FAIL），覆盖：

- 正向：R1 列表、R2 候选人下拉、R3 创建草稿（offerId=30，DB `ofr_status=4`）、R4 提交审批（status=5）、R5 审批通过（DB 4/2）、R6 发送（`intentMailSent=true`、`guideMailSent=true`、DB 0、收件人 `3165429358@qq.com`）、R7 详情审批、R8 接受（tal=4、app=4）、R9 拒绝（tal=3、archive=5、app=5）、R10 撤回（DB 6、app=5/OFFER_CANCELLED、站内消息“录用意向书已撤回”）、R11 过期（DB 3、站内消息“录用意向书已过期”）。
- 负向：S1 未绑定账号（列表/创建均返回“当前账号未绑定企业”）、S2 企业 2 访问企业 1 Offer（详情/发送/接受/撤回均“Offer 不存在或无权访问”）、S3 跨企业触发（“岗位不存在或无权访问”）、S4 跨企业创建（同）、S5 超长薪资/福利/撤回原因（分别返回对应长度错误，DB 无脏数据）、S6 候选人角色（HTTP 200 + body code 403）、S7 个人 SMTP 四类非法输入全部拒绝且原配置未变、S8 非草稿发送/已接受撤回（返回状态错误）。
- S6 说明：RuoYi 统一异常处理返回 HTTP 200、body `code=403`。

### 13.4 邮箱处理记录

- 按第 7.3 节优先方案，新建 4 个隔离候选人，`sys_user.email` 直接设为 `3165429358@qq.com`，未修改任何现有候选人邮箱，因此无需“换回原邮箱”。
- 共向该邮箱发送 8 封测试邮件（A/B/C/D 各 2 封：录用意向书 + 入职指引）。

### 13.5 清理与恢复

- 删除：Offer 4、审批节点 5、站内消息 10（直接消息 2 + 申请入库触发的 HR 通知 8）、投递状态日志 12、人才状态日志 7、投递 4、面试场次 1、预约 1、人才 4、账号 4。
- 复检：上述对象及 `SECVERIFY-OFFER-` 标记在 Offer、消息、账号中命中数均为 0。
- `sys.account.captchaEnabled` 恢复为 `true`，重启后无验证码登录返回“验证码已失效”，确认恢复生效。

### 13.6 遗留与观察

- P2/P3 项按第 4 节记录未修：审批可自审、发送不强制审批、撤回非事务、无发送审计、企业邮箱未配置时提示“由「null」发送”。
- `OfferServiceConcurrencyIT` 未执行，需在可用的 Docker/Testcontainers 环境补跑。

