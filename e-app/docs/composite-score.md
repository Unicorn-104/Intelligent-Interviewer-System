# 岗位阶段通过分与逐阶段淘汰

## 目标

企业可为每个招聘判定项单独设置通过分：AI 初筛一项，招聘流程中每一次笔试、面试、实操各一项。每个阶段独立判定，不再先算综合权重分再淘汰。

- AI 初筛满分 100，配置 30 分即 AI 分 ≥30 进入招聘流程，<30 自动淘汰。
- 笔试、面试每轮各自设置通过分，达到通过分进入下一阶段，未达到自动淘汰。
- 面试直接使用 AI 面试报告的五维总分（`evl_overall_score`）作为本轮得分。
- 两次笔试、两次面试分别配置、分别判定，不合并成一个固定比例。

## 判定口径

- AI：`app_matched_score` / AI 分析总分与岗位 AI 通过分比较。
- 笔试：本轮百分制成绩 `得分 ÷ 试卷总分 × 100` 与阶段通过分比较；已有试卷阈值继续用于 `exam_record` 的通过状态。
- 面试：每轮面试结束并生成 AI 报告后，取报告 `overallScore` 与阶段通过分比较。
- 相等视为通过；未完成阶段只显示待完成，不提前淘汰。
- 淘汰写入 `t_app_record.app_status = NOT_HIRED` 和 `end_reason = STAGE_THRESHOLD_REJECTED`，并在人才库标记淘汰来源。
- 当前阶段得分取最近一次已评分阶段；淘汰候选人保留得分，但在列表中排在未淘汰候选人之后。

## 界面

1. 求职者卡片：64dp 当前阶段得分圆环、通过/未通过/已淘汰状态、阶段通过情况面板、阶段轨道。
2. 面板按 AI / 笔试 / 面试 / 实操汇总；多轮显示 `2次`、`1/2次`，未开始显示 `待完成`。
3. 点击面板打开半屏明细：逐阶段显示得分、通过分、已通过/未通过，底部说明未达到通过分自动淘汰。
4. 工具栏「通过分」进入设置页：按分类分组，每项 0–100 独立滑杆，各项不要求合计 100；支持恢复默认。
5. 旧后端返回 404 时提示「服务器尚未部署阶段通过分接口」；数据库缺表时提示「数据库尚未执行阶段通过分配置迁移」。

## 后端

- 表：`t_pos_score_weight`，按岗位保存带版本的 JSON，如 `{"version":2,"ai":30,"stage:101":70,"stage:102":60}`。
- 接口：`GET /system/enterprise/jobs/{posId}/score-weights`、`PUT /system/enterprise/jobs/{posId}/score-weights`。
- 配置工具：`JobPassScoreSupport` 负责解析、默认值、流程增减阶段后的补位、0–100 校验。
- 判定服务：`JobStageDecisionService` 负责 AI/笔试/面试判定、阶段节点收口和候选人进度构建。
- 默认值：AI 通过分 30；每个流程阶段取 `t_process_stage.psg_pass_threshold`，缺失时 60。
- 兼容：旧版无 `version=2` 的权重 JSON 不按通过分解释，回退默认值，避免把旧权重当阈值。
- 缺表时读取回退默认通过分，候选人列表仍可打开；通过分页会提示先执行迁移。

## 迁移与部署

1. 执行 `backend/doc/migration_job_score_weight_20261210.sql`（已由用户执行）。
2. 部署新后端 JAR。
3. 安装新版 E-App APK。

回滚脚本：`backend/doc/rollback_job_score_weight_20261210.sql`。

旧 JAR 未部署前 `/score-weights` 返回 404，卡片会回退显示 AI 分，无法完成真实阶段淘汰联调。

## 验证

- 后端：`mvn -q -pl ruoyi-system "-Dtest=JobPassScoreSupportTest,JobStageDecisionServiceTest" test`。
- Flutter：`flutter test test/job_composite_score_test.dart test/job_candidates_screening_test.dart`。
- 静态检查：本轮修改的 Dart 文件 `flutter analyze` 无 error/warning。
- 构建：后端 JAR 148,472,783 bytes（2026-12-10 15:10）；Release APK 114,234,087 bytes（108.9MB），已安装 `emulator-5554`。
- 实机：当前远端仍是旧 JAR，候选人卡片回退展示 AI 34 分、通过分 30、1/1 阶段通过；通过分页正确提示「服务器尚未部署阶段通过分接口」。
- 待完成：新 JAR 与 APK 部署后的真实多阶段淘汰联调。
