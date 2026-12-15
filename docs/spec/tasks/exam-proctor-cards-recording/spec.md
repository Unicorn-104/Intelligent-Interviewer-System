# 笔试监考卡片化 · 屏幕共享 · 录制回放 实施规范

| 项目 | 内容 |
|------|------|
| 文档状态 | 草案（待评审，评审通过前不进入编码） |
| 版本 | v0.1 |
| 日期 | 2026-12-08 |
| 适用端 | 企业 PC（`enterprise_pc/RuoYi-Vue3`）、求职者 PC（`user-PC`）、后端（`backend`） |
| 建议分支 | `feature/exam-proctor-recording-YLX`（从最新 `origin/dev` 创建；若当前处于后期修复周期则用 `fix/late-bugfix-YLX`） |
| 关联文档 | [git.md](../git.md)、[development.md](../development.md)、[coding-style.md](../coding-style.md)、[AGENTS.md](../../../AGENTS.md) |

---

## 1. 背景与目标

### 1.1 背景

当前企业端「在线笔试管理 → 监考监控」页面只以表格展示**进行中**的考试（`t_exam_record.erc_status = 1`），存在以下不足：

- 未开始、已结束的笔试不可见，无法形成"全生命周期"入口。
- 监考页只有主机位、副机位两路摄像头，缺少屏幕共享画面、考生详细信息（含简历）与试卷信息。
- 笔试过程**没有录制**，结束后无法回看考试过程，也无法核验屏幕共享内容。

### 1.2 目标

1. 监考页改为**卡片列表**，展示企业下全部笔试（未开始、进行中、已结束；已取消单列）。
2. 三类卡片点击进入不同详情：
   - 未开始：考试信息 + 试卷信息 + 考生基本信息。
   - 进行中：主机位、副机位、**屏幕共享**实时画面 + 考生详细信息（含简历）+ 试卷信息。
   - 已结束：考试详情（成绩/作答/违规）+ **录制回放**（含屏幕共享内容）。
3. 候选人进入笔试答题页时**必须先开启屏幕共享**，随后服务端自动录制整场考试；面试官在已结束卡片中回放录制与共享屏幕内容。

### 1.3 非目标（本期不做）

- 不做 AI 自动作弊识别、键盘/剪贴板监控、进程白名单。
- 不做手机端（含 `c-app`、`e-app`）笔试与屏幕共享；屏幕共享仅支持桌面浏览器。
- 不做录制文件的分段剪辑、转码流水线、水印。
- 不做跨企业共享、对外下载链接、考生自助回放。
- 不改动面试会议（Conference）现有录制行为与接口语义。

---

## 2. 范围

### 2.1 涉及目录

```
backend/
  ruoyi-admin/          企业端、候选人端 Controller
  ruoyi-system/         监考、录制、结课调度 Service/Mapper
  doc/                  迁移与回滚 SQL
enterprise_pc/RuoYi-Vue3/src/
  views/enterprise/exam/    卡片列表与三类详情
  api/exam.js
  router/index.js
user-PC/src/
  views/agent/pages/exam-room.vue
  api/agent/exam.js（仅在确有必要时）
docs/spec/tasks/exam-proctor-cards-recording/
  spec.md
```

### 2.2 明确不修改

- `c-app/`、`e-app/`、`admin_pc/`。
- 面试 `/system/conference/**` 现有对外契约（仅允许内部抽取共享工具类）。
- `t_exam_question`、组卷、判分规则等既有业务逻辑（只读引用）。
- 已存在的 SQL 删除脚本、历史数据。

---

## 3. 术语

| 术语 | 含义 |
|------|------|
| 场次（schedule） | `t_exam_schedule`，一次笔试安排，可分配多名候选人 |
| 考试记录（record / attempt） | `t_exam_record`，一名候选人在一个场次下的一次答题尝试 |
| 卡片 | 列表中的一项，默认 = 一个「考生 × 场次」 |
| 主机位 | 候选人电脑摄像头，LiveKit identity `exam-main-{talId}` |
| 副机位 | 候选人手机扫码加入的摄像头，identity `exam-sub-{recordId}` |
| 屏幕共享 | 候选人桌面共享画面，LiveKit 轨道 `Track.Source.ScreenShare` |
| Egress | LiveKit 服务端录制组件，输出 MP4 |
| 监考员 | 企业端具备 `admin / biz_1 / biz_2 / biz_3` 角色且属于该企业的账号 |

---

## 4. 现状与差距

| 能力 | 现状 | 差距 |
|------|------|------|
| 监考列表 | 表格，仅 `erc_status=1`（`ExamMonitorMapper.selectOngoingRecords`） | 需全状态卡片、分页、筛选 |
| 监考详情 | 主机位 + 副机位，无简历/试卷/共享画面（`proctor-room.vue`） | 增加屏幕共享轨道、考生档案、试卷概要 |
| 未开始/已结束详情 | 无 | 新建两个页面 |
| 屏幕共享 | 候选人端只 `setCameraEnabled(true)`，无屏幕共享 | 开考前强制共享 + 中断检测 |
| 笔试录制 | 无；Egress 仅用于面试（`ConferenceServiceImpl.startRecording`） | 起录/停录、状态回填、回放 |
| 录制回放 | 面试有签名流式播放（`/system/conference/recordings/{id}/stream`） | 复用签名与文件解析逻辑到笔试 |
| 历史数据 | 无录制字段 | 迁移 + 回滚脚本 |

---

## 5. 总体方案

### 5.1 架构

```
候选人 user-PC（HTTPS 5180）
  └─ exam-room.vue
       ├─ 开考前：摄像头 + 副机位 + 屏幕共享（LiveKit 发布）
       └─ 开始考试 → POST /candidate/exam/schedule/{id}/start
                          │
                          ▼
backend（8080）
  ├─ ExamMonitorService：overview / 状态推导 / 监考令牌
  ├─ ExamRecordingService：Egress 起停、webhook 收敛、回放签名
  └─ LiveKitEgressService（复用）：StartRoomCompositeEgress / StopEgress
                          │
                          ▼
LiveKit Server（7880）── Egress（MP4）
                          │  webhook（track_published / track_unpublished / egress_ended）
                          ▼
                 /system/conference/webhook/livekit
                          │
                          ▼
                upload/recording/exam/{yyyy}/{MM}/{dd}/{recordId}.mp4
                          │
                          ▼
企业 PC（10081）
  ├─ proctor.vue（卡片列表）
  ├─ proctor-preview.vue（未开始）
  ├─ proctor-room.vue（进行中）
  └─ proctor-review.vue（已结束 + 回放）
```

### 5.2 考试状态机（卡片）

```
     场次未开始/候选人未入场            设备检测/已开考
[未开始] ────────────────────► [进行中] ────────────────► [已结束]
     │                          │   交卷/超时/缺考/场次结束     │
     │ 场次取消                  │                              │
     └────────────► [已取消] ◄───┘（取消仅到场次级，进行中记录不受理取消）
```

### 5.3 录制状态机（`t_exam_record.erc_recording_status`）

```
NULL（未录制）
  └─ 起录成功 → 0（录制中）
                  ├─ egress_ended 且文件存在 → 1（已完成）
                  └─ 起录失败 / egress_ended 异常 → 2（异常，记录原因）
```

### 5.4 关键时序

**开考（先共享、后录制）**

```
候选人：设备检测完成 → 点击「共享屏幕」→ 浏览器授权成功 → LiveKit 发布 ScreenShare
      → 「开始考试」可点击 → POST start
后端：校验场次/记录 → record 0→1 → 事务提交 → 异步启动 Egress（EXAM-{recordId}）
Egress：开始录制 room composite（grid），文件写入 upload/recording/exam/...
```

**考试中**

```
候选人停止共享 → LiveKit track_unpublished(screen_share)
  → 前端遮罩提示恢复共享 + 上报违规（type=screen）
  → webhook 将 erc_screen_share_status 置 2；监考卡片状态变灰
候选人重新共享 → track_published(screen_share) → 状态置 1；录制不中断（同一 MP4）
```

**结束**

```
交卷 / 超时自动交卷 / 缺考收口
  → 停录（stopEgress）+ 记录状态收敛
  → webhook egress_ended 回填文件大小、结束时间、状态
  → 已结束卡片可播放（签名 URL）
```

---

## 6. 功能规范

### 6.1 卡片列表（改造 `proctor.vue`）

#### 6.1.1 卡片粒度

- **默认方案 A**：一张卡 = 一个「考生 × 场次」；未开始候选人也出卡，数据源为 `t_exam_schedule_candidate`。
- 备选方案 B：一张卡 = 一个场次，进入后选择考生。若评审选择 B，本文件 5、6、8、9 章相应调整为场次级聚合。
- 决策未确认前，不开始编码（见第 18 章）。

#### 6.1.2 展示范围

- 本企业岗位（`t_pos.pos_company_id`）下、未撤销（`esc_revoked_at IS NULL`）的分配。
- 默认查询时间范围：场次结束时间在近 90 天内；更早数据通过筛选条件查询。
- 已取消场次（`esd_status=3`）默认不出现在"全部"Tab，单列"已取消"Tab。

#### 6.1.3 状态推导规则（后端唯一口径）

按以下优先级从上到下匹配，命中即止：

| 优先级 | 条件 | examState |
|--------|------|-----------|
| 1 | 场次 `esd_status = 3` | `cancelled` 已取消 |
| 2 | 记录 `erc_status IN (2,4)` | `finished` 已结束（已交卷/已评分） |
| 3 | 记录 `erc_status = 3` | `finished` 已结束（缺考） |
| 4 | 记录 `erc_status = 1` | `ongoing` 进行中（超时未收口时附加 `overdue=true`） |
| 5 | 记录 `erc_status = 0` 且当前时间 ≥ 场次开始 | `ongoing` 进行中（设备检测/待开考） |
| 6 | 当前时间 < 场次开始 | `pending` 未开始 |
| 7 | 当前时间 ≥ 场次结束且无记录 | `finished` 已结束（缺考，`recordId` 可为空） |

> 状态推导必须在 SQL 聚合中完成，禁止前端二次推断；禁止逐条 N+1 查询。

#### 6.1.4 卡片字段

| 字段 | 说明 |
|------|------|
| 头像/姓名 | `sys_user.nick_name`，沿用 `MiniAvatar` |
| 岗位 / 试卷 | `pos_title` / `epa_name` |
| 时间 | 场次开始～截止、实际开考时间 |
| 状态标签 | 未开始 / 进行中 / 已结束 / 缺考 / 已取消 |
| 双机位 | 强制 / 不强制 |
| 在线点 | 副机位在线、屏幕共享中 |
| 违规数 | `t_exam_violation` 计数 |
| 录制状态 | 未录制 / 录制中 / 已完成 / 异常 |
| 得分 | 已结束且有成绩时展示 |

#### 6.1.5 交互与刷新

- 顶部：状态 Tab（全部 / 未开始 / 进行中 / 已结束 / 已取消）+ 关键字搜索 + 手动刷新。
- 排序：进行中优先；同状态内未开始按开始时间升序，其余按开始时间降序。
- 分页：`pageNum/pageSize`，默认 1/20，最大 50；"全部"Tab 仍分页。
- 轮询：进行中 8 秒；其他状态 60 秒；`document.hidden` 时暂停轮询，`visibilitychange` 恢复时立即刷新一次。
- 卡片点击：
  - `pending` → `proctor-preview.vue`
  - `ongoing` → `proctor-room.vue`
  - `finished` → `proctor-review.vue`
- 空态、加载态、接口失败的提示文案必须明确，不允许空白页面。

### 6.2 未开始详情（新增 `proctor-preview.vue`）

内容分三块，均为只读：

1. **考试信息**：岗位、场次时间、时长、最大次数、及格线、双机位要求、开考/截止、状态。
2. **试卷信息**：试卷名称、总分、题目数量、题型分布、时长（复用 `GET /enterprise/exam/schedules/{id}` 与 `GET /enterprise/exam/papers/{id}`，只展示概要，不展示答案）。
3. **考生信息**：姓名、联系方式（脱敏）、应聘岗位、投递状态；简历摘要与 PDF 预览入口（`/enterprise/talent/{talId}`、`/enterprise/talent/{talId}/resume`）。

限制：

- 未开始卡片不提供任何"代考生开考""修改试卷"操作。
- 简历 PDF 只在登录态内通过后端接口获取，不允许直链静态文件。

### 6.3 进行中详情（改造 `proctor-room.vue`）

#### 6.3.1 布局

```
┌──────────────────────────────────────────────┬────────────────┐
│ 主画面：屏幕共享（未共享时显示主机位）          │ 考生信息        │
│                                              │  ├ 基本信息     │
│                                              │  ├ 简历摘要/预览 │
│                                              │  ├ 试卷信息     │
│                                              │  ├ 违规记录     │
│                                              │  └ 录制/共享状态 │
├──────────────────────┬───────────────────────┤                │
│ 主机位（小窗）        │ 副机位（小窗）          │                │
└──────────────────────┴───────────────────────┴────────────────┘
```

- 屏幕共享轨道存在时占主画面，摄像头降为小窗；共享结束自动恢复为主机位。
- 顶部固定显示：考生、岗位、试卷、剩余时间、违规数、"录制中"标识。

#### 6.3.2 轨道订阅规则

- 只订阅 `exam-main-*` 与 `exam-sub-*` 的 `Camera`、`ScreenShare` 视频轨道。
- `ScreenShare` 仅接受 `exam-main-*` 参与者；`exam-sub-*` 的共享轨道忽略。
- 监考员令牌 `canPublish=false`，不得向房间发布音视频。
- 断线重连：最多自动重试 3 次，间隔 2s/4s/8s；失败展示"连接失败 + 重试"按钮，不静默失败。

#### 6.3.3 限制

- 监考页不提供录制开关；录制由服务端在开考时自动开启（见 6.6）。
- 监考员离开页面不影响录制与候选人答题。
- 页面不得展示试卷答案、标准答案、其他考生信息。

### 6.4 已结束详情（新增 `proctor-review.vue`）

1. **考试详情**：场次与试卷信息、开考/交卷时间、用时、得分、通过状态、客观/主观得分、评语、违规列表（复用 `GET /enterprise/exam/results/{recordId}`，不足字段以只读方式补充）。
2. **作答详情**：按题展示作答内容与得分；主观题评分入口沿用现有判分能力（不在本期改造范围）。
3. **录制回放**：
   - 有录制：内嵌播放器，支持进度拖动、倍速、全屏；支持 Range 请求。
   - 录制异常/未录制：展示明确文案与原因，不展示空白播放器。
   - 录制文件默认不允许候选人访问；企业端默认在线播放，是否允许下载由第 18 章决策项确定。

### 6.5 屏幕共享规范

#### 6.5.1 开考前强制

- 设备检测顺序：摄像头 → 副机位（强制双机位时）→ 屏幕共享 → 开始考试。
- `开始考试` 按钮仅在以下条件全部满足时可用：
  1. 主机位摄像头已发布；
  2. 强制双机位时副机位在线；
  3. 屏幕共享轨道已发布。
- 浏览器不支持 `navigator.mediaDevices.getDisplayMedia` 时，展示不支持提示并禁止开考；不得降级为"无共享开考"。

#### 6.5.2 考试中中断

- 监听 `RoomEvent.LocalTrackUnpublished`（ScreenShare）：立即弹出不可关闭的遮罩，提示"屏幕共享已停止，请立即恢复"，提供"重新共享"按钮（浏览器要求用户手势）。
- 同一场次内中断超过 30 秒未恢复，记录一次违规（`t_exam_violation` 新增类型 `screen`），并在监考列表与详情中可见。
- 不因共享中断而暂停答题计时（计时与场次规则不变）。

#### 6.5.3 兼容性与限制

- 仅支持桌面端 Chrome / Edge ≥ 100（推荐），Firefox 最新版可用；Safari 不保证。
- 页面必须运行在 HTTPS 或 `localhost`（user-PC 已为 HTTPS 5180），否则 `getDisplayMedia` 不可用。
- 浏览器允许候选人自主停止共享，系统**无法技术上阻止**，只能告警、记违规、留痕。
- 共享整个屏幕时，浏览器可能对最小化/切换桌面产生黑屏，属于浏览器行为，需在考生须知中明示。

### 6.6 录制规范

#### 6.6.1 触发点

| 动作 | 后端行为 |
|------|----------|
| `startExam` 成功（record 0→1） | 事务提交后**异步**起录，不阻塞开考响应 |
| `submitExam` 成功 | 事务提交后异步停录 |
| 超时自动交卷 / `ExamSettlementScheduler` 收口 | 停录 |
| webhook `egress_ended` | 回填录制状态、文件大小、结束时间 |
| 起录失败 | 记录 `erc_recording_status=2` 与原因，**不影响考试** |

#### 6.6.2 录制内容

- 使用 `StartRoomCompositeEgress`，`layout=grid`，`audio_only=false`，输出 MP4。
- 同一房间内主机位、副机位、屏幕共享按 LiveKit 合成规则进入同一画面。
- 一次考试最多一段录制；共享中断后恢复不新建文件。
- 录制文件命名：`exam/{yyyy}/{MM}/{dd}/{recordId}-{timestamp}.mp4`，写入与面试录制相同的 `EGRESS_OUTPUT_ROOT`。

#### 6.6.3 幂等与并发

- 同一 record 同时只允许一个"录制中"任务；起录前先做条件更新/行锁，重复调用直接返回已有任务。
- 停录以 `erc_egress_id` 定位，重复停录不报错。
- webhook 可能重复投递，全部按"条件更新 + 幂等"处理。

#### 6.6.4 回放

- 回放地址为后端签名 URL，不暴露物理路径，不允许直接在 `/profile/**` 下访问笔试录制。
- 签名参数：`exp`、`uid`、`sig`；`sig = HMAC-SHA256("exam-recording-playback|recordId|uid|exp")`，Base64URL。
- 默认有效期 30 分钟；每次打开详情重新签发。
- 流式接口必须校验：签名、过期时间、当前账号所属企业与记录一致。
- 支持 HTTP Range（拖动进度条）。

---

## 7. 接口规范

### 7.1 通用约定

- 前缀：企业端 `/enterprise/exam/**`，候选人端 `/candidate/exam/**`。
- 鉴权：企业端 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")`；候选人端需登录且校验记录归属。
- 返回：成功 `AjaxResult`，列表 `TableDataInfo`；时间为 `yyyy-MM-dd HH:mm:ss`。
- 失败：统一 `ServiceException` 中文口径；禁止把第三方错误原文（含令牌、地址）直接返回前端。
- 分页：`pageNum` 默认 1，`pageSize` 默认 20，最大 50。

### 7.2 新增接口

#### 7.2.1 监考总览

```
GET /enterprise/exam/monitor/overview
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| examState | string | 否 | all / pending / ongoing / finished / cancelled，默认 all |
| keyword | string | 否 | 考生姓名、岗位、试卷模糊匹配 |
| pageNum / pageSize | int | 否 | 分页 |

响应 `rows[]`：

| 字段 | 类型 | 说明 |
|------|------|------|
| recordId | long | 无记录时为 null |
| scheduleId | long | 场次 ID |
| talId | long | 候选人 ID |
| applicationId | long | 投递 ID，用于简历预览 |
| candidateName | string | 考生姓名 |
| positionTitle | string | 岗位 |
| paperName | string | 试卷 |
| startAt / deadlineAt | string | 场次时间 |
| examState | string | pending / ongoing / finished / cancelled |
| overdue | boolean | 进行中但已超过截止时间 |
| forceDualCamera | int | 0/1 |
| subOnline | boolean | 副机位在线 |
| screenShareOnline | boolean | 屏幕共享中 |
| violationCount | int | 违规次数 |
| recordingStatus | int/null | null/0/1/2 |
| score | decimal/null | 总分 |

#### 7.2.2 录制信息

```
GET /enterprise/exam/monitor/record/{recordId}/recording
```

响应：`recordingStatus`、`url`（签名，未完成时为 null）、`startedAt`、`endedAt`、`size`、`error`。

#### 7.2.3 录制流式播放

```
GET /enterprise/exam/recordings/{recordId}/stream?exp={exp}&uid={uid}&sig={sig}
```

- 返回 `video/mp4` 流，支持 Range。
- 校验失败返回 403；过期返回 403；记录不属于当前企业返回 404（避免泄露存在性）。
- 接口对登录态开放，签名中的 `uid` 必须与当前登录用户一致。

### 7.3 修改接口（行为变更）

| 接口 | 变更 | 兼容要求 |
|------|------|----------|
| `POST /candidate/exam/schedule/{id}/start` | 成功后异步起录 | 响应结构不变；起录失败不回滚开考 |
| `POST /candidate/exam/record/{id}/submit` | 成功后异步停录 | 响应结构不变；停录失败不影响交卷 |
| `GET /enterprise/exam/monitor/ongoing` | 保留，内部改为调用新聚合逻辑或标记废弃 | 旧字段不得删除，直至前端切换完成 |

### 7.4 Webhook 扩展

- 地址沿用 `/system/conference/webhook/livekit`。
- 校验 `X-Webhook-Token` 与 `livekit.webhook-token` 一致；为空或不一致直接拒绝。
- 事件时间与服务器时间偏差超过 ±5 分钟拒绝（防重放）。
- 仅处理 `room.name` 以 `EXAM-` 开头的事件，其余走原面试逻辑，互不影响。

| 事件 | 处理 |
|------|------|
| `track_published` 且 `source=screen_share` 且 identity 以 `exam-main-` 开头 | `erc_screen_share_status=1`；若考试进行中且未录制，兜底起录 |
| `track_unpublished` 且 `source=screen_share` | `erc_screen_share_status=2` |
| `egress_ended` | 按 `erc_egress_id` 回填状态、大小、结束时间 |

---

## 8. 数据模型与迁移规范

### 8.1 变更内容

仅扩展 `t_exam_record`，不新建表：

```sql
ALTER TABLE t_exam_record
  ADD COLUMN erc_egress_id varchar(64) DEFAULT NULL COMMENT 'LiveKit Egress 任务ID',
  ADD COLUMN erc_recording_status tinyint DEFAULT NULL COMMENT '录制状态：NULL-未录制，0-录制中，1-已完成，2-异常',
  ADD COLUMN erc_recording_url varchar(500) DEFAULT NULL COMMENT '录制文件相对路径',
  ADD COLUMN erc_recording_error varchar(500) DEFAULT NULL COMMENT '录制失败原因',
  ADD COLUMN erc_recording_size bigint DEFAULT NULL COMMENT '录制文件大小（字节）',
  ADD COLUMN erc_recording_started_at datetime DEFAULT NULL COMMENT '起录时间',
  ADD COLUMN erc_recording_ended_at datetime DEFAULT NULL COMMENT '停录/收敛时间',
  ADD COLUMN erc_screen_share_status tinyint NOT NULL DEFAULT 0 COMMENT '屏幕共享：0-未共享，1-共享中，2-已停止';
CREATE INDEX idx_erc_egress_id ON t_exam_record (erc_egress_id);
```

### 8.2 迁移规范

- 文件：`backend/doc/migration_exam_recording_20261208.sql`，回滚：`backend/doc/rollback_exam_recording_20261208.sql`。
- 必须**幂等**：新增列前查询 `information_schema.columns`，已存在则跳过；索引用同样的存在性判断。
- 只允许新增列/索引，不允许修改或删除既有列、不允许改数据。
- 迁移脚本必须可单独执行，不依赖应用启动。
- **由人工按顺序执行**，Agent 不自动执行生产/共享环境数据库变更。
- 回滚顺序：先停用录制开关 → 再执行回滚 SQL → 最后回滚代码。
- 回滚 SQL 与迁移 SQL 必须同时评审、同时入库。

### 8.3 兼容与历史数据

- 历史记录：字段为 NULL/0，列表显示"未录制"，不影响任何既有查询。
- 旧接口不依赖新字段；新字段读取必须容忍 NULL。
- 已结束但无录制记录不视为异常。

---

## 9. 后端实现规范

### 9.1 分层与命名

- Controller 只做参数接收与权限，业务放 Service；SQL 放 Mapper XML。
- 新增 `ExamRecordingService` / `ExamRecordingServiceImpl`，接口放 `com.ruoyi.enterprise.service`。
- 复用 `ILiveKitEgressService`，不复制 Twirp/JWT 逻辑。
- 面试录制的签名/文件解析逻辑抽取为共享工具（例如 `RecordingPlaybackSupport`），笔试与面试共用；不得复制粘贴两份 HMAC 实现。

### 9.2 事务与异步

- `startRecording` / `stopRecording` 使用 `@Transactional`；先落库占用（行锁或条件更新），再调用 Egress。
- Egress 调用必须在事务**提交后异步**执行（`TransactionSynchronization.afterCommit` + 有界线程池），避免 10 秒 HTTP 超时拖慢开考/交卷。
- 异步失败只更新录制状态为 2，不抛出到主流程。
- 事务回滚时必须补偿停止已启动的 Egress（沿用面试录制现有做法）。

### 9.3 幂等与并发

- 起录前查询并锁定 `t_exam_record`（`SELECT ... FOR UPDATE` 或条件更新 `WHERE erc_recording_status IS NULL OR erc_recording_status = 2`）。
- 停录按 `erc_egress_id` 条件更新，重复调用返回成功。
- webhook 处理全部条件更新，重复投递不得产生第二条状态。
- 不允许在无锁情况下"先查后写"。

### 9.4 异常与降级

- Egress 未配置/不可用：`erc_recording_status=2`，`erc_recording_error` 写明原因；考试继续。
- LiveKit 录制失败不得抛出到 `startExam` / `submitExam` 的响应。
- 回放文件缺失：返回 404 + "录制文件不存在或已清理"，记录日志（不含路径中的敏感信息）。

### 9.5 日志规范

- 记录 `recordId`、`egressId`、动作、结果、耗时。
- 禁止打印：LiveKit token、JWT、API Secret、简历内容、作答内容、完整文件绝对路径。
- 生产日志级别 INFO；调试细节用 DEBUG。

---

## 10. LiveKit / Egress 规范

### 10.1 房间与身份

| 项 | 规范 |
|----|------|
| 房间名 | `EXAM-{recordId}`，与面试 `INTERVIEW-*` 不冲突 |
| 候选人主机位 | `exam-main-{talId}`，可发布、可订阅 |
| 副机位 | `exam-sub-{recordId}`，可发布、可订阅 |
| 监考员 | `exam-proctor-{userId}`，`canPublish=false`、`canSubscribe=true` |
| 令牌有效期 | 至少覆盖 4 小时长卷场景（沿用 `examTtlSeconds`） |

### 10.2 配置项（只列 key，不写密钥）

```yaml
livekit:
  api-key: <必填>
  api-secret: <必填>
  url: <必填>
  egress-url: <必填>
  webhook-token: <必填，与 LiveKit Server 一致>

exam:
  recording:
    enabled: true          # 总开关；关闭后不自动录制，考试不受影响
    keep-days: 30          # 录制保留天数
    max-concurrent: 10     # 全企业同时录制上限
```

- 新增配置必须有默认值，缺失时不得导致启动失败。
- `exam.recording.enabled=false` 时：不调用 Egress，状态保持 NULL，前端显示"未录制"。

### 10.3 部署与资源限制

- Egress 依赖 Redis，须与 LiveKit Server 同一实例（沿用 `deploy/livekit/egress.yaml`）。
- 录制输出目录必须与后端 `ruoyi.profile` 映射一致；容器与宿主机路径映射必须写入部署文档。
- 全企业同时录制数超过 `max-concurrent` 时：该场次 `erc_recording_status=2`，原因"录制并发已满"，考试继续。
- 录制期间 Egress 合成占 CPU，建议按并发上限规划机器资源；不在本期做自动扩容。
- 保留策略：超过 `keep-days` 的录制由定时任务清理文件并清空 `erc_recording_url`，`erc_recording_status` 保留历史状态。

---

## 11. 安全与合规

- **多租户隔离**：所有监考、回放接口必须校验 `pos.pos_company_id = 当前企业`；越权统一返回 404/无权访问，不泄露存在性。
- **候选人隔离**：`/candidate/exam/**` 只允许操作本人记录；副机位接口凭 `erc_sub_camera_token` 校验。
- **回放安全**：签名 URL 绑定 `recordId + uid + exp`；不提供公开静态目录；禁止把录制文件放到可直接访问的 `/profile/upload/recording/exam` 路径。
- **隐私告知**：设备检测页必须显著提示"本次笔试将录制摄像头、副机位画面与屏幕共享内容"，并提供同意勾选；未同意不得开始。
- **简历/个人信息**：仅企业内有权限角色可见；接口返回脱敏联系方式；禁止在日志与前端埋点中输出。
- **凭据**：LiveKit/Egress 密钥、webhook token 只存在于配置文件，不进入代码库、不写入文档示例值、不出现在接口响应。
- **数据保留**：录制按保留天数清理；清理必须同时删除文件与清空 URL，避免出现"有状态无文件"。

---

## 12. 前端实现规范

### 12.1 结构与命名

- 企业端页面放 `src/views/enterprise/exam/`，新增 `proctor-preview.vue`、`proctor-review.vue`；沿用现有页面命名与目录。
- API 统一放 `src/api/exam.js`；不新建重复请求工具。
- 路由新增：
  - `/enterprise/exam/proctor/preview`（name: `EnterpriseExamProctorPreview`）
  - `/enterprise/exam/proctor/review`（name: `EnterpriseExamProctorReview`）
- 统一通过 `recordId` / `scheduleId` 查询参数传递上下文。

### 12.2 组件与样式

- 复用 `MiniAvatar`、`ToastMessage`、`FaceGuideOverlay`、现有图标组件。
- 颜色、圆角、间距使用现有 CSS 变量，不新增全局样式。
- 卡片布局响应式：≥1400px 三列、≥1000px 两列、其余单列。
- 不引入新的 npm 依赖；不升级 `livekit-client` 大版本。

### 12.3 状态与轮询

- 进行中列表 8 秒轮询；页面隐藏时暂停；切换 Tab 或返回列表立即刷新。
- 详情页仅在"进行中"时轮询；已结束页面不轮询。
- 所有请求必须有 loading、空态、错误态；错误提示使用现有 toast，不弹 alert。

### 12.4 候选人端（`exam-room.vue`）

- 屏幕共享步骤必须出现在"开始考试"之前；未共享时按钮禁用并说明原因。
- 共享中断遮罩不可点击关闭，只能"重新共享"或"交卷"。
- 断网重连后恢复共享状态检测；不得因重连判定为中途放弃。
- 交卷/超时后停止所有轨道并断开房间，避免占用 Egress。

### 12.5 兼容与可访问性

- 关键按钮具备明确的禁用原因文案。
- 不依赖仅桌面端可用的 API 以外的特性；对不支持的浏览器给出明确提示页。
- 视频元素统一 `playsinline`、静音自动播放，避免被浏览器拦截。

---

## 13. 测试与验收

### 13.1 后端

- 单元测试：
  - 状态推导：未开始 / 进行中 / 已交卷 / 缺考 / 已取消 / 超时未收口。
  - 起录幂等：重复调用只产生一个 egressId。
  - 停录幂等：重复调用不报错。
  - webhook 幂等：重复 `egress_ended` 不重复写。
  - 越权：其他企业 recordId 返回无权访问。
  - 签名回放：过期、uid 不匹配、签名错误均拒绝。
- 命令：`cd backend && mvn -pl ruoyi-system,ruoyi-admin -am test`（至少编译通过，相关模块测试通过）。

### 13.2 前端

- 企业端 `npm run build` 通过；用户端构建通过。
- 无新增依赖、无控制台报错。

### 13.3 端到端用例

| 编号 | 前置 | 步骤 | 期望 |
|------|------|------|------|
| E2E-01 | 场次已分配未开始 | 打开监考页 | 出现未开始卡片，点击进入预览页，展示考试+试卷+考生信息 |
| E2E-02 | 候选人未共享屏幕 | 进入答题页点击开始 | 无法开始，提示先共享屏幕 |
| E2E-03 | 候选人已共享 | 开始考试 | 监考页出现进行中卡片，可见主机位/副机位/屏幕共享 |
| E2E-04 | 进行中 | 候选人停止共享 | 考生端遮罩告警并记违规；监考页共享状态变灰 |
| E2E-05 | 进行中 | 候选人重新共享 | 状态恢复，考试计时不受影响 |
| E2E-06 | 进行中 | 监考页查看考生信息 | 可见简历摘要/预览与试卷概要 |
| E2E-07 | 候选人交卷 | 等待录制收敛 | 卡片变已结束，录制状态变为已完成 |
| E2E-08 | 已结束 | 打开回放 | 可播放，画面包含摄像头与屏幕共享内容，可拖动进度 |
| E2E-09 | Egress 不可用 | 开始考试 | 考试正常进行，录制状态为异常并显示原因 |
| E2E-10 | 超时自动交卷 | 等待收口 | 录制停止、状态收敛、卡片变已结束 |
| E2E-11 | 其他企业账号 | 访问本企业 recordId | 拒绝访问，不泄露数据 |

### 13.4 验收标准（DoD）

- 第 6 章所有功能点可演示，E2E 用例 01–11 全部通过。
- 后端相关测试通过，企业端与用户端可构建。
- 迁移与回滚脚本齐备、经评审；迁移已在测试库执行并验证回滚。
- 无明文密钥、无真实个人信息进入代码/日志/文档。
- 关闭 `exam.recording.enabled` 后，除录制外所有功能正常。

### 13.5 不纳入本期验收

- 真实公网/多机位并发压测。
- Safari、移动端屏幕共享。
- 录制画质的主观评分标准。
- 生产环境数据库迁移执行。

---

## 14. 实施阶段与提交规范

### 14.1 阶段拆分

| 阶段 | 范围 | 交付物 | 验证 |
|------|------|--------|------|
| P1 | 聚合查询与状态推导 | overview 接口 + 单测 | 接口返回各状态正确 |
| P2 | 卡片列表 + 未开始/进行中页面 | 三个页面 + 路由 + API | 构建通过 + E2E-01/06 |
| P3 | 候选人屏幕共享与强制开考 | exam-room 改造 | E2E-02/04/05 |
| P4 | 录制后端与回放 | 迁移、录制服务、webhook、签名回放 | E2E-07/09/10 |
| P5 | 已结束页面与联调 | review 页面 + 全量回归 | E2E-08/11 + DoD |

### 14.2 提交规范

- 每个可独立验证的子功能一个 Conventional Commit，例如：
  - `feat(exam): 新增笔试监考全量卡片聚合接口`
  - `feat(exam): 新增笔试未开始与已结束详情页`
  - `feat(exam): 候选人开考前强制屏幕共享`
  - `feat(exam): 笔试过程自动录制与回放`
  - `test(exam): 补充监考状态与录制幂等用例`
- 禁止把无关修改、构建产物、日志、APK、本机配置夹带进提交。
- 分支与 PR 遵循 `AGENTS.md`：`feature/* -> dev -> main`，PR 说明范围、接口影响、验证命令、风险与回滚；未完成门禁保持 Draft。

---

## 15. 风险与回滚

| 风险 | 影响 | 应对 |
|------|------|------|
| Egress 不可用/过载 | 无录制 | 录制失败不阻断考试；状态异常可见；并发上限保护 |
| 屏幕共享被候选人停止 | 录制内容缺失 | 遮罩告警 + 违规记录 + 监考可见 |
| 合成画面屏幕内容不清晰 | 回放核验困难 | 默认 720p 预设；必要时增加屏幕共享独立 Track Egress（后续项） |
| 录制文件占用存储 | 磁盘压力 | 保留天数清理任务 + 并发上限 |
| webhook 丢失 | 状态不收敛 | 定时任务扫描长时间"录制中"记录并兜底收敛 |
| 迁移遗漏 | 接口报错 | 迁移先行、幂等脚本、回滚脚本、发布检查单 |
| 历史无录制记录 | 页面空播放器 | 未录制态明确展示，不报错 |

**回滚方式**：

1. 配置关闭：`exam.recording.enabled=false`，恢复"无录制"行为。
2. 代码回滚：按提交逐个 revert，保留数据库新增列（可空，不影响旧代码）。
3. 数据库回滚：执行 `rollback_exam_recording_20261208.sql`（需先确认无新代码依赖）。
4. 前端回滚：发布上一版本企业端构建。

---

## 16. 待确认决策（评审时必须给出结论）

| 编号 | 决策项 | 推荐 | 影响 |
|------|--------|------|------|
| D1 | 卡片粒度 | 按「考生 × 场次」 | 决定后端聚合与页面结构 |
| D2 | 屏幕共享是否强制才能开考 | 强制 | 决定候选人端流程与兼容提示 |
| D3 | 录制形式 | 单文件合成（摄像头+副机位+屏幕共享） | 若需屏幕独立高清文件，需增加 Track Egress 与第二路文件 |
| D4 | 录制保留天数 | 30 天，可配置 | 影响存储与清理任务 |
| D5 | 已结束录制是否允许下载 | 默认仅在线播放 | 影响权限与审计要求 |

---

## 17. 参考文件

- 监考现状：[proctor.vue](../../../enterprise_pc/RuoYi-Vue3/src/views/enterprise/exam/proctor.vue)、[proctor-room.vue](../../../enterprise_pc/RuoYi-Vue3/src/views/enterprise/exam/proctor-room.vue)
- 监考后端：[ExamMonitorServiceImpl.java](../../../backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/ExamMonitorServiceImpl.java)、[ExamMonitorMapper.xml](../../../backend/ruoyi-system/src/main/resources/mapper/enterprise/ExamMonitorMapper.xml)
- 接口入口：[ExamController.java](../../../backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/ExamController.java)
- 候选人答题：[exam-room.vue](../../../user-PC/src/views/agent/pages/exam-room.vue)、[exam.js](../../../user-PC/src/api/agent/exam.js)
- 录制参考：[LiveKitEgressServiceImpl.java](../../../backend/ruoyi-system/src/main/java/com/ruoyi/system/service/impl/LiveKitEgressServiceImpl.java)、[ConferenceServiceImpl.java](../../../backend/ruoyi-system/src/main/java/com/ruoyi/system/service/impl/ConferenceServiceImpl.java)
- 数据表：[07_在线笔试.sql](../../../sql/07_在线笔试.sql)、[migration_exam_stage_assignment_20261124.sql](../../../backend/doc/migration_exam_stage_assignment_20261124.sql)
- 部署：[docker-compose.yml](../../../deploy/livekit/docker-compose.yml)、[livekit.yaml](../../../deploy/livekit/livekit.yaml)、[egress.yaml](../../../deploy/livekit/egress.yaml)
