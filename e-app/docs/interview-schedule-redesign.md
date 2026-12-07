# 面试日程蓝白视觉改造

页面入口：首页「近期面试 → 更多」，以及现有面试日程入口。正式入口仍为 `lib/main.dart`。

- 周历默认展示，卡片月份栏右侧并排放置回到今天、展开或收起月历；月份及左右切换在左侧，装饰插画按可用宽度调整。页面标题和返回箭头采用黑色。已删除「全部日期」「日期范围」及其底部工具栏，再点一次已选日期可取消单日筛选、恢复完整列表。
- 状态筛选使用现有的待面试（0）、已确认（1）、已取消（2）、已完成（3），以及现有结束时间规则派生的已失效；没有增加已预约、已改期等业务状态。未知状态保留在「全部」。
- 筛选针对当前日期条件下已读取的日程；不将局部数量展示为总量。仍可继续翻页查找匹配记录，空结果不阻断分页。刷新、日期切换与操作返回保留状态筛选；跨过结束时间和回到前台时更新失效归类。
- 时间下方仅展示真实时长，删除逐条重复的月/日文字；完整列表跨日期或包含非当日记录时使用日期分组标题，单日查询不重复显示日期。时间线与卡片统一放在浅白圆角区域，继续复用详情、候选人和岗位跳转、改期和开始面试逻辑。

## 文件

- `lib/features/enterprise/dashboard/home_interviews_page.dart`：页面布局与状态筛选绑定。
- `lib/features/enterprise/dashboard/widgets/home_interview_calendar.dart`：新增可选日程样式，首页默认样式继续沿用。
- `lib/features/enterprise/dashboard/widgets/home_interview_timeline.dart`：时间层级与按状态着色的时间线。
- `lib/features/enterprise/dashboard/widgets/home_interview_schedule_card.dart`：头像区域、信息布局与白色圆角卡片。
- `lib/features/enterprise/dashboard/widgets/interview_schedule_filters.dart`：现有状态的筛选按钮及匹配规则。
- `lib/features/enterprise/dashboard/widgets/interview_schedule_art.dart`：Flutter 原生日历插画及底部波纹，无新增素材或依赖。
- `test/home_interviews_page_test.dart`：更新日历入口验证，补充筛选、跨页匹配、条件保持及时间边界验证。

## 预览与验证

[周历与列表预览](interview-schedule-redesign-20261203.png) · [月历展开预览](interview-schedule-month-20261203.png)

预览使用隔离示例数据和系统中文字体；正式 App 继续请求原接口，没有修改后端、数据库或写入示例记录。

定向验证：`flutter test --no-pub test/home_interviews_page_test.dart test/home_interview_start_test.dart test/home_interview_reschedule_test.dart test/home_interview_calendar_test.dart`。61 项业务与布局测试，加 1 项隔离示例渲染通过；覆盖 320dp、双倍字号、横屏、日期竞态、刷新、分页去重、失败重试、改期门禁及移除工具栏后的日期选择、取消筛选和回到今天。相关文件静态检查、格式检查通过。

正式入口 Android Debug 已使用 Gradle 缓存离线构建并安装 `emulator-5554`，可登录后从「首页 → 近期面试 → 更多」查看。示例渲染不代表真实接口和会议设备联调。

本次工具栏精简后的正式 APK 已在现有登录会话中检查真实日程、指定日期空状态及标题右上角回到今天，确认框选内容和空行已删除。没有操作真实面试的改期或开始按钮，没有写入业务记录。

最新按钮位置调整仅涉及页面和共享日历两个布局文件：回到今天移入卡片，保留原单日查询回调，标题和返回改为纯黑。22 项定向验证（`home_interviews_page_test.dart`、`home_interview_calendar_test.dart` 和隔离示例渲染）及静态检查通过。

此版本 Debug 已构建并更新模拟器，实际页面确认标题和返回为黑色，回到今天与展开按钮在卡片内并排，插画与按钮无重叠。
