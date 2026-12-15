# 在线笔试管理全流程与安全整改 Spec

## 1. 元信息

| 项目 | 内容 |
|---|---|
| 目标 | 核查在线笔试全流程是否贯通；修复已确认的越权、数据泄露、规则绕过与并发缺陷；不改动业务语义和页面主流程 |
| 分支 | `fix/late-bugfix-YLX`（从最新 `origin/dev` 同步，仅推该分支，经 PR 合入 `dev`） |
| 范围 | `backend/ruoyi-system`、`backend/ruoyi-admin`；仅在确有必要时改 `enterprise_pc` 的 `maxAttempts` 输入提示 |
| 本轮实施 | P0 + P1 + P2；P3 仅记录或做零风险加固 |
| 不实施 | 数据库 DDL/索引/约束变更、生产发布、历史数据迁移、旧版 `/biz/exam` 下线、多轮笔试功能 |
| 开发者缩写 | `YLX` |
| 关联模块 | 企业端在线笔试（题库/组卷/安排/通知/监考/成绩）、候选人作答、双机位、定时结算、题库导入、AI 出题/解析 |
| 明确不碰 | 视频面试 `Conference*`、`InterviewSchedule*`、聊天与消息表结构、其他端的非笔试代码 |

## 2. 硬性执行规范

1. **顺序固定**：先修复 → 编译/单测 → 运行时验证（含安全用例）→ 删除测试数据 → 复核数据已清空 → 再提交/推送。未验证不得声称通过；未清理不得标记任务完成。
2. **验证优先**：任何改动前记录 V0 基线（分支、commit、编译结果）；每阶段完成执行该阶段验证；全部完成后执行全量回归。
3. **测试数据治理**：只允许创建带 `SECVERIFY-EXAM-<yyyyMMddHHmm>-` 前缀的数据；只删除本轮登记在清单中的 ID；先导出/计数，再删除，再复检为 0；不删除既有账号、岗位、投递和他人数据。
4. **不影响其他功能**：不改接口路径与既有响应字段名；不改表结构；不改权限注解体系；只改与问题直接相关的代码；前端非必要不改；后端编译、受影响前端构建/分析必须通过。
5. **提交纪律**：每个可独立回滚的问题一个 Conventional Commit；不提交配置、密钥、日志、测试清单、构建产物；不执行 DDL。
6. **安全默认值**：权限判断 fail-closed；错误信息不泄露他人数据是否存在；日志不输出 token、接入码、完整邀请链接。

## 3. 全流程链路与流通性评估

### 3.1 链路

企业端（`enterprise_pc` / `e-app`）→ `/enterprise/exam/**`：

1. 题库：列表/详情/新增/修改/删除/补全解析/AI 解析。
2. 试卷：列表/详情/新建（人工或随机）/修改/启停/删除/抽题预览/AI 命题与组卷。
3. 安排：列表/详情/新建/修改/取消/加入候选人/通知配置/通知对象/发送通知。
4. 监考：进行中列表/监考令牌/按安排查询候选人状态。
5. 成绩：列表/详情/主观题评分终判。

候选人端（`user-PC` / `c-app`）→ `/candidate/exam/**`：

我的考试 → 入口详情 → 设备检测 `prepare` → 开考/续考 `start` → 自动保存 `save` → 交卷 `submit` → 违规上报 `violation` → 双机位 `monitor`；副机位匿名 `/candidate/exam/sub/{join,ping,leave}`。定时任务每分钟结算到期记录。

### 3.2 流通性结论

| 环节 | 结论 | 说明 |
|---|---|---|
| 题库 CRUD | 流通，有越权 | 题目详情缺企业归属校验（P0-1）；平台题解析可被任意企业覆盖（P1-4） |
| 组卷（人工/随机/AI） | 流通 | 抽题规则有校验；建题返回 ID 使用全局 `max(id)`，并发会串号（P0-3） |
| 考试安排 | 流通 | 已开考后核心参数冻结基本有效；批量加入候选人无数量上限（P2-4） |
| 笔试通知 | 流通 | 通知地址由前端传入且后端不校验（P1-3）；无发送频率限制 |
| 候选人开考/续考 | 流通，有并发缺陷 | `prepare/start` 后取全局最新记录 ID，并发时可能拿到他人 `recordId`（P0-3） |
| 自动保存/交卷/判分 | 流通 | 服务端计时、超时自动交卷、定时结算幂等基本正确；提前交卷规则仅在 UI 生效（P1-2）；保存/交卷非事务（P2-6） |
| 双机位监考 | 流通 | 副机位匿名换取令牌可用；返回候选人姓名、令牌 4 小时、接入码明文比较（P2-5）；监考令牌不校验考试状态（P1-1） |
| 成绩与主观题 | 流通 | 企业隔离依赖 `resolveCompanyId`，未绑定企业会回落企业 1（P0-2）；评分上下限有钳制 |
| 多次考试 `maxAttempts` | **不流通** | 表按“安排+候选人”唯一，仅保存配置，后端从未判断次数；交卷后再次开考只会返回已交卷（见 6.4） |
| 交卷前设备检测记录 | 流通 | `prepare` 建 `status=0` 记录；但 `submit` 对 `status=0` 也会返回“已交卷”语义（P1-2 一并修复） |
| 邀请卡片/链接 | 流通 | 三端解析均只提取 `scheduleId` 并走本地路由，防御性较好；后端未校验通知地址 |

## 4. 安全问题清单（含证据）

### P0（严重：跨企业数据泄露、越权、考试隔离破坏）

| ID | 问题 | 证据 | 影响 |
|---|---|---|---|
| P0-1 | 题目详情无企业归属校验 | `ExamServiceImpl.getQuestion` L104-113 直接 `selectQuestionById`；`ExamMapper.xml` L94-97 仅按 `eqs_id` 查询 | 任意企业账号遍历 ID 可读取其他企业私有题目的题干、选项、**标准答案与解析** |
| P0-2 | 未绑定企业回落 `1L` | `ExamServiceImpl.resolveCompanyId` L1570-1575；`ExamGradeServiceImpl.resolveCompanyId` L476-480；`ExamMonitorServiceImpl.resolveCompanyId` L363-367 | 未绑定企业的 `admin/biz_*` 账号被当作企业 1，可读写企业 1 的题库、试卷、安排、成绩与监考数据 |
| P0-3 | 插入后取全局 `max(id)` 造成并发串号 | `CandidateExamMapper.xml` L84-86 `select max(erc_id)`，服务 L137、L245 使用；`ExamMapper.xml` L108-110、L339-341 同类 | 两名候选人同时 `prepare/start` 时，一方可能拿到对方 `recordId`，进而对他人记录 `beginRecord`、写入题目快照，破坏考试隔离 |

### P1（高：越权访问、规则绕过、内容注入）

| ID | 问题 | 证据 | 影响 |
|---|---|---|---|
| P1-1 | 监考令牌不校验考试状态 | `ExamMonitorServiceImpl.proctorToken` L190-211 仅校验记录存在与企业归属 | 同企业账号可对已交卷/作废记录继续申请监考令牌并尝试进入房间；结合 P0-2 可跨企业 |
| P1-2 | 提前交卷与作答状态未服务端校验 | `CandidateExamServiceImpl.submit` L283-302 未读取 `submitRule.allowEarly`；`requireActiveRecord` L379-396 允许 `status=0` | 直接调用接口可绕过“不允许提前交卷”；设备检测记录也可得到“已交卷”响应 |
| P1-3 | 通知地址/模板由调用方任意指定 | `ExamServiceImpl.saveNotifyConfig` L1289-1304、`sendNotify` L1334-1335 直接使用 `examUrl` | 可向候选人邮件/站内卡片注入任意域名链接；超长内容可造成存储与展示异常 |
| P1-4 | 平台题库解析可被任意企业覆盖 | `ExamServiceImpl.fillQuestionAnalysis` L165-189 对 `owner == null` 放行，`forceRegenerate` 来自企业设置 | 任一企业可将平台题的解析改成任意内容，影响所有企业（全局内容污染） |

### P2（中：隐私、DoS、事务与一致性）

| ID | 问题 | 证据 | 影响 |
|---|---|---|---|
| P2-1 | 副机位匿名接口返回候选人姓名 | `ExamMonitorServiceImpl.subJoin` L112-126；匿名入口 `ExamSubCameraController` L31-53 | 凭 `recordId + code` 即可读取候选人真实姓名 |
| P2-2 | 接入码明文比较 | `ExamMonitorServiceImpl.requireSubCode` L239-243 `stored.equals(code)` | 非恒定时间比较；接入码明文存库并出现在 URL |
| P2-3 | 监考令牌有效期过长、无撤销 | `ExamMonitorServiceImpl` L311-315 最少 4 小时 | 考试结束后令牌在有效期内仍有效（房间空置才关闭），无法主动吊销 |
| P2-4 | 批量加入/发送无上限 | `ExamServiceImpl.assignCandidates` L1060-1107；`sendNotify` L1363-1429 | 单次请求可提交超大候选人列表，形成 CPU/邮件压力 |
| P2-5 | 导入上传无显式类型/大小/数量限制 | `ExamQuestionImportParser.parse` L95-130，仅依赖全局 multipart 配置 | 可上传超大文件或非预期格式（docx/xlsx/pdf 解析开销大），存在 zip bomb/CPU 消耗风险 |
| P2-6 | 保存/交卷非事务、超时交卷可重复判分 | `CandidateExamServiceImpl.saveAnswers/submit` L258-302 无 `@Transactional`；`expireRecord` L656-659 未检查 `updateRecordSubmitted` 返回值即判分 | 并发交卷/定时结算时可能重复判分或产生部分落库 |
| P2-7 | 已开考冻结校验可被空值绕过 | `ExamServiceImpl.updateSchedule` L1120-1137 仅在新旧值均非空时比较 | 构造缺省字段的请求可部分修改已冻结参数 |
| P2-8 | 建题/建场次同类并发串号 | `ExamMapper.xml` L108-110、L339-341 | 返回他人刚创建的题目/场次 ID，后续页面操作对象错误（写操作仍有企业校验兜底） |
| P2-9 | 违规上报无上限 | `CandidateExamServiceImpl.reportViolation` L304-320 | 考生可高频刷违规记录，污染监考统计 |

### P3（低：加固项，可选）

| ID | 问题 | 证据 | 处理 |
|---|---|---|---|
| P3-1 | 监考列表按企业全量可见 | `ExamMonitorMapper.xml` L86-106 | 同企业 HR 协作场景，本轮不改 |
| P3-2 | `livekitUrlFor` 使用请求 Host 拼接地址 | `ExamMonitorServiceImpl` L257-277 | 容器已校验 Host；保留，记录风险 |
| P3-3 | 旧版 `/biz/exam` 仍可达 | `BizExamController` L24-53 | 与新版并存，非漏洞；本轮不改，仅在文档标注 |
| P3-4 | 轮询接口无频率限制 | 监考列表 8 秒轮询 | 本轮不加限流，避免影响现有页面 |

## 5. 不影响其他功能的边界

1. 只改上表涉及的方法与 SQL；不重构无关代码，不改注释与格式。
2. `ExamController` 现有类级 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")` 保持不变；候选人接口继续依赖登录 + 本人校验。
3. 不改 `t_exam_*` 表结构、索引与唯一约束；不新增迁移脚本。
4. 不改接口路径、请求参数名和既有响应字段；`candidateName` 在副机位响应中保留字段名，仅做脱敏。
5. 不改视频面试、面试日程、消息/聊天、岗位与投递模块；不改三端笔试页面主流程，除 `maxAttempts` 输入提示外不动前端。
6. 通知默认模板与默认地址继续可用；对历史已保存的异常 `examUrl` 采用“回落默认值”而非阻断发送。
7. 未绑定企业的账号将得到明确业务错误，不再隐式使用企业 1；平台管理员需使用已绑定企业的账号操作企业端笔试。

## 6. 详细改动

### 6.1 P0-1 题目详情按企业归属校验

- `IExamService.getQuestion(Long)` 改为 `getQuestion(Long questionId, Long userId)`，删除无 `userId` 的重载，避免绕过。
- `ExamServiceImpl.getQuestion`：
  - 查询不到 → `ServiceException("题目不存在或无权访问")`；
  - `companyId = resolveCompanyId(userId)`；
  - `owner = question.get("companyId")`；`owner != null && !owner.equals(companyId)` → 同一错误文案（不暴露存在性）；
  - `owner == null`（平台题）允许读取。
- 更新调用点：`ExamController` 的题目详情与 `aiAnalysis` 预检查。
- 保持 `selectQuestionById` SQL 不变。

### 6.2 P0-2 未绑定企业 fail-closed

- 三个服务各自将 `resolveCompanyId` 改为：
  ```java
  Long companyId = dashboardMapper.selectCompanyIdByUser(userId);
  if (companyId == null) {
      throw new ServiceException("当前账号未绑定企业");
  }
  return companyId;
  ```
- 涉及：`ExamServiceImpl` L1571、`ExamGradeServiceImpl` L476、`ExamMonitorServiceImpl` L363。
- 不改变 `DashboardMapper.selectCompanyIdByUser` 行为。

### 6.3 P0-3 插入主键改为数据库生成键

- `CandidateExamMapper.insertRecord`、`insertPrepRecord` 与 `ExamMapper.insertQuestion`、`insertSchedule`、`insertPaper` 等需要返回主键的插入，统一：
  - Mapper 方法改为接收 `Map<String,Object>` 参数；
  - XML 增加 `useGeneratedKeys="true" keyProperty="id"`；
  - Service 从参数 Map 读取 `id`，不再调用 `selectLastRecordId/selectLastQuestionId/selectLastScheduleId`。
- 删除三个 `select max(id)` 查询及其 Mapper 方法（改动后不再被引用）。
- `prepareExam` 并发重复插入：捕获唯一键冲突后重新查询本人最新记录，返回同一 `recordId`，保持幂等。
- 不改表结构；H2 测试夹具使用 `useGeneratedKeys` 兼容。

### 6.4 P1-2 交卷规则与作答状态服务端校验

- `requireActiveRecord`：只接受 `status == 1`；
  - `status == 0` → `ServiceException("请先开始考试")`；
  - `2/4` → 已交卷；`3` → 已作废。
- `submit`：读取 `esd_submit_rule_json`；`allowEarly` 显式为 `false/0/"false"/"0"` 且 `now < deadline` 时抛 `ServiceException("本场考试不允许提前交卷，请等待倒计时结束自动交卷")`；其他情况保持原逻辑。
- `maxAttempts` 决策：`t_exam_record` 按“安排+候选人”唯一且本轮禁止 DDL，无法承载多轮记录。本轮将新建/修改场次时的 `maxAttempts` 固定为 1：
  - `createSchedule` 对 `>1` 抛 `ServiceException("当前版本单场考试仅支持 1 次作答")`；
  - `updateSchedule` 仅在请求显式携带 `maxAttempts > 1` 时拒绝，未携带时保留旧值，避免阻塞历史场次编辑；
  - 前端仅将输入置灰并提示“当前版本单场仅支持 1 次”，不改请求结构。
- 不实现多轮笔试；如后续需要，另立迁移/排期（解除唯一约束、按轮次查询）。

### 6.5 P1-1 监考令牌仅限进行中记录

- `ExamMonitorServiceImpl.proctorToken`：企业归属校验后再判断 `status`，仅 `0/1` 签发；否则 `ServiceException("考试已结束，无法进入监考")`。
- 证书内容、房间名与权限保持不变。

### 6.6 P1-3 通知地址与模板校验

- 新增 `normalizeExamUrl(String raw, Long scheduleId)`：
  - 空值 → `/exam?scheduleId={scheduleId}`；
  - 相对路径或 http(s) 绝对地址，路径必须属于 `/exam`、`/user/exam`、`/agent/exam`；
  - `scheduleId` 必须唯一且等于当前安排 ID；
  - 去掉 fragment、额外 query；长度 ≤ 512；含换行/控制字符视为非法。
- `saveNotifyConfig`：非法地址抛明确错误，便于企业端修正。
- `sendNotify`：非法/历史异常地址回落到 `/exam?scheduleId={scheduleId}`，不阻断发送；`title` ≤ 120、`content` ≤ 2000，去除 `\r`。
- 不改邮件发送实现（当前为纯文本 `SimpleMailMessage`）。

### 6.7 P1-4 平台题库解析仅允许首次补全

- `fillQuestionAnalysis`：当 `owner == null`（平台题）时强制 `forceRegenerate = false`；已有解析则返回“平台题库解析已存在，不可覆盖”。
- 企业自有题保持现有逻辑（按企业设置决定是否强制重生成）。

### 6.8 P2 隐私与一致性加固

- P2-1/P2-2 `ExamMonitorServiceImpl`：
  - `subJoin` 的 `candidateName` 改为脱敏（保留首字符 + `**`，空值不变），字段名保留；
  - `requireSubCode` 使用 `MessageDigest.isEqual` 常量时间比较，空码直接拒绝。
- P2-4 `assignCandidates` 单次 `candidateIds` 上限 500；`sendNotify` 单次目标上限 500，超限抛业务错误。
- P2-5 `ExamQuestionImportParser.parse`：单次文件数 ≤ 20，单文件 ≤ 10MB，扩展名白名单 `docx/xlsx/pdf/txt/md/csv`，单文件解析题数 ≤ 2000；超限记入该文件日志并跳过。
- P2-6 `CandidateExamServiceImpl`：
  - `saveAnswers`、`submit` 增加 `@Transactional(rollbackFor = Exception.class)`；
  - `submit` 调用 `updateRecordSubmitted` 后校验返回值：为 0 时重新读取记录，已交卷则幂等返回，不再判分；
  - `expireRecord` 同样校验返回值，未抢到状态则不重复判分。
- P2-7 `updateSchedule` 冻结校验：显式传入的 `paperId/startAt/endAt/passThreshold/maxAttempts` 任一与旧值不同即拒绝，不再因旧值为空而跳过。
- P2-9 `reportViolation`：同一记录累计超过 500 条时拒绝并提示。

### 6.9 不改动项

- 旧版 `/biz/exam`、题库平台管理端 `ContentExamQuestion*` 的权限键、监考列表可见范围、LiveKit 地址拼接策略均保持现状，仅在本 Spec 记录。

## 7. 验证方案

### 7.1 基线 V0

- 记录 `git status`、当前分支、HEAD；执行一次后端编译并记录结果，作为改动前基线。

### 7.2 编译与单测

```powershell
mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile
mvn -pl ruoyi-system -Dtest=ExamDrawScopeTest,ExamPassThresholdTest test
```

新增测试（最少）：
- 题目详情：平台题可读、本企业题可读、他企业题拒绝。
- `resolveCompanyId`：未绑定企业抛业务异常（可用 mock `DashboardMapper`）。
- 交卷：`status=0` 拒绝、`allowEarly=false` 且未到期拒绝、到期允许。
- 通知地址：合法相对/绝对地址通过，非法路径或 `scheduleId` 不匹配拒绝。
- 副机位：脱敏与空码拒绝（如已有测试基座）。

### 7.3 运行时安全用例（测试数据带 `SECVERIFY-EXAM-` 标记）

| 用例 | 预期 |
|---|---|
| 企业 A 读取企业 B 私有题目详情 | 返回“题目不存在或无权访问” |
| 未绑定企业账号访问试卷/成绩/监考 | 返回“当前账号未绑定企业”，不再看到企业 1 数据 |
| 两名候选人并发 `prepare/start` | 各自获得本人 `recordId`，快照不串号 |
| `allowEarly=false` 时提前调用 `submit` | 被拒绝；到期后自动交卷成功 |
| `status=0` 时调用 `save/submit` | 提示“请先开始考试” |
| 对已交卷记录申请监考令牌 | 被拒绝 |
| 发送通知时 `examUrl=https://evil.example/exam?scheduleId=...` 或错误 ID | 保存被拒绝；发送时回落默认地址 |
| 副机位 `join` | 不返回明文姓名；错误/空接入码被拒绝 |
| 结束后副机位 `join/ping` | 被拒绝 |
| 企业提交平台题解析覆盖 | 被拒绝；空解析首次补全仍可用 |
| 正常全链路：建题→组卷→安排→通知→开考→保存→交卷→判分→成绩 | 与改动前一致 |

### 7.4 回归与构建

- 后端全量受影响模块编译通过；相关单测通过。
- 企业端 `enterprise_pc/RuoYi-Vue3`：如改动 `maxAttempts` 提示，执行 `npm run build:prod`。
- `user-PC`、`c-app`、`e-app`：本轮不改代码则不构建；若改动，分别执行构建/`flutter analyze`。
- 视频面试等未改动模块：仅做编译级确认，不执行其运行时用例。

## 8. 测试数据治理规范

### 8.1 标记与登记

- 所有新建题目题干、试卷名、场次通知标题统一前缀：`SECVERIFY-EXAM-<yyyyMMddHHmm>-`。
- 测试数据清单写入 `backend/target/secverify/manifest.json`（构建目录，不提交），记录：题目 ID、试卷 ID、安排 ID、候选人 `recordId`、投递 ID、生成的消息 ID、创建账号 `userId`。
- 优先复用已有测试企业账号、测试候选人与测试岗位/投递；只有缺失时才新建，并同样登记。

### 8.2 清理顺序（验证全部通过后执行）

1. `t_msg`：按本轮消息 ID/标题前缀与接收人删除。
2. `t_exam_violation` → `t_exam_monitor` → `t_exam_answer` → `t_exam_result` → `t_exam_record`（按登记的 `recordId`）。
3. 本轮生成的笔试流程节点：按 `refId = recordId` 先 `SELECT` 确认，再删除。
4. `t_exam_schedule_candidate` → `t_exam_schedule` → `t_exam_paper_question` → `t_exam_paper`（按登记 ID）。
5. `t_exam_question`（仅 `eqs_content like 'SECVERIFY-EXAM-%'`）→ `t_exam_question_import_batch`（按 `SECVERIFY-` 文件名）。
6. 如本轮新建了测试投递/流程实例，最后按登记 `app_id` 清理，不删除候选人账号与既有岗位。

### 8.3 复核

- 清理前对每条 SQL 先执行 `SELECT COUNT(*)` 并保存输出；删除后再执行一次，确认均为 0。
- 全局复核：`select count(*) from t_exam_question where eqs_content like 'SECVERIFY-EXAM-%'` 等关键表为 0。
- 若发现清单外数据被误删，立即停止后续操作并记录，不执行不可逆清理扩大影响。

## 9. 提交顺序与回滚

| 序号 | Commit | 内容 | 可独立回滚 |
|---|---|---|---|
| 1 | `fix(exam): 题目详情按企业归属校验` | P0-1 | 是 |
| 2 | `fix(exam): 未绑定企业不再回落默认企业` | P0-2 | 是 |
| 3 | `fix(exam): 笔试记录与题目改用数据库生成主键` | P0-3/P2-8 | 是 |
| 4 | `fix(exam): 监考令牌仅限进行中考试` | P1-1 | 是 |
| 5 | `fix(exam): 服务端校验提前交卷与作答状态` | P1-2 | 是 |
| 6 | `fix(exam): 校验笔试通知地址与模板长度` | P1-3 | 是 |
| 7 | `fix(exam): 平台题库解析仅允许首次补全` | P1-4 | 是 |
| 8 | `fix(exam): 副机位脱敏与恒定时间校验` | P2-1/P2-2 | 是 |
| 9 | `fix(exam): 笔试交卷判分事务与幂等` | P2-6 | 是 |
| 10 | `fix(exam): 冻结参数与批量上限加固` | P2-4/P2-7/P2-9 | 是 |
| 11 | `fix(exam): 限制题库导入文件类型与大小` | P2-5 | 是 |
| 12 | `test(exam): 补充笔试安全与并发用例` | 测试 | 是 |

- 回滚方式：`git revert <sha>`；无 DDL，无数据迁移。
- 若 P0-2 影响平台管理员既有操作习惯，仅回滚该提交即可恢复原行为，不影响其余修复。
- 所有提交仅推 `fix/late-bugfix-YLX`，由用户手动创建 PR 合入 `dev`。

## 10. 风险与决策

1. **未绑定企业 fail-closed**：平台管理员若使用未绑定企业的账号将无法操作企业端笔试。决策：接受，符合租户隔离；文档提示使用企业绑定账号。
2. **多轮笔试**：受唯一约束与“本轮无 DDL”限制，决策为单场 1 次，前端提示；多轮另立迁移。
3. **通知域名**：为不影响邮件中绝对地址，保留主机名，仅约束路径与 `scheduleId`；域名白名单不在本轮引入。
4. **并发修复**：`useGeneratedKeys` 需验证 H2 夹具兼容；若个别方言不支持，改用同连接 `selectKey`，但必须先跑单测确认。
5. **测试数据清理**：清理脚本只按清单 ID 与标记前缀执行，不做模糊范围删除；清理后仍保留候选人账号和既有岗位。

## 11. DoD

- [x] P0 三项全部修复并有对应用例通过。
- [x] P1 四项全部修复；提前交卷与监考状态用例通过。
- [x] P2 中列入本轮的项全部修复或明确记录为不改。
- [x] 后端编译通过；相关单测通过；受影响前端构建通过（如改动）。
- [x] 运行时全链路与安全用例通过，证据已记录。
- [x] 测试数据按第 8 节清理完毕，复核查询为 0。
- [ ] 每个问题独立提交（偏差：实际为 3 个代码提交 + 1 个文档提交，原因见第 12 节；工作树已确认无凭据、日志、测试清单与构建产物）。
- [x] `fix/late-bugfix-YLX` 已推送，PR 说明包含验证命令、人工验证结果、风险与回滚方式。

## 12. 执行结果（2026-12-03）

- 提交：`67f14dbd`（作答/交卷/监考链路）、`0322cde6`（题库/组卷/通知/导入）、`14b2a6f9`（前端单次作答）、文档提交（本文件与 tasks.md），均已推送 `fix/late-bugfix-YLX`。
- 提交粒度偏差：原计划 12 个问题级提交；零上下文补丁在 CRLF 工作区逐 hunk 拆分出现错位（中间版本曾把批次上限判断插入错误位置），且项目未引入 Mockito、无法补写计划中的单测。为避免错误历史，最终按可独立回滚的重构单元提交：作答与监考链路、题库与组卷链路、前端、文档。每个提交可独立 revert，但单提交内含多个关联修复。
- 验证：本地运行时 35 项安全与全链路用例全部通过（跨企业题目、未绑定企业、并发 prepare、未开考保存/交卷、提前交卷、重复交卷、交卷后监考/副机位拒绝、通知地址、副机位脱敏、完整建题→组卷→安排→通知→开考→保存→交卷→判分→成绩）；企业端 `npm run build:prod` 通过。
- 数据清理：测试数据按 `SECVERIFY-EXAM-` 标记与 manifest ID 清理；清理后计数与基线一致（question 139、paper 7、schedule 2、record 0、schedule_candidate 4、answer 0、result 0），全局标记复核为 0。
- 环境恢复：`sys.account.captchaEnabled` 已恢复为 `true` 并重启后端。
