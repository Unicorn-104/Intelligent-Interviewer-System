# 岗位综合分与阶段权重

## 目标

企业可按岗位真实招聘流程配置综合分权重：AI 初筛单独一项，流程中的每次笔试、每次面试、每次实操各占一项。两次笔试、两次面试会分别出现在权重页和成绩明细中，不会合并成一个「笔试」或「面试」固定比例。

未完成阶段不按 0 分计算，只按已完成阶段权重重新归一，避免求职者因后续轮次尚未开始被压低分数。

## 计算口径

- 权重合计固定为 100%。
- 默认：AI 初筛 30%，其余可评分阶段均分 70%；没有可评分阶段时 AI 100%。
- 单阶段加权分 = 阶段得分 × 阶段权重 ÷ 100。
- 综合分 = 已完成阶段加权分合计 ÷ 已完成阶段权重合计 × 100。
- 阶段得分统一为百分制：笔试按 `得分 ÷ 试卷总分 × 100` 换算；面试取 `evl_overall_score`。
- 同一候选人在同一阶段有多条记录时，取最新一条：笔试按提交时间、面试按结束时间倒序。

示例：AI 82（30%）、笔试一 88（10%）、笔试二 84（10%）、AI 技术面试 89（20%），已完成权重 70%，加权分 59.6，综合分 `59.6 ÷ 70% = 85.1`；HR 面 90（30%）完成后综合分为 86.6。

## 界面

1. 求职者卡片：头像、状态标签、64dp 综合分圆环、成绩构成面板、阶段轨道。
2. 成绩构成：按 AI / 笔试 / 面试 / 实操汇总；多轮显示 `2次`、`1/2次`，未开始显示 `待完成`。
3. 点击成绩构成打开半屏明细：逐阶段显示得分、权重、加权分，底部展示已计入权重和归一公式。
4. 工具栏「权重」进入设置页：按分类分组，滑杆配置 0–100，顶部显示合计；合计不为 100 时禁止保存；支持恢复默认。
5. 旧后端返回 404 时提示「服务器尚未部署综合分权重接口」；数据库缺表时提示「数据库尚未执行综合分权重迁移」。

## 后端

- 表：`t_pos_score_weight`，按岗位保存 JSON，如 `{"ai":30,"stage:101":10,"stage:102":10}`。
- 接口：`GET /system/enterprise/jobs/{posId}/score-weights`、`PUT /system/enterprise/jobs/{posId}/score-weights`。
- 权重工具：`JobScoreWeightSupport` 负责解析、默认值、流程增减阶段后的补位和归一。
- 计算工具：`JobCompositeScoreCalculator` 负责按已完成阶段归一、分类汇总和阶段明细。
- 列表：`ScreeningServiceImpl.listResults()` 一次批量读取当前岗位所有候选人的阶段成绩，再逐人计算综合分并按 `finalScore` 降序。
- 兼容：建表迁移尚未执行时，权重读取回退默认权重，旧库仍可打开候选人列表；权重页会提示先执行迁移。

## 迁移与部署

1. 执行 `backend/doc/migration_job_score_weight_20261210.sql`。
2. 部署新后端 JAR。
3. 安装新版 E-App APK。

回滚脚本：`backend/doc/rollback_job_score_weight_20261210.sql`。

远端 `https://192.168.100.3:1269` 当前仍是旧 JAR，在完成迁移和部署前不会返回 `finalScore`、`scoreBreakdown` 或 `scoreSummary`，卡片会回退显示 AI 分。

## 验证

- 后端：`mvn -q -pl ruoyi-system -Dtest=JobScoreWeightSupportTest test`，3 项通过。
- Flutter：`flutter test test/job_composite_score_test.dart test/job_candidates_screening_test.dart`，22 项通过。
- 静态检查：相关 10 个 Dart 文件无 error/warning。
- 构建：Release APK 108.9MB，已安装模拟器；后端 JAR 148,455,531 bytes。
- 未完成：数据库迁移、新 JAR 部署、远端真实多阶段数据联调。
