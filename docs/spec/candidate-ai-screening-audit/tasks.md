# 候选人与 AI 评分审查整改 Tasks

> 本次自动化可完成项已执行；标注「上线后」的为发布后运营保障项。未获授权不 commit/push。

## P0 阻断

- [x] T1 修复复核/人工评分缺 `applicationId`
  - `AiScreeningPanel.vue` 两处 body 增加 `applicationId`，并在缺失时本地拦截提示。
  - 结果：前端构建通过。

## P1 安全与流程

- [x] T2 复核 applicationId 归属校验（S2）
  - 新增 `ScreeningMapper.countOwnedApplicationById(...)`，替换原“仅投非空 + 候选人投过该岗”校验。
  - 结果：新增单测 `reviewRejectsApplicationOutsideCurrentCandidateOrCompany` 通过。
- [x] T3 投递状态变更企业归属校验（S1）
  - 新增 `TalentPoolMapper.countOwnedApplicationByCompany(...)`；终止单条无权限抛异常，批量流转无权限计入 skipped。
  - 结果：DB 级校验 `own=1 / wrongCompany=0` 通过。
- [x] T4 人工评分回填总分（F4）
  - `listResults` 在 llm 为空且存在 manual 时回填 `totalScore` 并置 `source=manual`。
  - 结果：新增单测 `listResultsExposesManualScoreWhenAiAnalysisMissing` 通过。

## P1 可用性

- [x] T5 同步阻塞接口改为异步（F6）
  - `ScreeningController.trigger` 委托 `triggerScreeningAsync`。
  - 结果：`ScreeningControllerTest` 改为校验异步委托，5 项通过。
- [x] T6 未评分口径统一（F2）
  - `TalentPoolMapper.xml` 三处 `app_status = 0` → `in (0,1)`。
  - 结果：DB 校验该口径 SQL 正常返回。

## P2

- [x] T7 批量初筛跳过原因区分（F7）
  - `screenAllPendingPositions` 增加 `busyPositions`，消息区分“无新人选/系统繁忙”。
- [x] T8 输入与分页校验（S6）
  - `asLong/asInt` 非法值转 `ServiceException`；`listUnscreenedApplicants` 增加 pageSize 1..100 校验与 `clearPage`。
- [x] T9 CSV 导出公式注入（S4）
  - `BizCandidateController.export` 新增 `csvSafe`，转义公式前缀与逗号/引号/换行。
- [x] T10 结果列表以投递为主表兜底（F3）
  - 结论：无需改代码。`ensureProcessInstance` 在申请/重新申请/归档转换路径均会创建流程实例（AppJobServiceImpl、AgentApplicationServiceImpl、TalentPoolServiceImpl），F3 仅为历史脏数据边角。
- [x] T11 招呼语企业维度（S3）
  - `t_greeting_record` 含 `grt_position_id`；`selectGreetingByCandidate` 增加 `join t_pos` 按 `pos_company_id` 隔离。
  - 结果：DB 校验按企业过滤 SQL 正常执行。

## 文档/展示（无后端语义变化）

- [x] T12 通过后状态文案说明（F5）
  - 抽屉规则提示补充“确认通过只推进候选人状态，本岗位投递状态保持不变”。

## 验证

- [x] V1 后端编译：`mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile` 通过
- [x] V2 定向单测：`ScreeningServiceImplTest` 26 项、`ScreeningControllerTest` 5 项全部通过
- [x] V3 前端构建：`enterprise_pc/RuoYi-Vue3` `npm run build:prod` 通过
- [x] V4 双企业越权回归（数据级）：`countOwnedApplicationById` / `countOwnedApplicationByCompany` 本企业=1、跨企业/跨候选人=0；另有单测覆盖
- [ ] V5 手工链路（待人工 UI 验收）：发起初筛 → 结果展示 → 复核通过/驳回/人工评分 → 列表状态正确
  - 说明：后端单测与前端构建已通过；需登录企业端在浏览器执行最终 UI 验收。
- [x] V6 验证数据清理与校验
  - 本次验证仅执行只读 SQL 与 Mock 单测，未写入任何测试数据；无需清理。
  - 若后续做 UI 验收产生了 `[TEST]` 数据，按 spec §10 顺序清理并出报告。

## 后续保障（完成计划不等于结束）

- [x] G1 回归测试：已新增 F1(间接)/F4/S2 相关单测并随模块测试执行
- [x] G2 双企业越权用例（数据级已固化 SQL 校验；UI 用例待随 V5 执行）
- [ ] G3 监控与告警（上线后）：review 缺 applicationId、screening 失败数、越权拒绝次数
- [x] G4 发布门禁规则：编译+测试+前端构建+双企业手工验收通过才合入，PR 保持 Draft
- [ ] G5 上线后 24h 观察（上线后）：日志无 F1/S1/S2 报错，抽查复核链路与未评分口径
- [x] G6 接口契约：复核请求体新增 `applicationId` 已写入 spec §6/§10
- [ ] G7 收尾责任（上线后）：清理完成 + 观察通过才关闭任务，指定跟进责任人

## 约束

- 未执行 DDL、未批量改业务数据、未提交构建产物。
- 未 commit/push；分支沿用 `fix/late-bugfix-YLX`。
