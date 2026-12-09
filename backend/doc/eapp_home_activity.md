# 企业 App 今日概览与动态快讯

## 接口与数据口径

- `GET /system/dashboard/home`：返回 `date`、`timezone=Asia/Shanghai`、`asOf`、`stats`、`briefs`。
- `stats.applications/interviews/positions` 均含 `count`（今日累计）和 `change`（与昨日同一时刻累计之差）；负值和真实零值原样返回。
- `briefs` 最多三项，每类一项：`kind`、该类今日 `count`、最新一条 `latest`。快讯中的岗位是该类最新岗位，点击进入该岗位相关页面；完整记录通过全部动态查看。
- `GET /system/dashboard/activities?pageSize=20&cursor=...`：返回 `items` 与 `nextCursor`，无下一页时为 null；每页限制 1–50 条。排序为事件时间、类型、来源 ID 三项降序，游标包含这三个值，避免同秒事件漏页、重复或新数据插入引起页码漂移。
- 动态记录：`id`、`kind=application/interview/position`、`positionId`、`positionTitle`、`occurredAt`（明确 `+08:00`）。不返回求职者姓名、联系方式或简历。

投递依据 `t_app_record.app_created_at`，一份真实投递一条；撤回、状态变化不产生第二份投递。面试依据 `t_sch_appointment.apt_created_at`，一条新预约一条，不按面试开始日期统计，不因改期或多位面试官关联重复计数。

岗位依据 `t_pos_status_log` 中最早一条 `psl_to_status=1` 的上架日志；企业创建即发布、草稿后发布会在原事务中补记首次上架日志。重复上线不覆盖已知首次上架时间。原平台审核发布日志继续兼容。历史在招岗位完全没有上架日志时，仅能兼容使用 `pos_created_at`，无法从现存数据还原精确的历史首次上架时刻；历史下线且无发布日志的岗位，其后续首条发布日志也只能代表首次可观测发布，不宣称完整历史。未批量回填或改写历史记录。

## 权限、一致性与展示

新接口要求企业角色 `admin/biz_1/biz_2/biz_3`，企业 ID 仅从当前登录用户已审核绑定且启用的企业解析。未绑定返回 403，包含管理员；不回退默认企业，不接受客户端指定企业。旧 `/overview` 接口契约保持不变。

概览使用只读 REPEATABLE READ 事务，在同一数据库快照中读取今日、昨日和快讯，时间范围为北京时间自然日零点到服务端当前秒。`change` 明确比较昨日同期，不把今日总数伪装成增长值。全部动态为现存业务表的实时查询视图，并非不可变审计日志；岗位或关联业务被删除后，相应动态也不再展示。

首页保留搜索、通知、更多功能、面试日历、岗位详情和四 Tab。原宣传轮播、在招总量快捷统计由今日概览替换；旧统计组件和接口保留给其他调用方。下拉刷新、切回首页、App 恢复前台、相关页面返回时重新加载动态；没有新增 WebSocket 或宣称实时推送。

加载失败、权限不足、超时显示独立错误与重试，不补假零、不回退演示数据。只有 `lib/home_preview_main.dart` 使用明确隔离的示例数据。

## 部署与回滚

本功能没有新表、新依赖或数据迁移。需要既有 `t_pos_status_log`（原迁移 `migration_pos_status_log_20261020.sql`）和原有投递、面试、企业绑定表。本轮已只读核对目标库存在这些表，未建表、未修改业务记录。

先部署包含新接口的后端，再更新 App。未部署后端时，新页面会显示接口加载错误；不得以本地模拟器示例预览作为服务器部署完成的证明。回滚客户端与后端相关代码即可，既有岗位状态日志正常保留，无需删日志或改业务表。

## 验证入口

- 后端：`mvn -pl ruoyi-admin -am '-Dtest=EnterpriseHomeServiceTest,EnterpriseHomeMapperTest,EnterpriseJobPublishingTest,EnterpriseHomeControllerTest' '-Dsurefire.failIfNoSpecifiedTests=false' test`
- 真实 MySQL 只读验证：设置 `RECRUIT_HOME_MYSQL_SMOKE=true`、`RECRUIT_HOME_DB_URL`、`RECRUIT_HOME_DB_USER`、`RECRUIT_HOME_DB_PASSWORD` 后运行 `EnterpriseHomeMysqlTest`；凭据仅由进程环境提供。
- Flutter：`flutter test test/home_activities_test.dart test/enterprise_home_page_test.dart test/home_interview_calendar_test.dart test/home_application_card_test.dart`
- 示例预览：`flutter run -d emulator-5554 -t lib/home_preview_main.dart`；正式入口仍为 `lib/main.dart`。
