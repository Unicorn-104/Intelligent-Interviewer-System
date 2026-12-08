# 笔试 AI 评分报告

## 数据表

求职者笔试作答存放在 `t_exam_answer`：

- `ean_record_id` 关联 `t_exam_record.erc_id`
- `ean_question_id` 关联题目，`ean_content` 为作答，`ean_score` 为系统判分
- `t_exam_result` 保存客观分、主观分、总分、通过结论和 AI 报告
- `t_exam_record.erc_status=4` 表示已评分，`erc_pass_status=2` 表示主观题待评分

## 分数口径

报告与页面总分固定取 `t_exam_record.erc_total_score`，AI 只生成总结、优势、薄弱点、建议、后续建议和逐题点评。模型输出中的 `score` 会被丢弃，不允许改写系统分。

## 数据库迁移

```bash
mysql -h <host> -P <port> -u <user> -p <database> \
  < backend/doc/migration_exam_ai_report_20261208.sql
```

新增字段：`ers_ai_status`、`ers_ai_error`、`ers_ai_report`、`ers_ai_generated_at`。回滚脚本为 `rollback_exam_ai_report_20261208.sql`。

## 配置

```yaml
app:
  report:
    exam:
      enabled: true
      max-tokens: 4000
      call-timeout-seconds: 90
      max-concurrent-requests: 2
      retry-window-minutes: 10
      max-answer-chars: 2000
      max-questions: 80
      max-payload-chars: 60000
```

模型与密钥复用 `t_model_provider` 中启用的模型，优先读取 `scene=exam` 的 `mpp_params_json`，未配置时回退到第一条启用模型。

## 触发与接口

- 终判且 `erc_pass_status != 2`：事务提交后异步生成。
- 主观题待评分：不生成。
- `GET /enterprise/exam/results/{recordId}/ai-report`：读取状态与报告。
- `POST /enterprise/exam/results/{recordId}/ai-report`：手动生成或失败重试。
- 状态：`0` 未生成、`1` 生成中、`2` 成功、`3` 失败。

接口会先同步抢占状态为 `1` 再返回，前端可立即进入轮询；生成超过 2 分钟仍未完成时前端停止自动轮询，可手动刷新。

## 页面入口

- 企业 PC：笔试管理 → 成绩报告 → AI 笔试评分报告。
- E-App：岗位 → 求职者 → 笔试阶段卡片显示笔试分，点击「查看评分报告」。
- 候选人卡片圆环使用笔试百分制（原始分 / 试卷满分），原始分和满分保留在卡片文字及报告头部。

## 验证

```bash
mvn -pl ruoyi-system -Dtest=ExamReportGeneratorTest -DfailIfNoTests=false test
EXAM_LIVE_API_KEY=<key> mvn -pl ruoyi-system -Dtest=ExamReportGeneratorLiveTest -DfailIfNoTests=false test
cd e-app && flutter test test/exam_report_page_test.dart test/job_detail_view_data_test.dart
```

部署时必须同时更新后端 JAR；旧 JAR 不包含 `/ai-report` 接口和候选人 `examScoreRate` 字段，E-App/PC 只能显示「暂无评分数据」。
