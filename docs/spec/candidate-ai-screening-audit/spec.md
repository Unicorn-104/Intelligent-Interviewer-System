# 候选人与 AI 评分全流程审查与整改 Spec

## 1. 背景与目标

对「企业端候选人管理 + AI 评分（初筛）」做端到端审查，确认以下链路是否真正流通，并列出安全隐患：

投递落库（t_app_record / t_process_instance / 简历快照）
→ 待 AI 评分列表
→ 发起 AI 初筛（后台任务）
→ 简历证据抽取 + 模型评分
→ 结果落库（t_ai_candidate_analysis）
→ 评分/维度/报告展示
→ HR 复核（通过 / 驳回 / 人工评分）
→ 投递状态（t_app_record.app_status）与候选人状态（t_tal.tal_status）

本次交付物仅为审查结论 + 整改方案，**不改代码、不执行 DDL、不提交**。待审批后再进入执行。

## 2. 审查范围（已通读）

- 前端
  - `enterprise_pc/RuoYi-Vue3/src/api/screening.js`
  - `enterprise_pc/RuoYi-Vue3/src/api/talent.js`
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/screening/ai.vue`
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/screening/AiScreeningPanel.vue`
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/candidates/index.vue`
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/candidates/process.vue`
  - `enterprise_pc/RuoYi-Vue3/src/router/index.js`
- 后端
  - `backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/ScreeningController.java`
  - `backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/ScreeningExceptionHandler.java`
  - `backend/ruoyi-admin/src/main/java/com/ruoyi/web/controller/enterprise/TalentPoolController.java`
  - `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/ScreeningServiceImpl.java`
  - `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/TalentPoolServiceImpl.java`
  - `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/ai/completion/screening/ScreeningAiEvaluator.java`
  - `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/ApplicationStatusService.java`
  - `backend/ruoyi-system/src/main/resources/mapper/enterprise/ScreeningMapper.xml`
  - `backend/ruoyi-system/src/main/resources/mapper/enterprise/TalentPoolMapper.xml`
  - `backend/ruoyi-system/src/main/resources/mapper/enterprise/ApplicationStatusMapper.xml`

## 3. 结论摘要

**当前全流程不流通**，存在 1 个阻断级（P0）缺陷：AI 评分抽屉内的「确认通过 / 驳回 / 人工评分」100% 会失败，导致 HR 复核环节完全不可用。其余为口径不一致、状态展示不一致与越权风险。

正面结论（已具备的良好实践，整改时不得回退）：
- 所有 SQL 均使用 `#{}` 参数绑定，未见 `${}` 拼接；`keyword` 使用 `concat('%', #{keyword}, '%')`，无 SQL 注入。
- `ScreeningExceptionHandler` 对 `DataAccessException` 统一脱敏，不泄露 SQL/路径/简历证据。
- AI 评估前对简历文本做手机号/邮箱/身份证/个人信息脱敏（`ScreeningServiceImpl.redact`）。
- 模型输出强校验：维度完整、分数 0–100、evidence 必须是简历原文子串、candidateId 必须一一对应，防提示注入与伪造证据。
- 快照不可变：分析事务内复核 `snapshotId + contentHash`，岗位版本变化则拒绝写入。
- AI 只回写 `app_matched_score`，**不自动改 `app_status`**，淘汰/推进只能由 HR 状态机触发。

## 4. 问题清单

### F1（P0，阻断）前端复核/人工评分未传 `applicationId`，后端强制报错

- 位置
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/screening/AiScreeningPanel.vue#L208-L223`（`submitReview`）
  - `enterprise_pc/RuoYi-Vue3/src/views/enterprise/screening/AiScreeningPanel.vue#L225-L243`（`submitManualScore`）
  - `backend/ruoyi-system/src/main/java/com/ruoyi/enterprise/service/impl/ScreeningServiceImpl.java#L625-L635`
- 现象：前端 body 仅传 `{ approved, positionId }` 或 `{ positionId, adjustScore }`，未带 `applicationId`。
- 后端逻辑：当 `positionId != null` 时强制要求 `applicationId != null && > 0`，否则抛 `缺少当前投递ID，无法复核`。
- 影响：AI 评分页所有「确认通过 / 驳回 / 保存人工评分」按钮均失败，复核闭环断裂。
- 建议
  - 前端两处 body 增加 `applicationId: drawer.value.applicationId`；若为空则本地拦截提示。
  - 后端保留非空校验，并进一步校验该 applicationId 确属 `companyId + positionId + resultId`（见 S2）。

### F4（P1，流程）人工评分后仍停留在「待人工评分」

- 位置：`ScreeningServiceImpl.java#L439-L502`（`listResults`）、`#L699-L733`（`writeAdjustedReport`）
- 现象：AI 评估失败的候选人由 HR 人工评分后，写入的是 `asr_source='manual'` 行；`listResults` 的 `totalScore` 只取 `asr_source='llm'` 分析，人工报告仅挂到 `manualAnalysis`，未回填 `totalScore`。
- 前端分组 `unanalyzedRows = results.filter(r => r.totalScore == null)`，因此这些候选人评分后仍显示在「待人工评分」，看起来评分未生效。
- 建议：`listResults` 中当 `llm` 分析为空且存在 `manual` 时，用 `manual.totalScore` 回填 `candidate.totalScore`（并置六维为 null、`source='manual'`），使其进入「已评分」。

### F2（P1，口径）「未AI评分」只统计 app_status=0，而初筛实际处理 0/1

- 位置
  - `backend/ruoyi-system/src/main/resources/mapper/enterprise/TalentPoolMapper.xml#L204-L220`（`selectUnscreenedPositions`）
  - `TalentPoolMapper.xml#L273-L287`（`selectUnscreenedCandidateCount`）
  - `TalentPoolMapper.xml#L290-L317`（`selectUnscreenedApplicants`）
  - 对照：`ScreeningMapper.xml#L28-L43`（`selectScreenableCandidates`，`app_status in (0,1)`）
- 影响：状态=1（招聘中）的投递不会出现在「未AI评分」列表与计数，但会被 AI 初筛处理并进入评分列表，口径不一致，HR 无法在未评分页看到全部待评人选。
- 建议：三处查询统一改为 `a.app_status in (0, 1)`，与初筛处理口径一致（如产品确认只应处理 0，则反向统一初筛口径，二选一）。

### F3（P2，数据完整性）结果列表以 process_instance 为主，投递/未评分以 app_record 为主

- 位置：`ScreeningMapper.xml#L109-L130`（`selectResultsByPosition`）vs `#L28-L43`
- 影响：若存在历史/异常数据「有 t_app_record 无 t_process_instance」，其 AI 分析虽已落库，但不会出现在评分结果列表，前端不可见。
- 建议：确认投递是否一定创建流程实例（当前 `AppJobServiceImpl` 申请时会 `ensureProcessInstance`）。如需兜底，`selectResultsByPosition` 改以 `t_app_record` 为主表左连 `t_process_instance`，并保持“同岗位取最新投递”去重口径。

### F5（P2，交互一致性）「确认通过」只改候选人状态，不改本岗位投递状态

- 位置：`ScreeningServiceImpl.java#L668-L695`
- 现象（设计如此）：通过仅 `tal_status → 待面试`，`app_status` 保持「已投递」；驳回才终止投递。前端抽屉同时展示「本岗位投递状态」和「候选人状态」，容易让 HR 误以为通过后投递状态已推进。
- 建议：不改后端语义，前端在通过后给出明确文案（例如“候选人已进入待面试，投递状态保持不变”），或在抽屉展示说明。

### F6（P1，可用性/DoS）同步阻塞接口 `POST /enterprise/screening/tasks`

- 位置：`ScreeningController.java#L45-L51`；`ScreeningServiceImpl.java#L57-L76`
- 现象：请求线程内 `Thread.sleep(200)` 轮询，最长约 12 分钟，占用 Servlet 线程；并发请求可耗尽 Web 线程池。
- 现状：企业端前端实际使用 `/tasks/async` 与 `/talent/unscreened/screen`，该同步接口疑似无前端使用。
- 建议：该端点改为委托 `triggerScreeningAsync`（立即返回），或将接口下线；保留 `triggerScreening` 仅供测试/兼容。

### F7（P2，批量可靠性）批量初筛容量不足时静默跳过

- 位置：`ScreeningServiceImpl.java#L385-L421`、`#L121-L125`
- 现象：`screenAllPendingPositions` 循环中容量已满会抛“任务繁忙”，被 `catch (RuntimeException)` 计入 `skippedPositions`，用户只看到“跳过 N 个岗位”，无原因区分。
- 建议：区分“无新人选”与“任务繁忙”，在返回结果中分别计数并提示。

## 5. 安全风险

### S1（P1，越权/IDOR）投递状态变更未校验 applicationId 所属企业

- 位置
  - `TalentPoolController.java#L92-L112`（`updateApplicationStatus`）
  - `TalentPoolController.java#L117-L131`（`terminateApplication`）
  - `TalentPoolServiceImpl.java#L468-L546`
  - `ApplicationStatusService.java#L74-L121`
  - `ApplicationStatusMapper.xml#L15-L20`（`selectApplicationById` 仅按 app_id）
- 现象：服务仅按 `appId` 加锁/更新，未校验该投递的岗位属于当前 `companyId`。`app_id` 自增可枚举。
- 影响：任意企业账号可终止/流转其他企业的投递（跨租户写）。
- 建议：在 `TalentPoolServiceImpl` 调用状态机前，对每个 applicationId 校验 `exists(select 1 from t_app_record a join t_pos p on p.pos_id=a.app_position_id where a.app_id=? and p.pos_company_id=?)`；不通过则该条记入 `skipped`（批量）或直接抛异常（单条终止）。

### S2（P1，越权/数据错绑）复核 `applicationId` 未与候选人/岗位绑定

- 位置：`ScreeningServiceImpl.java#L625-L635`、`#L678-L695`、`#L700-L733`
- 现象：仅校验 `countOwnedApplication(companyId, positionId, resultId)`（候选人投过该岗位），未校验传入的 `applicationId` 就是该候选人该岗位的投递。
- 影响：传入任意 applicationId 会终止错误投递（驳回）、把人工分析绑定到错误投递（`asr_app_id` 错绑），可跨企业。
- 建议：新增 `countOwnedApplicationById(companyId, positionId, talId, applicationId)` 并以此替代现有校验；`writeAdjustedReport` 与 `terminate` 只接受校验通过的 applicationId。

### S3（P2，跨租户信息泄露）招呼语按候选人取最新，无企业维度

- 位置：`ScreeningServiceImpl.java#L601-L612`；`ScreeningMapper.xml#L132-L139`
- 现象：`getGreeting` 先 `requireCandidate(companyId, resultId)`，但查询 `t_greeting_record` 仅按 `grt_candidate_id` 取最新，无公司/岗位过滤。
- 影响：同一候选人在多家企业时，A 企业可能读到 B 企业生成的招呼语。
- 建议：确认 `t_greeting_record` 是否有岗位/公司字段；有则按当前企业过滤；无则需迁移新增公司维度，或暂将该展示改为仅按“本企业岗位”关联查询。**需先确认表结构再定方案。**

### S4（P2，敏感信息/导出注入）

- 手机号暴露：`ScreeningMapper.xml#L109-L130` 返回 `u.phonenumber`，所有 `biz_1/2/3` 角色可见；若仅 HR 应见，需字段级权限或脱敏。
- CSV 注入：`BizCandidateController.java#L50-L71` 导出 CSV 未转义，字段以 `= + - @` 开头会被表格软件当公式执行。
- 建议：手机号按产品要求决定是否脱敏；CSV 导出对以 `= + - @ \t \r` 开头的值加前置单引号，并用标准转义包裹含逗号/引号/换行的字段。

### S5（P2，授权模型）角色名硬编码

- 位置：`ScreeningController.java#L31`、`TalentPoolController.java#L41`
- 现象：使用 `@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')`，而非权限标识；`admin` 语义为平台管理员，依赖 `resolveCompanyId` 兜底。
- 建议：改用 `@ss.hasPermi('enterprise:screening:xxx')` 等权限标识；明确 `admin` 是否应具备企业数据访问能力。

### S6（P2，输入校验）非法数字与分页未设上限

- 位置：`ScreeningController.java#L160-L186`；`TalentPoolServiceImpl.java#L561-L568`
- 现象：`asLong/asInt`、`Long.valueOf` 对非法字符串抛 `NumberFormatException`；`listUnscreenedApplicants` 未校验 `pageSize` 上限。
- 建议：数字解析异常转 `ServiceException`；分页参数复用 `1..100` 校验。

### S7（P3，说明项）AI 证据校验的边界

- 位置：`ScreeningAiEvaluator.java#L256-L267`
- 说明：`collectText` 将列表的 JSON 序列化文本也纳入可匹配范围，模型理论上可返回结构化片段作为“证据”。已有长度/原文子串校验，风险低，建议保持现状并在注释中说明。

## 6. 修复方案（文件级，最小改动）

1. `AiScreeningPanel.vue`
   - `submitReview`：body 增加 `applicationId: drawer.value.applicationId`。
   - `submitManualScore`：body 增加 `applicationId: drawer.value.applicationId`；为空时提示“缺少投递信息，请刷新”。
2. `ScreeningServiceImpl.java`
   - `reviewResult`：用 `countOwnedApplicationById(...)` 校验 applicationId 归属。
   - `listResults`：`llm` 为空且 `manual` 存在时，用 `manual.totalScore` 回填 `totalScore`。
3. `ScreeningMapper.java` + `ScreeningMapper.xml`
   - 新增 `countOwnedApplicationById(companyId, positionId, talId, applicationId)`。
4. `TalentPoolMapper.java` + `TalentPoolMapper.xml`
   - 新增 `countOwnedApplicationByCompany(companyId, applicationId)`。
   - 三处未评分查询 `app_status = 0` → `in (0, 1)`（与 F2 口径统一，需产品确认）。
5. `TalentPoolServiceImpl.java`
   - `terminateApplication` / `updateApplicationStatus`：调用状态机前逐条校验企业归属。
   - `listUnscreenedApplicants`：补 `clearPage` 与 pageSize 上限校验。
6. `ScreeningController.java`
   - `trigger` 改为委托 `triggerScreeningAsync`（F6）。
   - `asLong/asInt` 非法输入转 `ServiceException`。
7. `BizCandidateController.java`
   - CSV 导出增加公式注入转义。
8. `getGreeting` 公司维度（S3）——待确认 `t_greeting_record` 结构后实施，本轮不擅自改表。

## 7. 验证方案

- 后端
  - `mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile`
  - 定向测试：`ScreeningServiceImplTest`、`ScreeningControllerTest`、投递状态相关测试。
  - 新增单测：review 缺 applicationId 拒绝；applicationId 不属于 company/position/candidate 拒绝；人工评分后 `listResults.totalScore` 回填。
- 前端
  - `enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod`。
  - 手工：AI 评分 → 确认通过/驳回/人工评分均成功；人工评分后进入「已评分」；「未AI评分」含 app_status=1 的投递。
- 安全
  - 造两家企业 A/B，用 A 账号调 B 的 `applicationId`（terminate / updateStatus / review）应被拒绝。
- 数据
  - 仅查询验证，不执行 DDL/批量改业务数据。
- 验证数据清理（必做，验收前置）
  - 验证结束必须清理本次测试产生的全部数据与文件，并留存删除清单；详见 §10。

## 8. 风险与回滚

- F2 修改统计口径会影响「未AI评分」数量展示，需产品确认。
- S1/S2 收紧要新增校验，可能让历史脏数据（application 与 candidate/position 不一致）操作被拒，需给出可读错误。
- 全部为代码改动，无数据库迁移；回滚按文件/提交粒度 revert。

## 9. 待审批

- 是否按 F1/S2/S1/F4（阻断与越权）优先修复，其余按 P1/P2 排队？
- F2 口径统一为 `in (0,1)` 是否符合产品预期？
- S3 招呼语是否确认表结构后再处理？
- 修复分支沿用 `fix/late-bugfix-YLX`；不自动 commit/push/发布。

## 10. 验证数据清理（验收前置，必做）

原则：测试数据必须**可识别、可回收、可审计**，绝不触碰真实业务数据。

### 10.1 测试前置约定

- 使用专用测试企业、测试岗位、测试候选人；岗位名与账号命名带 `[TEST]` 前缀。
- 测试开始前记录起始 ID 清单（岗位/投递/候选人/快照/分析/任务/招呼语等），作为后续清理与校验依据。
- 测试期间禁止在真实企业/真实候选人上操作。

### 10.2 清理范围与顺序（先子表后主表，保证外键安全）

1. `t_ent_resume_skill` / `t_ent_resume_education` / `t_ent_resume_work` / `t_ent_resume_project`（按测试快照ID）
2. `t_ent_resume_snapshot`（测试投递快照）
3. `t_ai_candidate_analysis`（按 `asr_company_id` + 测试岗位/候选人）
4. `t_ai_screening_task`（测试岗位任务）
5. `t_app_status_log`（测试投递状态日志）
6. `t_greeting_record`（测试候选人招呼语）
7. `t_off_offer`（若测试到 Offer）
8. `t_msg`（若测试产生消息）
9. `t_process_instance_stage` → `t_process_instance`（测试流程实例）
10. `t_app_record`（测试投递）
11. `t_tal_tag` / `t_tal_status_log` → `t_tal`（测试候选人）
12. 测试岗位及其关联（`t_pos_skill`、岗位模板等）
13. 对象存储层：删除测试上传的简历 PDF/附件

### 10.3 清理方式与校验

- 删除前先导出待删行快照（`mysqldump --where` 或 `select ... ` 存档），便于审计与必要时回滚。
- 按 10.2 顺序删除；**禁止**无 `WHERE` 的 `DELETE`、禁止 `TRUNCATE` 整表。
- 删除后用相同条件 `select count(*)` 校验为 0。
- 校验对象存储无残留文件。
- 输出清理报告：各表删除行数、删除文件数、校验结果，附在交付/PR 记录中。

### 10.4 明确不做

- 不删除真实用户、真实岗位、真实投递、真实分析结果。
- 不以“清理”为由批量改业务数据或执行 DDL。

## 11. 后续保障（完成计划不等于结束）

计划完成后必须继续落实以下保障，形成闭环：

1. **回归测试门禁**：为 F1（复核缺 applicationId）、F4（人工评分回填）、S1/S2（越权）补充单测/集成测试，纳入 CI 且必须通过。
2. **契约保障**：复核请求体新增 `applicationId` 的字段契约写入接口说明；前端提交字段纳入手工验收清单。
3. **越权回归常态化**：双企业用例固定化——A 账号操作 B 的 `applicationId`（terminate/updateStatus/review）必须被拒绝。
4. **监控与告警**：记录并告警 screening 任务失败数、review「缺少当前投递ID」报错数、越权拒绝次数；异常阈值触发告警。
5. **发布门禁**：编译 + 定向测试 + 前端构建 + 双企业手工验收全部通过才允许合入；未完成前 PR 保持 Draft。
6. **上线后观察**：合并后 24 小时内检查日志无 F1/S1/S2 相关报错，抽查复核链路与「未AI评分」口径。
7. **收尾与责任**：清理数据完成 + 上线观察通过后任务才可关闭；指定跟进责任人，避免“计划完成即结束”。
8. **文档沉淀**：将问题、根因、修复与验证写入交付说明，防止同类问题重复出现。
