# 企业端面试流程自动化开发计划

> 范围：`backend/`、`enterprise_pc/RuoYi-Vue3`、`e-app/`，以及候选人侧 `c-app/`、`user-PC/` 的进入与重入判定。
> 依据：2026-12-07 对现有面试链路的代码核对；本计划只描述实现方案，不包含业务代码。
> 结论：不新建会议系统、不重写状态机。新增一个服务端自动化调度器，复用 `ConferenceServiceImpl` 建场与出题能力，补齐时间窗校验、自动邀约、自动收口和取消/改期联动。

## 0. 结论摘要

| 需求动作 | 现有能力 | 是否达标 | 本次要做 |
| --- | --- | --- | --- |
| 发送邀约 | 仅客户端手工生成链接并发送 IM 文本 | 否 | 服务端在开始前 N 分钟自动建场并发送邀约 |
| 定时任务 | 仅有面试前邮件提醒 | 部分 | 新增自动化调度器：邀约、失败重试、到点收口 |
| 加入 AI 面试 | 纯 AI 模式候选人进入后由客户端调用开始 | 部分 | 保持候选人进入即开考，补时间窗与服务端兜底 |
| 规定时间内退出可重入 | 离开不结束、链接在结束时失效 | 部分 | 增加 `[开始-提前量, 结束]` 窗口、取消态校验与重入提示 |

默认只对 **纯 AI 模式（mode=1）** 做自动收口；`AI+单面试官(2)`、`AI+多面试官(3)`、`无AI纯人工(4)` 仍由 HR 手工开始与结束，避免自动结束打断真人面试。

## 1. 需求澄清与默认方案

| 问题 | 默认假设 | 影响 |
| --- | --- | --- |
| 自动化范围是 `enterprise_pc`、`e-app` 还是两端 | 后端统一实现，两端企业客户端都获得能力；UI 只增加状态展示，不做两套自动化 | 后端为主，两端只读展示；可分批上线 |
| 「发送邀约」立即发还是开始前 N 分钟发 | 排期成功后不立即建场；由定时任务在开始前 30 分钟生成会议链接并发送 IM 邀约；排期时距开始不足 30 分钟则下一轮扫描立即发送 | 避免多阶段排期提前建场与「同一候选人只能有一条有效预约」冲突（`ConferenceServiceImpl.java:317-323`）；不改排期语义 |
| 「加入AI面试」指纯AI还是 AI+人工 | 仅 `mode=1` 纯 AI 自动开考；2/3/4 保持人工 | 自动结束只作用于 mode=1，降低误伤真人面试风险 |
| 「规定面试时间」是严格窗口还是允许提前 | `[apt_start_time - 10 分钟, apt_end_time)`；结束后禁止进入 | 提前量可配置；重入与首次进入使用同一判定 |
| 纯AI 无人工面试官时谁触发开始/结束 | 开始：候选人进入并同意录制后，由候选人客户端调用现有 `POST /session/{id}/start`（`c-app/.../conference_controller.dart:178-197`）；结束：定时任务在 `apt_end_time + 5 分钟` 宽限后自动结束 | 不新增系统级「假 HR」，保留候选人录制同意 |
| 迟到、提前退出、窗口结束未进入 | 迟到：窗口内仍可进入，剩余时间不足时提示；提前退出：不结束场次，窗口内可重入；窗口结束未进入：标记自动化状态「未参加」，不自动改投递状态 | 未参加只在自动化状态与系统消息体现，避免与现有招聘流程状态机冲突 |

## 2. 现状盘点

| 需求动作 | 现状 | 证据 | 缺口 |
| --- | --- | --- | --- |
| 发送邀约 | 企业 PC 在会话页手工「生成链接 + 发送到会话」 | `enterprise_pc/RuoYi-Vue3/src/views/enterprise/messages/index.vue:917-942`、`:954-980` | 无服务端自动发送；离开页面不会发送 |
| 发送邀约 | 企业 App 点击「开始面试」时生成链接并发送文本消息 | `e-app/lib/features/enterprise/interview/start_interview_invitation.dart:21-26`、`:97-131` | 同上；且模式推导在客户端 |
| 模式推导 | 企业 App 按阶段类型映射 `{2:2, 3:4, 4:1}` | `e-app/lib/features/enterprise/conference/interview_modes.dart:14` | 后端无同一映射，自动邀约需要服务端权威推导 |
| 定时任务 | 仅面试前邮件提醒，按 `apt_notified` 状态机认领与重试 | `backend/ruoyi-admin/.../msg/AppointmentRemindScheduler.java:18-35`、`:56-115` | 无邀约、无自动开考、无自动结束 |
| 加入 AI 面试 | 纯 AI 模式候选人进入后调用开始；服务端 `startSession` 校验录制同意并兜底出题 | `c-app/lib/features/interviews/presentation/conference_controller.dart:178-197`；`ConferenceServiceImpl.java:1074-1104` | 无「到点自动准备/自动收口」；候选人未进入时场次永远停在待开始 |
| 退出与重入 | 离开只关闭本机音视频，不结束面试；邀请卡片可再次进入 | `c-app/.../conference_screen.dart:88-100`；`conference_room_view.dart:807-822` | 无时间窗、无取消态校验；窗口外仍可能进入 |
| 链接校验 | 只校验 `ses_status<=1`，返回「面试结束前均可进入」 | `ConferenceServiceImpl.java:197-223`、`:226-238`；`ConferenceController.java:82-96` | 不校验预约起止时间，不校验预约是否已取消 |
| 场次状态 | 0 待开始、1 进行中、2 已结束、3 异常终止 | `backend/ruoyi-system/src/main/resources/mapper/system/ConferenceMapper.xml:561-581` | 无「到点未参加」的服务端收口 |
| 取消预约 | 取消释放时段、回退状态，但没有终止场次 | `InterviewScheduleServiceImpl.java:576-601`、`:652+` | 取消后未结束场次仍可通过链接进入；需补校验或终止 |
| 面试结束 | 正常结束会发布 `InterviewFinishedEvent` 触发生成报告 | `ConferenceServiceImpl.java:1455-1489`；`InterviewReportListener.java:36` | 自动化结束必须复用该事件，不能另写一套 |

## 3. 目标与非目标

### 3.1 目标

1. 预约进入「开始前 30 分钟」窗口后，服务端自动建场、签发链接、向候选人发送 IM 面试邀约，失败可重试。
2. 纯 AI 面试在预约结束时间后由服务端自动收口，避免场次永久停留在进行中。
3. 候选人只能在规定窗口内进入；离开不结束，窗口内可重复进入；窗口外、已取消、已完成给出明确拒绝文案。
4. 取消、改期、手工重新发起后，自动化任务能正确失效或重置，不重复建场、不重复发邀约。
5. 保留现有手工链路：企业 PC/App 的「开始面试」、HR 开始/结束、AI 出题、报告生成全部不变。

### 3.2 非目标

- 不改造 `mode=2/3/4` 的人工开始/结束流程。
- 不新增短信、邮件模板体系；邮件提醒继续由 `AppointmentRemindScheduler` 负责。
- 不改面试评估、Offer、投递状态机的业务规则。
- 不做自动评分、自动录用、自动改期。
- 不新建会议表；不替换 LiveKit。

## 4. 状态机与时序

### 4.1 状态定义

| 对象 | 状态 | 含义 |
| --- | --- | --- |
| 预约 `apt_status` | 0 | 待确认 |
|  | 1 | 已确认 |
|  | 2 | 已取消 |
|  | 3 | 已完成 |
| 场次 `ses_status` | 0 | 待开始 |
|  | 1 | 进行中 |
|  | 2 | 正常结束 |
|  | 3 | 异常终止 |
| 自动化 `apt_auto_status` | 0 | 未处理 |
|  | 1 | 邀约已发送 |
|  | 2 | 已正常收口 |
|  | 3 | 未参加（窗口结束且无有效场次） |
|  | 4 | 已失效（取消、手工重新发起后不再自动处理） |
|  | 5 | 异常待人工处理（重试超限） |

`apt_auto_status` 与 `apt_status` 正交：前者只描述自动化进度，不改变预约业务状态。

### 4.2 正常自动路径

```text
排期成功(apt_status=0/1)
  → T-30min：定时任务认领，创建/复用场次，签发 token，发送 IM 邀约(apt_auto_status=1)
  → T-10min：候选人可进入；同意录制后，mode=1 客户端调用 start(ses_status 0→1)
  → 面试进行中：离开只关闭本机音视频，ses_status 仍为 1
  → T_end+5min：定时任务锁定场次，ses_status 1→2，发布 InterviewFinishedEvent
  → 报告异步生成；apt_auto_status=2
```

### 4.3 退出与重入

```text
候选人离开：客户端释放音视频，不调用 finish/abort，ses_status 保持 1
候选人重入：/link/verify + /link/join 校验窗口与预约状态 → 已登录则直接返回场次上下文
重复进入：requireAccess 幂等，不新建场次、不重复出题
```

### 4.4 超时未参加

```text
T_end 到达且无场次或场次仍为 0
  → 定时任务标记 apt_auto_status=3（未参加）
  → 写一条系统消息/台账，提示 HR 人工跟进
  → 不改 apt_status、不改投递状态
```

### 4.5 取消与改期

```text
取消预约(apt_status=2)
  → apt_auto_status=4
  → 若存在 ses_status 0/1 场次，终止为 3（异常终止），避免链接继续可用
改期成功
  → apt_auto_status=0，清空 lock/attempt/error
  → 下一轮扫描按新时间重新发送邀约；已有场次复用原 token
```

## 5. 定时任务设计

### 5.1 选型

采用 `@Scheduled(fixedDelay = 60_000)` 的 Spring 定时任务，放在 `ruoyi-admin` 的 `web/controller/msg` 同层，命名为 `InterviewAutomationScheduler`。

理由：
- 现有 `AppointmentRemindScheduler` 已采用该模式并在生产验证（`AppointmentRemindScheduler.java:56-115`）。
- 本次不需要运营后台动态改 cron；Quartz 的动态任务管理能力用不上。
- 后续若需要后台开关，再迁移到 Quartz，不影响业务服务层。

配置项：

| 配置 | 默认值 | 作用 |
| --- | --- | --- |
| `ruoyi.interview.automation-enabled` | `true` | 总开关，关闭后所有扫描直接返回 |
| `ruoyi.interview.invite-lead-minutes` | `30` | 开始前多少分钟发送邀约 |
| `ruoyi.interview.early-join-minutes` | `10` | 允许提前进入的分钟数 |
| `ruoyi.interview.auto-finish-grace-minutes` | `5` | 结束时间后的收口宽限 |
| `ruoyi.interview.automation-retry-minutes` | `10` | 失败重试退避 |
| `ruoyi.interview.automation-batch-size` | `50` | 单轮最大处理条数 |

### 5.2 每轮扫描

每 60 秒执行一次，顺序固定：

1. **回收超时认领**：`apt_auto_lock_at <= now - retry` 时清空锁，允许重试；不改变已推进的状态。
2. **邀约扫描**：
   ```sql
   apt_status IN (0,1)
   AND apt_auto_status = 0
   AND apt_start_time <= now + inviteLeadMinutes
   AND apt_end_time > now
   AND (apt_auto_lock_at IS NULL OR apt_auto_lock_at <= now - retryMinutes)
   LIMIT batchSize
   ```
3. **自动收口扫描**：关联场次 `ses_status=1`、`ses_mode=1`，且 `apt_end_time + grace <= now`。
4. **未参加扫描**：`apt_status IN (0,1)`、`apt_auto_status=1`、`apt_end_time + grace <= now`，且无 `ses_status IN (0,1)` 场次。

### 5.3 幂等与并发

- 认领使用条件更新：
  ```sql
  UPDATE t_sch_appointment
  SET apt_auto_lock_at = NOW(), apt_auto_attempt = apt_auto_attempt + 1
  WHERE apt_id = ? AND apt_auto_status = 0
    AND (apt_auto_lock_at IS NULL OR apt_auto_lock_at <= ?)
  ```
  只有更新 1 行的实例继续处理，多实例并发下不会重复发送。
- 建场本身以「一条预约最多一个场次」为幂等键：`t_int_session.ses_appointment_id` 唯一；重复调用 `createRoomLink(..., appointmentId)` 会复用已有场次（`ConferenceServiceImpl.java:332-405`）。
- 建场操作人取预约的 `apt_interviewer_id`（预约主面试官/创建 HR），纯 AI 模式也用它满足发起人权限；该字段为空时置 `apt_auto_status=5` 并记录错误，不猜测操作人。
- 邀约消息只由成功认领的实例发送；发送成功后再推进 `apt_auto_status=1`，失败保留锁与错误信息，由回收重试。
- 事务边界：认领在事务外；建场、发消息、状态推进在同一业务事务内；消息发送失败则整笔回滚，避免「场次已建但邀约没发」。
- 重试超限（`apt_auto_attempt >= 5`）置 `apt_auto_status=5`，写台账，等待人工处理，不再自动重试。

### 5.4 与现有提醒任务的关系

| 任务 | 通道 | 状态字段 | 触发窗口 |
| --- | --- | --- | --- |
| `AppointmentRemindScheduler` | 邮件 | `apt_notified` | 开始前 60 分钟（可配置） |
| `InterviewAutomationScheduler` | IM 邀约 | `apt_auto_*` | 开始前 30 分钟（可配置） |

两者互不改写对方字段；一个候选人可能同时收到 IM 邀约和邮件提醒，属于不同通道，可接受。若产品要求只保留一种，调整 `invite-lead-minutes` 或关闭邮件窗口即可，不需要改代码。

### 5.5 取消/改期联动

- `InterviewScheduleServiceImpl.updateStatus` 取消分支（`:576-601`）与 `cancelForRelaunch`（`:606-615`）完成后：
  - 置 `apt_auto_status=4`、清空锁；
  - 若关联场次为 0/1，调用会议服务终止场次（新增内部方法 `abortByAppointment`，复用 `abortSession` 的行锁与录制收敛逻辑）。
- 改期接口 `PUT /enterprise/interview/{appointmentId}/reschedule` 成功后：
  - 置 `apt_auto_status=0`、`apt_auto_attempt=0`、清空 `apt_auto_error` 与锁；
  - 不清空 `apt_meeting_url` 与既有 token，下一轮重新发送带新时间的邀约。
- 手工重新发起面试仍走 `POST /system/conference/link`，自动化状态置 1，避免定时任务重复建场。

## 6. 接口与数据变更

### 6.1 接口

不新增对外业务接口；扩展现有响应与内部服务方法。

| 接口 | 变更 | 说明 |
| --- | --- | --- |
| `GET /system/conference/link/verify` | 响应增加 `joinWindowStart`、`joinWindowEnd`、`canJoin`、`joinReason` | 匿名可读；不泄露候选人姓名（保持现状） |
| `POST /system/conference/link/join` | 增加窗口与预约状态校验 | 窗口外返回明确文案：未开始 / 已结束 / 已取消 |
| `GET /system/conference/session/current` | 增加 `joinWindowStart/End`、`canRejoin` | 供邀请卡片与首页判断「进入/重新进入」 |
| `GET /enterprise/interview/list`、`candidate-plan` | 增加 `autoStatus`、`autoStatusName`、`joinWindowStart/End` | 企业 PC/App 展示自动化进度 |
| `POST /enterprise/interview/invite/stages`、`invite` | 行为不变 | 仅排期；不立即建场 |
| `PUT /enterprise/interview/{id}/reschedule` | 成功后重置自动化状态 | 内部联动，无新增入参 |
| `PUT /enterprise/interview/{id}/status` | 取消后终止未结束场次 | 内部联动，无新增入参 |

内部服务新增：

- `IInterviewAutomationService`：
  - `int claimInviteCandidates(int limit)`
  - `Map<String,Object> invite(Long appointmentId)`：建场 + 发送 IM 邀约 + 推进状态
  - `int closeExpiredAiSessions(int limit)`
  - `int markNoShow(int limit)`
  - `void invalidate(Long appointmentId, String reason)`
  - `void resetForReschedule(Long appointmentId)`
- `IConferenceService` 增加内部方法：
  - `Map<String,Object> finishBySystem(Long sessionId, String endReason)`：无用户上下文，加场次行锁、收敛录制、置 2、发布 `InterviewFinishedEvent`
  - `void abortByAppointment(Long appointmentId, String reason)`：加锁并置 3

### 6.2 数据变更

只扩展 `t_sch_appointment`，不新建表：

| 字段 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `apt_auto_status` | TINYINT | 0 | 0 未处理、1 邀约已发、2 已收口、3 未参加、4 已失效、5 异常 |
| `apt_auto_lock_at` | DATETIME | NULL | 处理中认领与重试退避 |
| `apt_auto_attempt` | INT | 0 | 自动处理尝试次数 |
| `apt_auto_error` | VARCHAR(255) | NULL | 最近一次失败原因 |

索引：`idx_apt_auto (apt_auto_status, apt_start_time)`。

迁移与回滚：
- 新增 `backend/doc/migration_interview_automation_20261207.sql`
- 新增 `backend/doc/rollback_interview_automation_20261207.sql`
- 同步在 `e-app/new.sql` 末尾追加同结构段落（与现有追加式迁移约定一致）
- 旧数据全部 `apt_auto_status=0`；调度器只处理「未来窗口内」的预约，不做历史回填

## 7. 分端改动

| 端 | 改动 | 关键文件 |
| --- | --- | --- |
| `backend/` | 自动化服务、调度器、窗口校验、取消/改期联动、模式服务端推导、系统结束方法 | `ruoyi-admin/.../InterviewAutomationScheduler.java`（新增）、`ruoyi-system/.../InterviewAutomationService.java`（新增）、`ConferenceServiceImpl.java`、`ConferenceMapper.xml`、`InterviewScheduleServiceImpl.java`、`IImService.java` |
| `enterprise_pc` | 面试列表增加自动化状态列与重发失败提示；排期成功提示「将于开始前 30 分钟自动邀约」；保留手工「开始面试」 | `src/views/enterprise/interviews/index.vue`、`src/views/enterprise/messages/index.vue`（仅文案/状态，不改发送逻辑） |
| `e-app` | 日程卡片展示「待自动邀约 / 已发邀约 / 未参加」；保留手工发起入口 | `lib/features/enterprise/schedule/`、`lib/features/enterprise/dashboard/`、`lib/features/enterprise/interview/start_interview_invitation.dart`（不改发起逻辑） |
| `c-app` | 进入页展示窗口与倒计时；窗口外/已取消/已结束文案；进行中展示「重新进入」 | `lib/features/interviews/presentation/conference_screen.dart`、`conference_controller.dart`、`conference_room_view.dart`、`interview_detail_screen.dart` |
| `user-PC` | 与 c-app 对齐窗口提示与重入；无则明确不做 | `src/views/conference-join.vue`、`src/views/agent/pages/conference-entry.vue` |

企业 PC 与 App 的自动化主逻辑相同，UI 只读后端字段，避免两端各写一套定时逻辑。

## 8. 退出与重入判定点

| 动作 | 判定位置 | 规则 |
| --- | --- | --- |
| 打开邀请链接 | `ConferenceServiceImpl.verifyRoomToken`（`:197-223`） | 场次 `ses_status<=1`、预约 `apt_status IN (0,1)`、`now >= start-early`、`now < end` |
| 登录后进入 | `ConferenceServiceImpl.joinByRoomToken`（`:226-238`） | 与 verify 同规则；失败返回 `too_early` / `expired` / `cancelled` / `finished` |
| 当前场次入口 | `getCurrentSession`（`:155-167`） | 只返回 0/1 场次；增加窗口字段供客户端决定是否显示「重新进入」 |
| 候选人离开 | 客户端 `_back()`（`conference_screen.dart:88-100`） | 只释放本机音视频，不调用 finish/abort |
| 候选人再次进入 | `joinByRoomToken` | 窗口内幂等，不新建场次、不重复出题 |
| HR 查看详情/报告 | `requireAccess` | 不加时间窗限制，避免影响面试后评估 |
| 窗口外 | `joinByRoomToken` | 拒绝并返回原因，不产生新场次 |
| 重复进入 | `requireAccess` | 幂等返回同一场次上下文 |

## 9. 测试与验收

### 9.1 后端自动测试

| 用例 | 断言 |
| --- | --- |
| 开始前 30 分钟扫描 | 只处理窗口内预约；窗口外不处理 |
| 多实例并发认领 | 同一预约只有一个实例成功，只发送一次 |
| 建场成功、消息失败 | 事务回滚，场次不残留；重试后成功 |
| 重复扫描 | 已发送的预约不再发送 |
| 纯 AI 到点收口 | `ses_status` 1→2，只发布一次 `InterviewFinishedEvent` |
| 窗口结束未进入 | `apt_auto_status=3`，预约与投递状态不变 |
| 取消预约 | `apt_auto_status=4`，未结束场次被终止 |
| 改期 | `apt_auto_status=0`，下一轮按新时间重新发送 |
| 入口窗口 | 提前超过 10 分钟拒绝；窗口内成功；结束后拒绝；已取消拒绝 |
| 异常终止 | 不触发生成报告，与现有 `abortSession` 行为一致 |

测试位置：
- `backend/ruoyi-admin/src/test/java/com/ruoyi/web/controller/msg/InterviewAutomationSchedulerTest.java`（新增，H2）
- `backend/ruoyi-system/src/test/java/com/ruoyi/system/service/impl/ConferenceWindowTest.java`（新增）

### 9.2 前端与 Flutter 测试

| 端 | 用例 |
| --- | --- |
| `c-app` | 窗口外提示、进行中「重新进入」、离开不结束、重复进入不重复建场 |
| `user-PC` | 同 c-app 的入口与文案 |
| `enterprise_pc` | 自动化状态列渲染、空态、失败提示 |
| `e-app` | 日程卡片状态映射与手工入口仍可用 |

### 9.3 命令

```bash
mvn -pl ruoyi-system,ruoyi-admin -am compile
mvn -q -DskipTests install
mvn -pl ruoyi-system,ruoyi-admin -am test
cd enterprise_pc/RuoYi-Vue3 && npm run build:prod
cd c-app && flutter analyze && flutter test
cd e-app && flutter analyze && flutter test
```

### 9.4 人工验收

1. 建一条未来 35 分钟的纯 AI 预约，等待扫描：确认只生成一个场次、候选人收到一条 IM 邀约。
2. 开始前 15 分钟点击链接：提示未开始；开始前 5 分钟进入：可进入并同意录制。
3. 进入后离开，再次点击邀请：可重新进入，场次未结束。
4. 到结束时间后等待宽限：场次自动结束，报告任务触发一次。
5. 取消预约后点击旧链接：提示已取消，无法进入。
6. 改期后：旧时间不再发送，新时间重新收到邀约。
7. 企业 PC 与 App 分别验证手工「开始面试」仍可用。

## 10. 风险与回滚

| 风险 | 影响 | 处理 |
| --- | --- | --- |
| 多实例重复邀约 | 候选人收到多条消息 | 条件更新认领 + 发送后推进状态；消息表可按预约去重查询 |
| 建场成功但消息失败 | 场次已存在但候选人未收到 | 同一事务回滚；重试时 `createRoomLink(appointmentId)` 复用场次，不重复建 |
| 自动收口误结束真人面试 | 面试被中断 | 只处理 `ses_mode=1`；2/3/4 不自动结束；配置总开关可关闭 |
| 时间窗与 5 分钟宽限冲突 | HR 在宽限内无法开始 | 窗口只限制候选人进入；HR 开始逻辑不变（`ConferenceServiceImpl.java:2220-2230`） |
| 旧数据无 `apt_end_time` | 无法计算窗口 | 迁移只加字段；扫描要求 `apt_end_time IS NOT NULL`，缺失的预约跳过并记日志 |
| 取消后场次仍可进入 | 候选人进入已取消面试 | 入口增加 `apt_status IN (0,1)` 校验，并在取消时终止未结束场次 |
| 自动结束但报告生成失败 | 场次结束、报告缺失 | 复用现有报告补偿任务；自动化只负责状态收敛 |
| 提前建场提前推进状态 | `createRoomLink` 会把候选人推进为「面试中」、投递推进为「招聘中」（`ConferenceServiceImpl.java:407-424`） | 邀约窗口默认 30 分钟可配置；如需严格「开始后才推进」，把 `invite-lead-minutes` 调小，或在自动化服务中延后状态推进，二者择一并在实现前确认 |
| 调度器阻塞 | 影响其他请求 | 单轮限制 `batchSize`；业务事务短小；邮件任务与自动化任务互不阻塞 |

回滚：
1. 关闭 `ruoyi.interview.automation-enabled=false`，停止自动邀约与收口。
2. 回滚应用版本，保留新增字段（可空，不影响旧代码）。
3. 如需回滚结构，执行 `rollback_interview_automation_20261207.sql`，先确认无自动化任务正在运行。
4. 已发送的邀约消息不回滚；旧链接在窗口内仍可用，窗口外由校验拦截。

## 11. 提交拆分

| 顺序 | 提交 | 范围 | 验收 |
| --- | --- | --- | --- |
| 1 | `feat(interview): 增加预约自动化状态字段` | 迁移、回滚、`e-app/new.sql` 追加段 | 迁移可重复执行，旧数据为 0 |
| 2 | `feat(interview): 增加面试入口时间窗校验` | `ConferenceServiceImpl`、`ConferenceMapper.xml`、`ConferenceController` | 窗口外拒绝，窗口内幂等进入 |
| 3 | `feat(interview): 增加自动邀约与失败重试` | `InterviewAutomationService`、`IImService.sendMessage`、调度器 | 单实例只发一次，失败可重试 |
| 4 | `feat(interview): 增加纯AI场次自动收口` | 系统结束方法、调度器、报告事件复用 | 到点只结束一次，报告触发一次 |
| 5 | `feat(interview): 取消与改期联动自动化任务` | `InterviewScheduleServiceImpl`、状态重置/终止 | 取消不重发，改期按新时间重发 |
| 6 | `feat(interview): 企业端与候选人端展示自动化状态` | `enterprise_pc`、`e-app`、`c-app`、`user-PC` | 状态展示与重入提示，手工链路不变 |

分支：从最新 `origin/dev` 创建 `feature/interview-automation-YLX`，每个提交独立可验证，完成后统一 PR 到 `dev`。

## 12. 执行清单

| 顺序 | 任务 | 涉及文件 | 验证 | 完成判据 |
| --- | --- | --- | --- | --- |
| 1 | 建表字段与迁移 | `backend/doc/migration_interview_automation_20261207.sql`、`rollback_...sql`、`e-app/new.sql` | 本地库执行与回滚 | 字段存在、旧数据为 0、可重复执行 |
| 2 | 入口窗口校验 | `ConferenceServiceImpl.java`、`ConferenceMapper.xml` | 单元测试 + 手工 | 提前/结束/取消三种拒绝，窗口内成功 |
| 3 | 自动化服务与调度器 | `InterviewAutomationService.java`、`InterviewAutomationScheduler.java` | H2 集成测试 | 认领唯一、只发一次、失败重试 |
| 4 | 自动收口 | `ConferenceServiceImpl.finishBySystem`、调度器 | 集成测试 | 场次 1→2，报告事件一次 |
| 5 | 取消/改期联动 | `InterviewScheduleServiceImpl.java` | 集成测试 | 取消置 4 并终止场次；改期重置为 0 |
| 6 | 企业端状态展示 | `enterprise_pc/.../interviews/index.vue`、`e-app` 日程与首页 | `npm run build:prod`、`flutter analyze` | 状态正确、手工入口可用 |
| 7 | 候选人端重入 | `c-app`、`user-PC` 会议入口 | 组件测试 + 真机 | 窗口提示、重新进入、离开不结束 |
| 8 | 全链路验收 | 全部 | 9.3 + 9.4 | 七条人工验收全部通过 |
