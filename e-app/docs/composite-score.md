# 岗位阶段通过比例与逐阶段淘汰

## 目标

企业可为每个招聘判定项单独设置通过比例：AI 初筛一项，招聘流程中每一次笔试、面试、实操各一项。每个阶段独立判定，不再先算综合权重分再淘汰。

- AI 初筛满分 100，配置 30% 即 AI 分 ≥30 进入招聘流程，<30 自动淘汰。
- 笔试、面试每轮各自设置通过比例，达到通过分进入下一阶段，未达到自动淘汰。
- 面试直接使用 AI 面试报告的五维总分（`evl_overall_score`）作为本轮得分。
- 两次笔试、两次面试分别配置、分别判定，不合并成一个固定比例。
- 所有阶段按顺序必做，不允许跳过，未通过即淘汰；不再提供「必选阶段 / 允许跳过 / 未通过可终止流程」开关。

## 判定口径

- AI：`app_matched_score` / AI 分析总分与岗位 AI 通过比例比较（满分 100）。
- 笔试：本轮百分制成绩 `得分 ÷ 试卷总分 × 100` 与阶段通过比例比较；实际合格线为 `试卷总分 × 通过比例`，人工组卷总分非 100 时同样成立。
- 面试：每轮面试结束并生成 AI 报告后，取报告 `overallScore` 与阶段通过比例比较（满分 100）。
- 相等视为通过；未完成阶段只显示待完成，不提前淘汰。
- 淘汰写入 `t_app_record.app_status = NOT_HIRED` 和 `end_reason = STAGE_THRESHOLD_REJECTED`，并在人才库标记淘汰来源。
- 当前阶段得分取最近一次已评分阶段；淘汰候选人保留得分，但在列表中排在未淘汰候选人之后。

## 界面

1. 求职者卡片：64dp 当前阶段得分圆环、通过/未通过/已淘汰状态、阶段得分构成面板（不显示「阶段通过情况」标题和说明文案）；笔试得分行仅显示分数，不再提供「查看评分报告」入口；不再重复绘制阶段轨道。
2. 已淘汰卡片仅在姓名旁标签和置灰主按钮显示「已淘汰」，得分圆环下不再重复显示；仍保留打招呼和更多菜单查看原因，已录用显示「已录用」。
3. 面板按 AI / 笔试 / 面试 / 实操汇总；多轮显示 `2次`、`1/2次`，未开始显示 `待完成`；通过项显示百分比。
4. 点击面板打开半屏明细：逐阶段显示得分、通过比例、已通过/未通过，底部说明笔试按试卷总分折算。
5. 工具栏「通过分」进入设置页：按分类分组，每项 1–100% 独立滑杆，各项不要求合计 100；支持恢复默认。
6. 阶段编辑弹窗：字段名为「合格分数线 (%)」，必填星号为红色；通过比例使用「右侧百分比输入 + 滑块」，阶段卡片摘要显示「合格分数线 N%」。已删除笔试说明条和底部公式/流程说明两段注释，弹窗更紧凑。
7. 旧后端返回 404 时提示「服务器尚未部署阶段通过分接口」；数据库缺表时提示「数据库尚未执行阶段通过分配置迁移」。

## 后端

- 表：`t_pos_score_weight`，按岗位保存带版本的 JSON，如 `{"version":2,"ai":30,"stage:101":70,"stage:102":60}`。
- 接口：`GET /system/enterprise/jobs/{posId}/score-weights`、`PUT /system/enterprise/jobs/{posId}/score-weights`。
- 配置工具：`JobPassScoreSupport` 负责解析、默认值、流程增减阶段后的补位、1–100 校验。
- 判定服务：`JobStageDecisionService` 负责 AI/笔试/面试判定、阶段节点收口和候选人进度构建；笔试合格线按 `paperTotalScore × passScore / 100` 换算。
- 流程保存：`EnterpriseJobServiceImpl.saveWorkflow` 强制 `psg_is_required = 1`，阶段配置固定 `skip=false`、`terminate=true`；阶段通过比例限定 1–100。
- 面试排期：`InterviewScheduleMapper.xml` 不再按 `psg_is_required` 过滤前置笔试，历史可选阶段也按必做校验。
- 默认值：AI 通过比例 30%；每个流程阶段取 `t_process_stage.psg_pass_threshold`，缺失或不在 1–100 时回退 60。
- 兼容：旧版无 `version=2` 的权重 JSON 不按通过比例解释，回退默认值，避免把旧权重当阈值。
- 缺表时读取回退默认通过比例，候选人列表仍可打开；通过分页会提示先执行迁移。

## 迁移与部署

1. 执行 `backend/doc/migration_job_score_weight_20261210.sql`（已由用户执行）。
2. 部署新后端 JAR。
3. 安装新版 E-App APK。

回滚脚本：`backend/doc/rollback_job_score_weight_20261210.sql`。

旧 JAR 未部署前 `/score-weights` 返回 404，卡片会回退显示 AI 分，无法完成真实阶段淘汰联调。

## 验证

- 后端：`mvn -q -pl ruoyi-system -am "-Dtest=JobPassScoreSupportTest,JobStageDecisionServiceTest,EnterpriseJobWorkflowInstanceTest" "-Dsurefire.failIfNoSpecifiedTests=false" test` 通过；面试排期、笔试终判回归通过。
- Flutter：`job_publish_workflow_test.dart`、`job_exam_invite_page_test.dart`、`job_composite_score_test.dart`、`job_candidates_screening_test.dart` 共 46 项通过；`talent_interview_invite_sheet_test.dart` 26 项通过。
- 静态检查：本轮修改的 Dart 文件 `flutter analyze` 无 error/warning。
- 构建：后端 JAR 148,472,568 bytes，SHA-256 `A6A2EF3DCB26391189E5E7E2D9528942E3AA6028D92A7787BBBF7141715D8C8C`（2026-12-10 17:53）；Release APK 114,217,727 bytes（108.9MB，19:45），SHA-256 `8201618980EBD84680854F7ADCBC4A340D6A27A07690977F087B856A74305995`，已安装 `emulator-5554`，根目录交付包同步更新。
- 实机（2026-12-10，旧后端）：高级 Java 开发岗位阶段弹窗只显示百分比输入与滑块，三个流程开关已移除；拖动从 70% 到 38% 时输入框与公式同步更新，取消后未写真实数据；通过分页显示 AI 30%、笔试 70%、面试 70%，候选人卡片显示「已通过 · 30%」「未通过 · 70%」。
- 待新后端部署后验证：保存阶段时数据库强制 `psg_is_required=1`、跳过配置失效、1–100 通过比例校验，以及历史可选笔试阶段不能再绕过后进入面试。
- 面试自动判定依赖 `t_int_session.ses_appointment_id -> t_sch_appointment.apt_stage_id`；无预约或阶段为空的历史会话只保留 AI 报告，不自动淘汰。
- 自动终判已改为按阶段通过比例收口，会自动推进或淘汰；实时 AI/笔试/面试新数据联调仍需实际业务触发验证。
