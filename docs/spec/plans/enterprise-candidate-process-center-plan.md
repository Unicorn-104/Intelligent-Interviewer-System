# 企业端候选人阶段通过看板方案

> 版本：v2.0（2026-12-10）
> 目标：为企业 HR 提供一个按投递维度查看候选人阶段通过情况的界面，并以此作为是否允许发送 Offer 的依据之一。
>
> 判定口径（已与 App 端对齐）：**AI 初筛与流程中每个笔试/面试/实操阶段各自按 0–100 的通过分独立判定、互不加权；任一阶段未达通过分即自动淘汰并终止投递；Offer 只能从「待发Offer」状态发出，且所有已到判定阶段必须已通过。**
>
> 「必填（`psg_is_required`）」**不是**当前判定依据，仅作为流程配置展示项。

## 0. 变更记录

| 版本 | 日期 | 变更内容 |
| --- | --- | --- |
| v1.0 | 2026-12-10 | 初版：以“模板必填阶段全部通过才允许发 Offer”为核心，新增投递维度流程中心页 |
| v2.0 | 2026-12-10 | 与 App 端实现对齐：判定模型改为“逐阶段通过分 + 独立判定 + 自动淘汰”；完成度面板改为阶段通过概览；接口结构改为复用 `buildProgress`；删除必填阶段闸门语义；§2.4 / §3 / §6 / §9 重写；新增 §11 维护与修改规范 |

## 1. 判定口径与名词约定

### 1.1 判定项与通过分

- 判定项 = `AI初筛` + 岗位流程中的每个阶段（笔试 / 面试 / 实操）。
- 每项满分 100，配置项为 `passScore`（0–100 整数），各项独立判定、互不加权。
- 得分规则：
  - AI 初筛：AI 评分。
  - 笔试 / 实操：百分制得分率；后端按试卷满分把 `passScore` 折算为绝对阈值（`JobStageDecisionService.examPassThreshold`）。
  - 面试：AI 面试报告总体分即本轮得分。
- 判定结果：
  - 有得分且 ≥ `passScore` → `PASSED`
  - 有得分且 < `passScore` → `FAILED`，并触发自动淘汰（投递终止，`STAGE_THRESHOLD_REJECTED`）
  - 无得分 → `PENDING`（不算通过，也不算未通过）
- 岗位无配置时按后端默认值回退（`t_pos_score_weight` 未迁移时不得报错，需继续可查看候选人）。

### 1.2 名词与字段对照

| 文档用词 | 后端字段 / 方法 | App 端对应 |
| --- | --- | --- |
| 阶段通过情况 | `JobStageDecisionService.buildProgress` 返回体 | 候选人卡「阶段通过情况」色块、`job_score_breakdown_sheet.dart` |
| 通过分 | `passScore`（百分制） | 「通过分设置」页 `job_score_weight_page.dart` |
| 已淘汰 | `eliminated` / `eliminatedStage` | 候选人卡「已淘汰」标记 |
| 当前阶段 | `currentStageName` | 弹层标题行 |
| 已通过数 | `passedCount` / `totalStages` | 弹层汇总行 |

> 约定：前端一律使用上表字段名，禁止自造 `completion`、`requiredCount` 等第二套口径。

## 2. 背景与现状

### 2.1 现有实现

| 位置 | 现状 | 问题 |
| --- | --- | --- |
| `e-app` 岗位候选人列表 | 已按 `score` 排序，展示「阶段通过情况」与「已淘汰」，可跳转调整通过分 | 仅移动端可见，PC 无对应视图 |
| `e-app/.../job_score_weight_page.dart` | 按类别分组的通过分配置页（0–100 滑块、恢复默认） | 配置能力只在 App |
| `JobStageDecisionService` | AI / 笔试 / 面试独立判定，未达分自动淘汰并终止投递 | 判定能力已具备，但无对外查询视图 |
| `enterprise_pc/.../candidates/process.vue` | 按 `talentId` 拉面试预约画时间线 | 只覆盖面试预约；无得分/通过分/淘汰；按人查询会混入多岗位 |
| 候选人列表 `selectApplicationList` | 已返回 `currentStage`、阶段进度字段 | PC 端未使用，仅有阶段名 |
| `OfferServiceImpl.sendOffer` | 只校验草稿状态与邮箱 | 无阶段闸门，可越过未开始阶段发 Offer |
| `OfferServiceImpl.advanceToOfferConfirmation` | 「已投递 / 招聘中」自动补齐为「待发Offer」 | 绕过淘汰判定，与闸门目标冲突 |
| `InterviewReviewServiceImpl.confirm / adjust` | 前端传 `isFinal`，后端照单全收 | 终面判定不可信；`completeInterviewNode` 传 `null` stageId |

### 2.2 数据链路

```
t_app_record（投递，status / 终止原因）
  └─ app_process_instance_id → t_process_instance（流程实例）
       ├─ pin_template_id → t_process_stage（模板阶段，psg_is_required 仅展示）
       └─ → t_process_instance_stage（阶段节点，pis_status / pis_result）
            ├─ pis_ref_id → t_sch_appointment（面试预约，apt_stage_id）
            └─ pis_ref_id → t_exam_record（笔试记录）
t_off_offer（Offer）
t_pos_score_weight（岗位通过分配置，缺失时回退默认）
```

判定结果落库位置：`t_app_record.status`（终止/招聘中/待发Offer）+ `t_process_instance_stage.pis_result`（节点通过/未通过）。

### 2.3 可复用的能力

- `JobStageDecisionService.items(posId)`：读取岗位判定项与通过分。
- `JobStageDecisionService.buildProgress(...)`：纯函数，输出 AI / 阶段 / 分类 / 当前阶段 / 淘汰状态，**PC 与 App 共用的唯一数据源**。
- `ProcessStageInstanceService.listNodes(instanceId)`：实例全部节点，用于抽屉里的历史尝试。
- `ProcessStageInstanceService.getOrCreate(...)`：按业务单据幂等建节点。
- `ApplicationStatusService.terminate / transition`：投递状态收口，禁止绕过直接改表。

## 3. 界面方案（PC）

### 3.1 入口与路由

- 新增路由：`/enterprise/applications/:applicationId/process`（按投递维度，避免一个候选人多岗位混在一起）。
- 候选人列表每行「查看流程」跳转该路由。
- 原 `/enterprise/candidates/:id/process` 保留为重定向（取该候选人最新一条投递），或直接下线。
- 新建 `candidates/application-process.vue`，旧 `process.vue` 下线。

### 3.2 页面结构

```
┌──────────────────────────────────────────────────────────────┐
│ 返回 │ 头像 姓名 [投递状态]  岗位名 · 投递编号                   │
│      简历 │ 阶段通过情况 │ （可发时）发送 Offer                  │
├──────────────────────────────────────────────────────────────┤
│ AI初筛 82/70 ✓ → 在线笔试 76/70 ✓ → AI面试 58/70 ✗（已淘汰）   │
├──────────────────────────────────────┬───────────────────────┤
│ 判定项列表                            │ 阶段通过概览           │
│ ┌──────────────────────────────────┐ │ 已判定 2/3 · 已通过 1  │
│ │ ② 在线笔试            已通过      │ │ 未通过：AI技术面试     │
│ │ 得分 76 / 通过分 70  · 12-01      │ │ 原因：低于通过分 12 分 │
│ │ 查看笔试报告 >                    │ │                       │
│ └──────────────────────────────────┘ │ 已经淘汰，无法发送      │
│ ┌──────────────────────────────────┐ │ Offer                 │
│ │ ③ AI技术面试          未通过      │ │ Offer 状态：未创建     │
│ │ 得分 58 / 通过分 70  · 12-08      │ │ [发送Offer]（禁用）    │
│ │ 查看评估报告 >                    │ │                       │
│ └──────────────────────────────────┘ │                       │
└──────────────────────────────────────┴───────────────────────┘
```

### 3.3 判定项卡片字段

| 字段 | 来源 | 展示 |
| --- | --- | --- |
| 名称 / 顺序 / 类型 | `stages[].name / sortOrder / type` | ① AI初筛、② 在线笔试 |
| 分类 | `stages[].category` | ai / exam / interview / practice 分组色 |
| 状态 | `stages[].status` | 已通过 / 未通过 / 待进行 |
| 得分与通过分 | `stages[].score`、`passScore` | `得分 76 / 通过分 70`；笔试注明绝对分 |
| 时间 | 节点 `pis_start_at / pis_end_at` 或预约时间 | 日期 |
| 关联业务 | `stageId` + 预约 / 笔试记录 | 「查看笔试报告」「查看评估报告」「进入会议」 |
| 面试官 | 预约面试官 | 姓名（仅面试类） |

> 不再展示「是否必填」标签。若产品确需展示，只做灰字说明“不参与判定”。

### 3.4 状态推导规则

统一由后端 `buildProgress` 产出，前端不得二次推断：

1. `score != null && score >= passScore` → **已通过**
2. `score != null && score < passScore` → **未通过**（该投递已自动淘汰）
3. `score == null` → **待进行**；若该阶段存在未结束预约/会话 → **进行中**
4. 投递 `status = NOT_HIRED` → 整体 **已淘汰**，即使已出分阶段全部通过（对应 `eliminated = true`）

补充：

- 缺考、已取消不产生 `FAILED`，表现为 `PENDING`；如需区分，必须由后端新增字段，前端不得用日期或节点状态自行判定。
- 同一阶段多次尝试（改期、补考）取最新一次已出分记录；`buildProgress` 已按“最近一次已出分”实现。
- 节点 `pis_stage_id` 为空的历史数据，用 `pis_ref_id → t_sch_appointment.apt_stage_id` 反查兜底，不做强迁移。

### 3.5 右侧阶段通过概览

- 统计：`passedCount / totalStages`、已判定数、待进行数。
- 未通过列表：阶段名 + `得分 / 通过分` + 淘汰原因（`eliminatedStage`）。
- 待进行列表：阶段名 + 当前预约时间（如有）。
- Offer 区域：显示 Offer 状态（未创建 / 草稿 / 审批中 / 已发送 / 已接受 / 已拒绝 / 已过期 / 已撤回）。
- 按钮规则（唯一口径）：
  - `eliminated = false`
  - 投递状态 = 待发Offer
  - 所有判定项 `score >= passScore`
  - Offer 为草稿
  - 四条同时满足才可点「发送Offer」，否则禁用并展示原因。

### 3.6 判定项详情抽屉

- 该阶段全部节点历史（第 N 次尝试、状态、结果、备注、操作人、时间）。
- 面试：场次、评估报告、逐字稿、录制回放入口。
- 笔试：答卷得分、监考记录入口。
- 操作：改期、取消、重新发起（复用现有调度接口）；调整通过分跳转对应设置页（权限允许时）。

## 4. 接口设计

### 4.1 投递阶段通过详情

`GET /enterprise/talent/applications/{applicationId}/process`

权限：`admin,biz_1,biz_2,biz_3`，并校验投递属于当前登录企业。

```json
{
  "applicationId": 1001,
  "talentId": 88,
  "candidateName": "张三",
  "positionId": 12,
  "positionTitle": "后端开发工程师",
  "appStatus": 2,
  "appStatusLabel": "待发Offer",
  "instanceId": 500,
  "templateId": 3,
  "templateName": "技术岗标准流程",
  "templateVersion": "v1.3",
  "progress": {
    "eliminated": false,
    "eliminatedStage": null,
    "passedCount": 2,
    "totalStages": 4,
    "currentStageName": "HR综合面试",
    "currentScore": 78,
    "currentPassScore": 70
  },
  "items": [
    {
      "key": "stage_7",
      "stageId": 7,
      "name": "在线笔试",
      "category": "exam",
      "type": 1,
      "status": "PASSED",
      "statusLabel": "已通过",
      "score": 76.0,
      "passScore": 70,
      "startAt": "2026-12-01 10:00:00",
      "endAt": "2026-12-01 11:00:00",
      "refType": "exam",
      "refId": 300,
      "appointmentId": null,
      "sessionId": null,
      "attempts": 1
    }
  ],
  "offer": { "offerId": 44, "status": 4, "statusLabel": "草稿" }
}
```

约束：`progress` 与 `items` 字段名必须与 `buildProgress` 输出一致，客户端不得改名。

### 4.2 复用接口

| 接口 | 用途 |
| --- | --- |
| `GET /enterprise/talent/{talId}` | 候选人基础信息 |
| `GET /enterprise/talent/{talId}/resume` | 简历弹窗 |
| `GET /enterprise/interview/list` | 面试场次 |
| `GET /enterprise/review/{sessionId}` | 面试评估报告 |
| `GET /enterprise/offer/list` | Offer 状态 |
| `POST /enterprise/interview/invite` | 安排下一阶段 |
| `POST /enterprise/offer/{offerId}/send` | 发送 Offer（含闸门） |
| `GET/PUT /enterprise/jobs/{posId}/score-weights` | 通过分读取 / 保存（与 App 共用） |

## 5. 后端实现

### 5.1 新增服务方法

`TalentPoolServiceImpl.getApplicationProcess(Long userId, Long applicationId)`

1. 解析企业 ID，校验投递归属。
2. 查询投递、候选人、岗位、流程实例、模板。
3. `JobStageDecisionService.items(positionId)` 取判定项与通过分。
4. 取该投递的笔试得分、面试得分，调用 `buildProgress(...)` 得到 `progress` 与 `items`。
5. `ProcessStageInstanceService.listNodes(instanceId)` 补充尝试次数与时间。
6. 查询最新 Offer 状态。
7. **禁止在此方法内重新实现判定逻辑**。

### 5.2 闸门判定（供流程详情与 Offer 共用）

新增只读方法 `TalentPoolService.checkStagesDecided(applicationId)`：

- 返回 `eliminated`、`pendingStages`（未出分阶段名）、`failedStages`（未通过阶段名）。
- 规则：AI 与每个流程阶段都必须已出分且 ≥ 通过分，且投递不是 `NOT_HIRED`。
- 不读取 `psg_is_required`（与 App 端一致）；若未来启用必填语义，必须先改 `JobPassScoreSupport.resolveItems` 并同步本文档 §1.1。

### 5.3 Offer 发送闸门

修改 `OfferServiceImpl.sendOffer`：

1. 校验 Offer 为草稿、候选人邮箱存在（原有）。
2. 定位投递（`candidateId + positionId`）。
3. 调用 `checkStagesDecided`，未通过时抛 `ServiceException`：
   `流程阶段未全部通过，暂不能发送 Offer：AI技术面试（58 / 70）。`
4. 通过后走原有邮件逻辑。

同时修改 `advanceToOfferConfirmation`：

- 删除「已投递 → 启动招聘 + 待发Offer」「招聘中 → 待发Offer」自动补齐分支；
- 仅允许 `待发Offer → 待确认Offer`；
- 否则直接抛异常，避免绕过淘汰判定。

### 5.4 终审改造

`InterviewReviewServiceImpl.confirm / adjust`：

- 不再由前端 `isFinal` 决定是否进入待发 Offer。
- 完成本轮节点后按后端数据判定：
  - 还有未出分的必做阶段 → 保持招聘中，按现有级联逻辑安排下一阶段；
  - 全部判定项已通过 → `passToPendingOffer`；
  - 存在未通过阶段 → 已由 `JobStageDecisionService` 淘汰，不再推进。
- 前端 `isFinal` 入参可保留但后端忽略，后续版本清理。

## 6. 必须先修的数据与配置缺陷

| 缺陷 | 位置 | 修法 |
| --- | --- | --- |
| HR 终审建节点 `stageId` 传 `null`（**仍未修**） | `InterviewReviewServiceImpl.completeInterviewNode` | 从预约 `apt_stage_id` 取值传入；仍按 `refId` 幂等 |
| 通过分配置忽略 `psg_is_required` | `JobPassScoreSupport.resolveItems` | 保持现状（全部参与）并写入文档；若启用必填，需同步改判定与两端展示 |
| 面试未配通过分时 `applyInterviewResult` 直接返回 | `JobStageDecisionService` | 给默认通过分（建议 70），否则该阶段永远 `PENDING` |
| 级联预约没有阶段信息 | `InterviewReviewMapper.insertCascadeAppointment` | 查询“下一个未出分阶段”，写入 `apt_stage_id/name/type/order` |
| 历史节点 `pis_stage_id` 为空 | 旧数据 | 查询时用 `pis_ref_id → t_sch_appointment.apt_stage_id` 兜底，不做强迁移 |
| 节点与阶段类型不完全对应 | AI/HR 面试都归面试组 | 以 `pis_stage_id` 优先，类型仅兜底 |

## 7. 前端实现方案

| 文件 | 说明 |
| --- | --- |
| `src/api/talent.js` | 新增 `getApplicationProcess(applicationId)` |
| `src/views/enterprise/candidates/application-process.vue` | 阶段通过看板页 |
| `src/views/enterprise/candidates/components/StagePassStepper.vue` | 横向阶段通过条（三态 + 淘汰态） |
| `src/views/enterprise/candidates/components/StagePassCard.vue` | 判定项卡片 |
| `src/views/enterprise/candidates/components/StageDetailDrawer.vue` | 详情抽屉 |
| `src/views/enterprise/candidates/components/PassOverviewPanel.vue` | 阶段通过概览 + Offer 操作 |
| `src/router/index.js` | 注册 `/enterprise/applications/:applicationId/process` |

交互：

- 页面加载并行请求流程详情、候选人详情、简历摘要。
- 点击卡片打开抽屉，按需加载该阶段场次 / 报告 / 笔试记录。
- 发送 Offer：已有草稿直接发送；无草稿先创建再发送；后端返回未通过阶段时展示明细。
- 按钮禁用时仍可点「查看原因」。

## 8. 分阶段实施

### Phase 1：只读阶段通过看板（不改业务行为）

1. 后端新增 `getApplicationProcess`，复用 `buildProgress`。
2. 前端新增看板、阶段通过条、卡片、概览面板、路由。
3. 候选人列表接入入口。
4. 此阶段 Offer 发送逻辑不变。

验证：候选人多岗位互不串阶段；笔试/AI 面试/HR 面试状态与得分正确；旧节点无 `pis_stage_id` 能反查归类。

### Phase 2：闸门与状态收口

1. 实现 `checkStagesDecided`。
2. `sendOffer` 接入校验。
3. 删除 `advanceToOfferConfirmation` 自动补齐。
4. 终审改为后端判定是否进入待发 Offer。
5. 前端 Offer 按钮按 `eliminated + 状态 + 判定项` 启用/禁用。

### Phase 3：数据与配置修复

1. 修 `completeInterviewNode` 的 `stageId`。
2. 修级联预约阶段字段。
3. 面试默认通过分。
4. 只读盘点：统计在途投递中被判淘汰/待判定的数量与原因。
5. 补自动化测试与人工验收。

## 9. 验收标准

| 场景 | 预期 |
| --- | --- |
| 某阶段得分低于通过分 | 投递已淘汰；`eliminated=true` 且 `eliminatedStage` 返回该阶段；Offer 按钮禁用；`sendOffer` 拒绝 |
| 所有判定项均已通过、投递为待发Offer、Offer 为草稿 | 可发送；发送后进入待确认 Offer |
| 存在待进行阶段 | 概览显示该阶段待进行；Offer 禁用；`sendOffer` 拒绝并列出阶段名 |
| 投递状态为已投递 / 招聘中 | 无法通过任何入口发 Offer；`advanceToOfferConfirmation` 不再补齐 |
| 面试未配通过分 | 该阶段显示待进行并提示未配置，不误判为通过或淘汰 |
| 旧节点无 `pis_stage_id` | 通过预约反查归类，不误判淘汰 |
| 同一候选人投递两个岗位 | 两个投递各自独立展示 |
| 非本企业用户访问 | 拒绝并提示无权访问 |
| PC 与 App 同一候选人 | 两端的通过数、当前阶段、淘汰状态完全一致 |

## 10. 风险与回滚

| 风险 | 处理 |
| --- | --- |
| 历史数据阶段缺失导致误判 | Phase 1 只读展示并盘点，Phase 2 上线前确认盘点结果 |
| 必填语义被误解 | 文档 §1.1 明确写“不参与判定”；如需启用必须先改后端并同步两端 |
| 前端与后端口径不一致 | 只认 `buildProgress`；前端禁止用日期、阶段顺序推断 |
| 误拦截影响招聘 | 保留未通过阶段明细与操作日志；如需临时放行，单独加显式开关，默认关闭 |
| 回滚 | 接口与页面均为新增；闸门可通过移除校验回滚；`stageId` 修复只影响新建数据 |

## 11. 维护与修改规范

本节约束后续所有围绕“阶段通过 / 淘汰 / Offer 闸门”的改动，PC、App、后端三方共同适用。

### 11.1 单一事实来源

- 判定结果只允许由 `JobStageDecisionService` 产出，展示结构只允许由 `buildProgress` 产出。
- 禁止在 Controller、Vue/Flutter 页面或 SQL 中另写一套“是否通过”的判断。
- 新增判定项（如新增“实操”阶段）必须走 `items()` 动态生成，不得硬编码阶段列表。

### 11.2 状态与字段约定

| 项 | 约定 |
| --- | --- |
| 状态枚举 | 仅 `PASSED` / `FAILED` / `PENDING`，前端文案固定为 已通过 / 未通过 / 待进行 |
| 淘汰 | 用 `eliminated` 布尔 + `eliminatedStage` 名称表达，不新增“已淘汰”状态值 |
| 通过分 | 统一 `passScore`，0–100 整数；笔试绝对阈值由后端换算，前端不换算 |
| 得分 | 统一 `score`；空值表示未出分，不用 0 代替 |
| 命名 | 新增字段先定后端名，再同步 PC / App，禁止客户端改名 |

### 11.3 两端一致性要求

- 同一候选人在 PC 与 App 上，`passedCount`、`currentStageName`、`eliminated` 必须完全一致。
- 同一语义使用同一文案（已通过 / 未通过 / 待进行 / 已淘汰 / 通过分）。
- 颜色语义一致：通过=成功色，未通过=危险色，待进行=中性色。
- 新增视图（如 PC 看板）上线前，需在 App 对应页面走一遍同样数据核对。

### 11.4 修改流程

1. **提案**：说明改哪个口径（得分规则 / 通过分 / 淘汰时机 / 闸门条件）。
2. **改文档**：更新对应章节，并在 §0 变更记录追加一行（版本号 +1）。
3. **改后端契约**：先改 `JobStageDecisionService` / `buildProgress` / 接口响应。
4. **改两端**：PC 与 App 同一 PR 周期内跟进，禁止只改一端就合并。
5. **补测试**：`JobStageDecisionServiceTest`、`JobPassScoreSupportTest`、Flutter 对应 widget test，PC 页面手工验收。
6. **写验证记录**：PR 描述中列出验证命令与人工验收结果，未验收保持 Draft。

### 11.5 文档规范

- 版本号规则：口径变更记 `vX.0`，措辞/补充记 `vX.Y`。
- 每次修改必须在 §0 追加记录，格式：`版本 | 日期 | 变更内容`。
- 删除既有口径时，不得直接抹掉，需在变更记录写明“删除原因 + 替代口径”。
- 文档中出现的字段名、状态值必须与代码一致；改代码必须同步改文档。
- 本文件为口径唯一依据，其他文档（UI 设计文档、数据库设计文档）引用时只做链接，不复述规则。

### 11.6 提交与评审

- Commit 使用 Conventional Commits，scope 用 `recruit` / `capp` / `eapp`，文档改动用 `docs(spec):`。
- 口径变更与页面新增分开提交，便于回滚。
- 评审检查清单：
  - [ ] 是否只改了一个端
  - [ ] 是否新增第二套判定逻辑
  - [ ] 字段名是否与 `buildProgress` 一致
  - [ ] 是否处理“未出分”与“历史无 stageId”
  - [ ] 是否更新 §0 变更记录
  - [ ] 是否有对应测试或验收记录

## 12. 待确认

1. 非必填阶段是否参与判定（当前：全部参与）。
2. 面试未配通过分时的默认值（建议 70）。
3. Offer 闸门是只校验状态，还是同时校验判定项得分（建议两者都校验）。
4. PC 看板是否提供“调整通过分”入口，还是仅跳转设置页。
5. 历史在途投递上线时是否统一豁免一次。
