# 企业端岗位管理流程断点与安全整改计划

> 适用范围：`enterprise_pc/RuoYi-Vue3`（企业端）与 `backend/`（RuoYi 后端）
> 编写依据：2026-12-02 岗位管理全流程静态审查（前端页面 → API → Controller → Service → Mapper/SQL）
> 目标：修复岗位管理链路中的流程断点与越权/数据丢失风险，形成可验证、可回滚的完整闭环
> 说明：本文所有结论来自静态检查，尚未在运行环境复现；动态验证在实施阶段逐项执行

---

## 1. 问题总览

### 1.1 流程断点

| 编号 | 级别 | 问题 | 影响位置 |
| --- | --- | --- | --- |
| F1 | P1 阻断 | 流程阶段类型前后端不一致：前端提供 4 类（1 笔试 / 2 AI 面试 / 3 HR 面试 / 4 实操），后端只允许 1 和 3，选 2/4 保存必然 400 | `jobs/workflow.vue`、`EnterpriseJobServiceImpl.saveWorkflow` |
| F2 | P1 | 岗位详情页编辑、复制为假按钮（提示"功能开发中"）；批量发送通知、批量安排面试无后端调用 | `jobs/detail.vue` |
| F3 | P1 | 详情页"AI 评分"跳转 `/enterprise/screening?taskId=posId`，路由为静态 redirect，`taskId` 丢失 | `router/index.js`、`jobs/detail.vue` |
| F4 | P2 | 详情页漏斗文案与数据错位：Offer 阶段取 `funnel[4]`（未录用），实际应为 `funnel[2]` | `jobs/detail.vue` |
| F5 | P2 | 状态 `0` 同时表示"草稿"和"已下线"，草稿箱会把历史下线岗位当作草稿展示并可一键重新发布 | `jobs/import.vue`、`EnterpriseJobMapper.selectJobList` |

### 1.2 安全隐患

| 编号 | 级别 | 问题 | 影响位置 |
| --- | --- | --- | --- |
| S1 | 高危 | `POST /enterprise/jd/parse` 未校验岗位企业归属，可覆盖他司岗位 JD 与技能标签（IDOR 写） | `EnterpriseJdController.parse`、`EnterpriseJdServiceImpl.parseJd`、`EnterpriseJdMapper.updatePositionJd` |
| S2 | 高危 | `GET /enterprise/jd/{posId}` 未校验企业归属，可跨企业读取岗位画像（IDOR 读） | `EnterpriseJdController.get`、`EnterpriseJdMapper.selectPositionJd` |
| S3 | 高危 | `resolveCompanyId` 在用户未绑定企业时兜底返回 `1L`，未绑定/绑定被撤销的 `biz_1/2/3` 账号可读改删公司 1 的岗位 | `EnterpriseJobServiceImpl.resolveCompanyId` 及其全部调用点 |
| S4 | 中危 | 删除接口名为 `deleteDraftJob` 但不校验 `pos_status`，可物理级联删除在招岗位的投递、面试、笔试、Offer 数据 | `EnterpriseJobServiceImpl.deleteDraftJob` |
| S5 | 中危 | 岗位增删改、流程发布统一按角色 `admin,biz_1,biz_2,biz_3` 放行，面试官 `biz_3` 也能删除岗位、发布流程 | `EnterpriseJobController`、`EnterpriseJdController` |
| S6 | 中危 | `changeJobStatus` 允许任意状态互转，不校验企业 `cmp_status`，可绕过发布校验直接上架 | `EnterpriseJobServiceImpl.changeJobStatus` |
| S7 | 中危 | `GET /{posId}` 读取时补建流程实例并更新投递记录，只读接口带写副作用 | `EnterpriseJobServiceImpl.jobDetail`、`repairMissingProcessInstances` |
| S8 | 中危 | 保存流程时 `insertTemplate` 后按 `max(ptl_id)` 回查且无行锁，并发可能错绑模板；`templateName` 无长度校验 | `EnterpriseJobServiceImpl.saveWorkflow`、`EnterpriseJobMapper` |
| S9 | 低危 | `jdText`、`keyword` 无长度上限，可提交超长输入造成资源消耗 | `EnterpriseJdController`、`EnterpriseJobController.list` |

---

## 2. 通用约定

- 分支：按当前项目约定从最新 `origin/dev` 创建 `fix/late-bugfix-YLX`；如安全修复需独立评审，可拆 `fix/enterprise-job-security-YLX` 与 `fix/enterprise-job-flow-YLX`，仍按 `feature/* -> dev -> main` 流转。
- 提交：一个可独立验证的问题一个 Conventional Commit，例如
  - `fix(job): 校验 JD 画像读写接口的企业归属`
  - `fix(job): 移除未绑定企业的默认公司兜底`
  - `fix(job): 对齐招聘流程阶段类型校验`
  - `fix(job): 修正岗位详情页假操作与漏斗指标`
- 企业隔离：所有岗位读写必须先解析企业 ID，并在 SQL 的 `WHERE` 中作为条件；禁止仅靠前端隐藏或角色放行。
- 最小改动：只改岗位管理及其直接依赖的代码，不重构无关模块。
- 兼容性：不改变现有接口路径与返回结构；新增校验统一返回 `403`（无权限）/`404`（资源不属于当前企业，避免资源探测），错误码复用 `ErrorCode`。

---

## 3. 阶段一：P0 安全修复

### 3.1 S1 / S2 JD 画像读写越权

**现状**
- `EnterpriseJdController.parse` 直接把请求体 `positionId` 传给 `jdService.parseJd`，无企业归属校验。
- `EnterpriseJdServiceImpl.parseJd` 仅校验 `positionId` 非空，随后 `updatePositionJd`、`deletePositionSkills`、`insertPositionSkill` 全部只按 `pos_id` 操作。
- `getJdProfile` 同样只按 `pos_id` 查询，`EnterpriseJdMapper.xml` 无 `companyId` 条件。

**改动**
1. `IEnterpriseJdService` / `EnterpriseJdServiceImpl`：`parseJd` 增加 `companyId` 入参；执行前校验岗位归属，非本企业返回 `404`。
2. `EnterpriseJdController.parse`：通过岗位服务解析当前用户企业 ID 后传入（复用阶段二修复后的严格解析方法）。
3. `EnterpriseJdController.get`：增加归属校验；`getJdProfile` 增加 `companyId` 入参。
4. `EnterpriseJdMapper.xml`：
   - `selectPositionJd` 增加 `and pos_company_id = #{companyId}`。
   - `updatePositionJd` 增加 `and pos_company_id = #{companyId}`，受影响行数为 0 时按"岗位不存在"处理。
   - `deletePositionSkills` 前必须先完成岗位归属校验（技能表无企业字段，不单独加条件）。
5. `scoreQuality` 已校验归属，保持不动。

**验收**
- 准备 A、B 两家企业的账号与岗位。
- A 账号调用 `POST /enterprise/jd/parse` 传 B 的 `positionId`：返回 403/404，B 的 `pos_jd_json` 与 `t_pos_skill` 不变。
- A 账号调用 `GET /enterprise/jd/{B的posId}`：返回 403/404，不返回任何画像字段。
- A 账号对自有岗位调用两个接口：功能与修复前一致。
- 直接查库确认无跨企业数据变更。

### 3.2 S3 移除未绑定企业的 `1L` 兜底

**现状**
`EnterpriseJobServiceImpl.resolveCompanyId` 在 `selectCompanyIdByUser` 为空时返回 `1L`，被列表、部门、状态切换、复制、删除、详情、流程读取/保存共用。`createJob`/`updateJob` 走 `publishingCompany` 是安全的，其余接口全部受影响。

**改动**
1. 新增严格方法 `requireCompanyId(userId)`：未绑定企业直接抛 `403`「请先完成企业绑定并通过审核」。
2. `admin` 保留演示公司约定：仅 `SecurityUtils.isAdmin(userId)` 且无绑定时显式使用 `1L`，并记录告警日志。
3. 逐一替换调用点：`EnterpriseJobController.list`、`selectJobDepartments`、`changeJobStatus`、`duplicateJob`、`deleteDraftJob`、`jobDetail`、`workflow`、`saveWorkflow`。
4. 删除公开的 `resolveCompanyId`（或改为私有严格版本），避免后续新增接口误用兜底。

**验收**
- 未绑定企业的 `biz_2` 账号访问岗位列表、详情、流程：返回 403，且不返回公司 1 的任何数据。
- 绑定被撤销（`bnd_status != 1`）的账号：同上。
- `admin` 无绑定时仍可进入岗位模块并操作公司 1（保留演示能力），日志可见告警。

### 3.3 S6 状态切换复用企业有效性校验

**改动**
1. `changeJobStatus` 先调用 `publishingCompany(userId)` 校验企业存在且 `cmp_status = 1`，再执行状态更新。
2. 保持现有状态范围校验（0/1/2）与通知逻辑不变。

**验收**
- 企业被停用后，HR 无法将岗位从暂停/下线切回招聘中。
- 正常企业切换 1/2/0 三个状态行为不变。

---

## 4. 阶段二：P1 流程断点修复

### 4.1 F1 招聘流程阶段类型对齐

**现状**
前端 `typeOptions` 提供 1/2/3/4；后端 `saveWorkflow` 仅允许 1 和 3，选择 2/4 或历史阶段含 2/4 时保存失败。

**改动（二选一，需产品确认后执行）**
- 方案 A（推荐，先止血）：前端移除"AI 技术面试(2)""编程实操(4)"，只保留"在线笔试(1)""HR 综合面试(3)"；加载到历史 2/4 阶段时只读展示并提示需改为 1/3 后才能保存。
- 方案 B（能力扩展）：确认笔试/面试/实操执行链路均支持 `psg_type = 2/4` 后，放开后端校验为 `1..4`，并补充对应阶段执行逻辑。

**决策检查点**：实施前先确认 `psg_type` 在面试安排、笔试下发、候选人流程页的下游使用范围；下游未支持时不得只放开后端校验。

**验收**
- 方案 A：工作流页只能新增 1/3 阶段，保存成功；历史 2/4 阶段按提示可修正后保存。
- 方案 B：四种阶段均可保存，新候选人流程实例按对应阶段类型流转。

### 4.2 F2 详情页假操作

**现状**
`jobs/detail.vue` 中"编辑岗位""复制岗位"只弹"功能开发中"；"批量发送通知""批量安排面试"仅本地提示。

**改动**
1. 编辑：复用 `PublishJobModal`（列表页已有 edit 模式），详情页加载 `jobDetail` 后打开同一弹窗，保存后刷新详情。
2. 复制：调用已有 `POST /system/enterprise/jobs/{posId}/duplicate`，成功后跳转新草稿详情或列表并选中。
3. 批量操作：确认现有批量接口后接入；若暂无接口，隐藏按钮而不是保留假成功提示。

**验收**
- 详情页编辑保存后 `t_pos` 字段更新，状态与流程模板不变。
- 复制后生成状态为 0 的副本，原岗位数据不变。
- 不存在的批量能力不再出现"已加入队列"等误导提示。

### 4.3 F3 详情页 AI 评分跳转

**改动**
1. 将 `router/index.js` 中 `/enterprise/screening` 的静态 redirect 改为函数式，保留 `query`：`redirect: to => ({ path: '/enterprise/resume-screening/ai', query: to.query })`。
2. 对接 AI 评分页读取 `taskId`/`positionId` 参数的现有逻辑；若评分页不支持按岗位过滤，则改为跳转候选人页并按岗位筛选。

**验收**
- 从岗位详情点击"AI 评分"后，评分页 URL 保留岗位参数，列表按该岗位过滤。

### 4.4 F4 漏斗指标

**改动**
`jobs/detail.vue` 百分比文案改为引用正确索引：进入招聘 `funnel[1]`、Offer 阶段 `funnel[2]`、已录用 `funnel[3]`、未录用 `funnel[4]`。

**验收**
构造不同状态投递数据，页面百分比与 `selectJobFunnel` 返回字段一一对应。

### 4.5 F5 草稿与已下线语义拆分

**改动（最小方案）**
1. 为 `t_pos` 增加 `pos_published_at` 字段（可空），首次发布成功时写入；迁移脚本与回滚脚本成对提供，不自动执行。
2. 草稿口径改为 `pos_status = 0 AND pos_published_at IS NULL`；导入页草稿箱与删除入口按此口径查询。
3. `selectJobList` 增加可选的 `draftOnly` 参数，替代前端直接传 `status=0`。
4. 已下线岗位（发布过且状态 0）不再出现在草稿箱，避免被误发布。

**验收**
- 新建草稿：出现在草稿箱，可编辑、发布、删除。
- 发布后下线：不出现在草稿箱，仅出现在岗位列表"已下线"筛选项。
- 历史数据迁移后，原下线岗位未被当作草稿。

---

## 5. 阶段三：P2 中危加固

### 5.1 S4 删除岗位保护

**改动**
1. 明确接口语义：仅允许删除 `pos_status = 0 AND pos_published_at IS NULL` 的草稿；非草稿返回 403 并提示"请先下线并确认业务影响"。
2. 若产品确需删除在招岗位，新增独立接口并在服务端校验投递/面试/Offer 数据量、写入操作审计日志，前端二次确认展示将被删除的数据量。
3. 保持现有事务与显式清理逻辑，不改变级联删除范围。

**验收**
- 删除草稿成功，关联表无孤儿数据。
- 删除在招/已下线岗位被拒绝，数据完整。
- 如启用独立删除接口，审计日志记录操作人、岗位、删除数量。

### 5.2 S5 角色最小权限

**改动**
1. 与产品确认写权限边界；默认方案：`biz_3`（面试官）只读，岗位增删改、状态切换、流程保存改为 `admin,biz_1,biz_2`。
2. `EnterpriseJdController` 的 `parse/analyze/quality` 保持企业成员可用，`parse` 落库接口单独收紧到 HR 角色。
3. 前端按角色隐藏不可用按钮，但后端校验为准。

**验收**
- `biz_3` 调用写接口返回 403，读接口正常。
- `biz_1/biz_2` 全部功能不受影响。

### 5.3 S7 去除 GET 写副作用

**改动**
1. `jobDetail` 改为只读，不再调用 `repairMissingProcessInstances`。
2. 补建流程实例逻辑迁移到投递创建路径（`ensureProcessInstance` 已有实现）或单独的显式修复接口/定时任务。
3. 若必须保留历史数据兜底，改为 `POST /{posId}/repair-process-instances`，由前端显式触发或后台任务调用。

**验收**
- 连续多次 `GET /{posId}` 不产生任何 `INSERT/UPDATE`（查看数据库通用日志确认）。
- 新投递仍能正确生成流程实例，详情页漏斗与候选人列表数据一致。

### 5.4 S8 模板保存并发与长度

**改动**
1. `saveWorkflow` 事务内先 `selectJobForUpdate(posId, companyId)` 锁岗位行，再创建/绑定模板。
2. 模板 ID 回查改为按 `ptl_position_id + ptl_company_id` 取本事务插入的最新 ID，避免跨企业/并发错绑。
3. `templateName` 增加长度校验（≤100），与阶段名一致。

**验收**
- 同岗位并发保存流程，模板版本连续且绑定正确。
- 超长模板名返回 400，不写库。

---

## 6. 阶段四：P3 低危加固

| 编号 | 改动 | 验收 |
| --- | --- | --- |
| S9-1 | `analyze`/`parse` 的 `jdText` 限制上限（与 `JdAiProperties.maxInputChars` 对齐，超限返回 400） | 超长文本返回 400，不进入词典匹配 |
| S9-2 | `list` 的 `keyword` 限制 ≤100；`pageSize` 设上限 | 超长参数返回 400 或按上限截断 |
| S9-3 | 岗位列表 SQL 不下发完整 `pos_jd_json`，仅返回列表所需字段（详情接口保留） | 列表响应体显著减小，页面功能不变 |

---

## 7. 验证与回归清单

### 7.1 自动化

```bash
# 后端
mvn -pl ruoyi-system,ruoyi-admin -am compile
mvn -q -DskipTests install

# 企业端前端
cd enterprise_pc/RuoYi-Vue3
npm run build:prod
```

### 7.2 手工联调

1. 企业 A 发布岗位 → 列表可见 → 详情 → 编辑 → 复制 → 流程配置 → 状态切换（招聘中/暂停/下线）→ 重新上架。
2. 导入 JD 文档 → 生成草稿 → 草稿箱编辑 → 发布 → 下线 → 确认不再出现在草稿箱。
3. 候选人投递 A 岗位 → 企业详情页候选人、漏斗、阶段数据正确。
4. JD 质量评分与文本解析在列表页、发布弹窗正常工作。
5. 未绑定企业账号、绑定撤销账号、`biz_3` 账号分别验证 403 行为。

### 7.3 安全验证用例

| 用例 | 操作 | 预期 |
| --- | --- | --- |
| IDOR 写 | A 账号 `POST /enterprise/jd/parse` 传 B 岗位 ID | 403/404，B 数据不变 |
| IDOR 读 | A 账号 `GET /enterprise/jd/{B岗位ID}` | 403/404，无画像返回 |
| 企业兜底 | 未绑定 `biz_2` 访问列表 | 403 |
| 删除越权 | 删除在招岗位 | 403，数据完整 |
| 状态绕过 | 企业停用后切回招聘中 | 403 |
| 只读副作用 | 连续 GET 详情 | 无写库 |

---

## 8. 风险与回滚

| 风险 | 说明 | 回滚方式 |
| --- | --- | --- |
| S3 严格企业校验影响存量账号 | 未绑定企业的历史账号将无法使用岗位模块 | 回滚 `requireCompanyId` 提交；或临时为存量账号补绑企业 |
| F5 新增字段 | `pos_published_at` 需迁移 | 使用配套回滚脚本删除字段；上线前先备份 |
| F1 方案 A 移除阶段类型 | 已配置 AI 面试/实操的岗位无法直接保存 | 保留历史只读展示；必要时切换方案 B |
| S4 删除收紧 | 有删除在招岗位需求的运营流程受限 | 回滚删除校验提交，或启用独立删除接口 |

所有数据库变更必须提供迁移与回滚脚本，先在测试库执行，不在生产环境自动执行。

---

## 9. 暂不纳入本计划

- 岗位管理之外模块的断点（候选人流程页、面试评估、Offer 审批等）。
- 批量通知、批量安排面试的完整后端能力建设（本计划仅处理"假成功"提示）。
- 岗位管理的权限点细化到按钮级（本计划仅到角色级）。

---

## 10. 实施顺序建议

1. S1、S2（越权读写）→ 最小改动、收益最高。
2. S3（企业兜底）→ 与 S1/S2 共用严格企业解析。
3. S6、S8（状态与并发加固）。
4. F1、F2、F3、F4（流程断点）。
5. S4、S5、S7（删除、角色、只读语义）。
6. F5（字段迁移，单独提交并单独验证）。
7. S9 低危项。
