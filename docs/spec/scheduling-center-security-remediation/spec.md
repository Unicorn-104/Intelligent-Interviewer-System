# 笔试面试安排中心全流程与安全整改方案

- 状态：待审批（审批前不修改任何业务代码）
- 分支：`fix/late-bugfix-YLX`（沿用后期 bug 修复专用分支，不新建分支，不直接推送 `dev`/`main`）
- 涉及端：`backend/`、`enterprise_pc/RuoYi-Vue3/`

## 1. 背景与目标

「笔试面试安排中心」是企业 PC 端从人才库/投递列表选择候选人后，直接发起在线笔试与面试邀约的统一入口（路由标题：笔试面试安排中心）。

本方案目标：

1. 梳理该页面从进入、选择候选人、读取发送上下文、创建笔试安排、加入考生、发送笔试通知，到单轮面试、多轮面试、面试官选择的完整链路，确认每一环的前后端是否打通。
2. 列出链路中的安全隐患并按 P0/P1/P2/P3 分级，给出可独立验证、可独立回滚的最小改动。
3. 明确“不影响其他功能”的改动边界。
4. 明确“修复后必须验证”“验证后必须删除测试数据并复检为 0”的执行规范。

## 2. 范围

### 2.1 In Scope

| 层 | 内容 |
| --- | --- |
| 页面 | [send/index.vue](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/enterprise_pc/RuoYi-Vue3/src/views/enterprise/send/index.vue)（笔试/面试发送中心） |
| 发送上下文 | [SendCenterController.java](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/SendCenterController.java) → [SendCenterServiceImpl.java](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/SendCenterServiceImpl.java) |
| 候选人/投递来源 | [TalentPoolServiceImpl.java](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java) 的租户解析与关怀通知 |
| 笔试链路 | `/enterprise/exam`（`createSchedule` / `assignCandidates` / `sendNotify` / `listSchedules` / `listPapers`），复用上一轮已加固实现，本轮只验证不改 |
| 单轮面试链路 | `/system/conference/link` → `ConferenceServiceImpl.createRoomLink` |
| 多轮面试链路 | `/enterprise/interview/invite/stages` → `InterviewScheduleServiceImpl.inviteStages` |
| 面试官列表 | `/system/conference/interviewers` → `ConferenceServiceImpl.listInterviewers` |

### 2.2 Out of Scope

- 视频面试会中能力（LiveKit、录制、字幕、提词器、报告生成）。
- 候选人 App `c-app/`、企业 App `e-app/`、用户 PC `user-PC/`。
- 数据库结构变更（不新增/不修改表结构，不执行 DDL）。
- 企业设置、招聘流程模板、题库管理等非发送中心页面模块。
- 前端交互重构；除非审批时明确要求，否则本轮不改前端页面。

### 2.3 现有权限模型（基线）

- 企业端接口统一类级 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")`。
- 候选人角色 `biz_4` 不能调用上述企业端接口。
- 租户边界依赖“登录用户 → 企业 ID”解析，业务数据再按企业 ID 过滤。

## 3. 全流程梳理

### 3.1 页面调用清单

| 场景 | 前端函数 | 后端接口 | 关键后端方法 |
| --- | --- | --- | --- |
| 候选人列表 | `listTalents` | `GET /enterprise/talent/list` | `TalentPoolServiceImpl.listTalents`（fail-closed） |
| 候选人投递 | `listApplications` | `GET /enterprise/talent/applications` | 人才库投递查询 |
| 发送上下文 | `getSendContext` | `GET /enterprise/send/context` | `SendCenterServiceImpl.getContext` |
| 面试官列表 | `listInterviewers` | `GET /system/conference/interviewers` | `ConferenceServiceImpl.listInterviewers` |
| 单轮面试 | `createRoomLink` | `POST /system/conference/link` | `ConferenceServiceImpl.createRoomLink` |
| 多轮面试 | `inviteInterviewStages` | `POST /enterprise/interview/invite/stages` | `InterviewScheduleServiceImpl.inviteStages` |
| 已有笔试安排 | `listSchedules` | `GET /enterprise/exam/schedules` | `ExamServiceImpl` |
| 新建笔试安排 | `createSchedule` | `POST /enterprise/exam/schedule` | `ExamServiceImpl.createSchedule`（已加固） |
| 加入考生 | `assignExamCandidates` | `POST /enterprise/exam/schedule/{id}/candidates` | `ExamServiceImpl.assignCandidates`（已加固） |
| 发送笔试通知 | `sendExamNotify` | `POST /enterprise/exam/schedule/{id}/notify` | `ExamServiceImpl.sendNotify`（已加固） |

### 3.2 主链路（笔试）

1. 进入页面 → 加载候选人与投递 → 选择“候选人 + 岗位”。
2. 调用 `getSendContext`：返回投递状态、是否终态、流程阶段、已通过阶段、笔试是否已通过、在途预约。
3. 若已有未结束的笔试安排（`status < 2`）→ 直接加入考生 → 发送通知。
4. 若没有 → `createSchedule`（岗位必须属于本企业、时间窗/时长校验）→ `assignCandidates`（投递/流程实例/当前阶段校验，≤500 人）→ `sendNotify`（仅发给该场次已加入的考生，标题 120、正文 2000 截断，≤500 人）。

### 3.3 主链路（面试）

- 单轮：`createRoomLink` 校验候选人属于本企业、岗位属于本企业、投递非终态、阶段合法且未通过、模式 1~4、时长 1~480、候选人加锁、活跃预约唯一、面试官范围合法 → 创建/复用场次与预约 → 发送站内邀请卡片。
- 多轮：`inviteStages` 校验 1~50 个阶段、阶段不重复且属于该候选人投递、笔试阶段不能走面试预约、笔试前置必须通过、开始时间必须晚于当前、面试官逐个加锁并校验本企业、时间冲突校验 → 逐轮创建预约与面试节点 → 发送邀请消息。

### 3.4 结论

主链路在“已绑定企业”的正常账号下是连通的；上一轮已加固笔试安排、加入考生、笔试通知。本轮发现的问题集中在**租户解析回落默认企业**与**批量入参缺少上限**。

## 4. 问题清单与分级

> 行号以当前工作区 HEAD 为准，实施时以实际 `git diff` 复核。

### P0-1 发送上下文租户解析回落默认企业

- 证据：[SendCenterServiceImpl.java#L116-L121](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/SendCenterServiceImpl.java#L116-L121)
  ```java
  Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
  return companyId == null ? 1L : companyId;
  ```
- 影响：未绑定企业的企业端账号（如 `recruit_admin`）调用 `/enterprise/send/context` 时被当成企业 1，可读取企业 1 岗位的阶段、投递状态、在途预约等数据，形成跨租户越权读。
- 对比：同仓库的 `ExamServiceImpl.resolveCompanyId`（L1620-L1629）与 `ConferenceServiceImpl.resolveCompanyId`（L2366-L2374）已采用 fail-closed（未绑定直接抛“当前账号未绑定企业”）。
- 结论：本轮修复。

### P0-2 人才库租户解析回落默认企业（同根因）

- 证据：[TalentPoolServiceImpl.java#L608-L613](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java#L608-L613)
  ```java
  Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
  return companyId == null ? 1L : companyId;
  ```
- 使用方：`getTalentDetail`、`archiveTalent`、`reapplyTalent`、`careNotify`、`updateStatus`、`updateApplicationStatus`、`batchTags` 等。
- 影响：未绑定企业账号可读写企业 1 的候选人详情、归档状态、转投递、关怀通知与状态，属于跨租户读写。
- 说明：列表接口 `listTalents` / `listApplications` / `getTalentOptions` 使用 `requireSearchCompany`，已经 fail-closed，不受影响。
- 结论：本轮修复。修复后未绑定账号统一报“当前账号未绑定企业”，已绑定账号行为完全不变。

### P1-1 单场面试面试官数量无上限

- 证据：[ConferenceServiceImpl.java#L589-L603](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/system/service/impl/ConferenceServiceImpl.java#L589-L603) 仅去重去空；合并预约面试官时 [L367-L371](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/system/service/impl/ConferenceServiceImpl.java#L367-L371) 继续并集。
- 影响：一次请求可写入大量面试官关联，触发大量站内消息与日历占用，形成资源滥用；且与“多面试官会议”实际承载能力不匹配。
- 结论：本轮修复，上限 20 人（常量 `MAX_INTERVIEWERS`）。

### P1-2 关怀通知缺少批量上限与长度限制

- 证据：[TalentPoolServiceImpl.java#L275-L307](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java#L275-L307)：`talIds` 无上限、不去重；`title`/`content` 无长度限制。
- 影响：可批量骚扰（重复 ID 会重复发送）、超大消息写入。
- 结论：本轮修复：按去重后的候选人数 ≤500、标题截断 120、正文截断 2000（与笔试通知口径一致）。

### P2-1 发送/邀约操作无二次确认（记录，不修）

前端 `sendExam` / `sendInterview` / `sendMultiInterview` 直接提交。属于误操作风险，不是租户或权限边界问题；修改交互会改变页面行为，本轮不改。

### P2-2 关键发送动作无独立审计日志（记录，不修）

笔试通知、面试邀约目前只有业务消息/通知记录，没有独立操作审计。补齐需要新增审计能力，影响面超出本页面，本轮只登记。

### P2-3 投递列表固定 `pageSize=50`（记录，不修）

`loadApplications` 固定 50 条，极端情况下可能截断候选人的投递选项。属于功能观察项，不影响安全；验证阶段确认测试候选人投递数量在限制内即可。

### P3 仅记录项

- `createRoomLink` / `inviteStages` 的开始时间只校验“晚于当前”，没有远期上限（日历与消息滥用面很小）。
- 同企业内面试官日历对同企业成员可见，属于业务设计。
- `TalentPoolServiceImpl` 注释提到与 `EnterpriseSettingsServiceImpl` 的默认企业口径一致；本轮只修已确认的两处读写路径，不改企业设置模块，避免影响设置读取。
- 企业端接口没有应用层限流，依赖角色控制与网关；不在本轮范围。

## 5. 最小改动方案

### 5.1 P0-1：SendCenterServiceImpl 租户解析 fail-closed

文件：`backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/SendCenterServiceImpl.java`

将 `resolveCompanyId`（L116-L121）改为与 `ExamServiceImpl` 一致：

```java
/** 当前用户所属企业；未绑定企业时拒绝访问，禁止回落默认企业造成跨租户越权 */
private Long resolveCompanyId(Long userId)
{
    Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
    if (companyId == null)
    {
        throw new ServiceException("当前账号未绑定企业");
    }
    return companyId;
}
```

- 已绑定账号：返回值不变，`getContext` 行为不变。
- 未绑定账号：从“读企业 1”变为明确拒绝。

### 5.2 P0-2：TalentPoolServiceImpl 租户解析 fail-closed

文件：`backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java`

同一改法替换 L608-L613 的 `resolveCompanyId`，异常文案一致。

- 受影响方法在下一次调用时对未绑定账号统一 fail-closed；已绑定账号零变化。
- 不改动 `requireSearchCompany` 及列表查询逻辑。

### 5.3 P1-1：面试官数量上限

文件：`backend/ruoyi-system/src/main/java/com/ruoyi/system/service/impl/ConferenceServiceImpl.java`

1. 在常量区新增 `private static final int MAX_INTERVIEWERS = 20;`。
2. `normalizeInterviewers`（L589-L603）在去重去空后校验：
   ```java
   if (set.size() > MAX_INTERVIEWERS)
   {
       throw new ServiceException("单场面试最多选择" + MAX_INTERVIEWERS + "位面试官");
   }
   ```
3. 合并预约面试官后（L370）改为复用归一化：
   ```java
   selected = normalizeInterviewers(new ArrayList<>(merged));
   ```
   确保“传入名单”和“预约原有名单 + 传入名单”都受同一上限约束。

- 校验顺序保持在 `validateInterviewerScope` 之前，避免为超限请求做无意义的逐人范围查询。
- 20 人的选择依据：现有多面试官会议为小规模 HR 团队场景，20 人已远超正常需求，同时明显低于可造成资源问题的量级。

### 5.4 P1-2：关怀通知去重、上限与截断

文件：`backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java` 的 `careNotify`。

- 入参先去重：`List<Long> ids = new ArrayList<>(new LinkedHashSet<>(talIds));`
- 去重后 `ids.size() > 500` 抛 `ServiceException("单次最多向 500 名候选人发送关怀通知")`。
- 标题/正文在默认值处理后截断：标题 120、正文 2000。
- 循环改为遍历 `ids`，其余逻辑不变。
- 不新增公共工具类，截断用 3 行内联代码，避免扩散影响。

### 5.5 明确不改动

- 不改任何 Controller 路径、请求/响应结构、错误码约定。
- 不改 `ExamServiceImpl`（笔试链路上一轮已加固）。
- 不改 `InterviewScheduleServiceImpl`（已有 1~50 阶段、归属、笔试前置、冲突校验）。
- 不改 `enterprise_pc` 前端页面。
- 不执行 DDL，不新增表/字段/索引。

## 6. 不影响其他功能的约束

1. 只允许修改：`SendCenterServiceImpl.java`、`TalentPoolServiceImpl.java`、`ConferenceServiceImpl.java`；新增 2 个测试类；新增本目录 2 份文档。
2. 每个提交只包含一个问题的改动，禁止把格式化、无关重构、其他模块修改夹带进来。
3. 已绑定企业的账号在修改前后返回结果必须一致；对未绑定账号的变化是“明确拒绝”，属于预期修复。
4. 任何编译、单测、运行时验证失败都必须先修复再继续，禁止“先记录失败继续提交”。
5. 若实施中发现新的跨租户写入路径，先停止实施、补充到本 spec 的 P0 清单并重新审批，不得自行扩大修改范围。

## 7. 验证规范（全部通过才算完成）

### 7.1 编译与打包

在 `backend/` 下执行：

```powershell
mvn -pl ruoyi-admin -am -DskipTests package
```

要求：BUILD SUCCESS，记录 Maven 与 JDK 版本。

### 7.2 单元测试

新增：

- `backend/ruoyi-system/src/test/java/com/ruoyi/enterprise/service/impl/SendCenterServiceImplTest.java`
  - 未绑定企业（`dashboardMapper.selectCompanyIdByUser` 返回 null）调用 `getContext` 必须抛 `ServiceException`，且消息为“当前账号未绑定企业”。
  - 已绑定企业但不匹配岗位归属 → 抛“岗位不存在或无权访问”。
- `backend/ruoyi-system/src/test/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImplTest.java`
  - 未绑定企业调用 `archiveTalent` 必须抛“当前账号未绑定企业”。
  - `careNotify` 传入 501 个去重后 ID 必须抛上限异常，且不触发任何消息插入。
  - 重复 ID 只发送一次（对 `insertCareMessage` 的调用次数断言）。

执行：

```powershell
mvn -pl ruoyi-system "-Dtest=SendCenterServiceImplTest,TalentPoolServiceImplTest" test
```

回归已有测试：

```powershell
mvn -pl ruoyi-system "-Dtest=InterviewScheduleServiceImplTest,ConferenceServiceImplTest,RescheduleRequestServiceTest" test
```

要求：全部通过，0 failure / 0 error。

### 7.3 运行时全链路验证（必须执行）

前置：

- 使用新构建的 `backend/ruoyi-admin/target/ruoyi-admin.jar`，工作目录 `backend`，端口 8080。
- 数据库 `recruit_agent` 只允许通过受控脚本写入带标记的测试数据，禁止改动真实业务数据。
- 登录验证码：如为开启状态，临时将 `sys_config` 中 `sys.account.captchaEnabled` 改为 `false`，**先记录原值**；验证完成后必须恢复原值并复检。
- 测试账号：`admin/admin123`（企业 1）、`lina/admin123`（企业 2）、`recruit_admin/admin123`（未绑定企业）、`wangqiang/admin123`（候选人）。
- 登录：`POST /login` JSON 获取 `token`，后续请求带 `Authorization: Bearer <token>`。

正向用例（每条记录请求、响应码、关键字段）：

| # | 场景 | 期望 |
| --- | --- | --- |
| R1 | 进入页面初始化 | `GET /enterprise/talent/list`、`GET /enterprise/talent/applications` 返回 200 |
| R2 | 读取发送上下文 | `GET /enterprise/send/context?candidateId=<隔离talId>&positionId=<企业1岗位>` 返回 200，含 `stages`、`appStatus`、`terminal=false` |
| R3 | 新建笔试安排 | `POST /enterprise/exam/schedule` 返回 `scheduleId`，DB 可查到该场次 |
| R4 | 加入考生 | `POST /enterprise/exam/schedule/{id}/candidates` 返回 `assigned=1` |
| R5 | 发送笔试通知 | `POST /enterprise/exam/schedule/{id}/notify` 仅用 `channels=['inapp']`，返回 `sent=1`，DB 有站内消息 |
| R6 | 单轮面试 | `POST /system/conference/link` 返回 `sessionId`，DB 有场次/预约/面试官关联，发起人收到入口卡片 |
| R7 | 多轮面试 | `POST /enterprise/interview/invite/stages` 返回逐轮结果，DB 预约数与阶段数一致 |
| R8 | 面试官列表 | `GET /system/conference/interviewers` 仅返回本企业成员 |

安全用例（负向，必须全部符合期望）：

| # | 场景 | 期望 |
| --- | --- | --- |
| S1 | 未绑定账号调 `/enterprise/send/context` | 失败，文案“当前账号未绑定企业”，不返回岗位/阶段数据 |
| S2 | 未绑定账号调人才详情/归档/关怀通知 | 失败，文案“当前账号未绑定企业” |
| S3 | 企业 2 账号访问企业 1 岗位上下文 | 失败，文案“岗位不存在或无权访问” |
| S4 | 企业 2 账号对企业 1 候选人发起面试 | 失败，不创建场次 |
| S5 | 传入 21 个面试官发起单轮面试 | 失败，文案“单场面试最多选择20位面试官”，且未创建场次 |
| S6 | 关怀通知一次传 501 个去重 ID | 失败，文案含“最多向 500 名候选人”，DB 无新增消息 |
| S7 | 关怀通知传跨企业候选人 talId | `sent=0`，不产生消息 |
| S8 | 候选人角色 `biz_4` 调企业端发送接口 | 403/无权限 |

> 任何一条实际结果与期望不符：停止验证，回到第 5 节修正实现，重新执行 7.1~7.3，禁止跳过。

### 7.4 前端构建（只验证不改）

在 `enterprise_pc/RuoYi-Vue3` 下执行：

```powershell
npm run build:prod
```

要求：exit 0，无新增编译错误。本轮不改前端，构建用于确认后端契约未破坏页面。

### 7.5 通过标准

7.1~7.4 全部通过，且 7.3 的正向/负向用例逐条留痕（命令、响应、DB 核对结果）。未执行的项必须标注“未执行”，不得写成通过。

## 8. 测试数据治理规范（必须遵守）

1. 标记：所有测试数据带统一前缀 `SECVERIFY-SEND-`（用户名、标题、正文、备注均带标记）。隔离账号用户名不得超过 20 字符，例如 `SECVERIFY-SND-c1`。
2. 位置：验证脚本与 manifest 只放在系统临时目录（如 `%TEMP%\send_center_verify\`），禁止提交到仓库。
3. 隔离：通过 SQL 创建独立的 `sys_user`、`t_tal`、`t_process_instance`、`t_app_record` 及流程节点；不复用真实候选人的业务记录。
4. manifest：脚本必须把每张表新增的主键写入 `manifest.json`，字段至少包含表名、主键、创建时间、用途。
5. 清理顺序：按外键依赖逆序删除，先删关联（面试官关联、预约、场次、笔试考生、通知/消息、流程节点），再删投递、流程实例、人才、账号；只删 manifest 中登记的主键。
6. 复检：清理后执行标记统计 SQL，所有相关表中 `SECVERIFY-SEND-` 命中数必须为 0；同时抽查被复用的真实记录状态未改变。
7. 配置恢复：`sys.account.captchaEnabled` 恢复为验证前记录的原值，并再次确认登录接口重新要求验证码。
8. 失败处理：任何一步清理失败必须保留 manifest 并立即报告，不得用宽泛 `DELETE`/`TRUNCATE` 兜底。
9. 禁止提交：测试脚本、manifest、日志、SQL 结果、截图中的真实数据均不得进入 Git。

## 9. 分支与提交规范

- 分支：`fix/late-bugfix-YLX`（从最新 `origin/dev` 同步；若已有该分支的 PR，本轮提交追加进入同一 PR）。
- 每个问题一个 Conventional Commit：
  1. `fix(backend): 发送中心企业解析未绑定时拒绝访问`
  2. `fix(backend): 人才库企业解析未绑定时拒绝访问`
  3. `fix(interview): 限制单场面试面试官数量上限`
  4. `fix(talent): 限制关怀通知批量与文本长度`
  5. `test(backend): 补充发送中心与人才库租户隔离测试`（如测试与实现同提交更清晰，可合并到对应 fix 提交，但不得跨问题混提）
  6. `docs(spec): 补充笔试面试安排中心安全整改方案`
- commit 正文写明：问题现象、根因、改动内容、验证命令与结果。
- 只推送 `fix/late-bugfix-YLX`，通过 PR 合入 `dev`；不直接推送 `dev`/`main`。

## 10. 发布与回滚

- 无 DDL、无配置项、无接口契约变更，回滚只需 `git revert` 对应提交。
- 回滚 P0 改动会让未绑定账号恢复“读企业 1”的旧行为，属于安全回退，必须在 PR 中显著标注。
- 回滚 P1 改动仅影响上限/截断，不影响已绑定账号的正常链路。

## 11. DoD（完成定义）

- [ ] P0-1、P0-2、P1-1、P1-2 按第 5 节完成，diff 仅限允许文件。
- [ ] 7.1、7.2、7.4 通过并留痕。
- [ ] 7.3 正向 R1~R8、负向 S1~S8 全部符合期望并留痕。
- [ ] 第 8 节清理完成，标记数据复检为 0，captcha 恢复原值。
- [ ] 每个问题独立提交，提交信息符合规范。
- [ ] PR 描述包含范围、影响、验证结果、回滚方式；未完成项如实标注为 Draft。

## 12. 待审批确认点

1. P1-2（关怀通知）是否纳入本轮？本方案默认纳入（与 P0-2 同文件、改动小）；若要求严格只改发送中心页面直接链路，可仅保留 P0 + P1-1。
2. P1-1 面试官上限是否采用 20 人？如需更高/更低，请给出数值。
3. 是否允许新增上述 2 个单元测试文件（默认允许，用于固化租户隔离回归）。
4. 是否允许验证期间临时关闭登录验证码（默认允许，验证后恢复并留痕）。
