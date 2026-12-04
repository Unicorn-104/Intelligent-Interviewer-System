# 企业端消息中心 UI 改造

## 视觉与交互

- 按参考图采用浅蓝渐变全页背景、柔和环境光及原生绘制的上下曲线，深蓝大标题与右侧「全部已读」。常规字号同行，大字号空间不足时分行。
- 系统消息置顶，与真实会话放在同一张 20dp 圆角白色卡片内；48dp 圆形头像、绿色圆角铃铛、姓名与时间、单行消息摘要及右侧真实未读数分层排列。分割线从文字左沿开始，长名称/摘要省略，大字号下时间独立一行，避免相互挤压。
- 无聊天会话时保留系统消息入口，展示聊天气泡图标与「暂无聊天会话」；加载、部分失败及重试沿用原逻辑。
- AI 助手采用蓝色渐变、浅色外圈及轻微阴影；保留拖动、吸边及点击打开，调整距边留白。列表底部预留滚动空间，最后一条可滚动到浮钮上方。
- 沿用原真实会话、通知、头像地址、时间格式和未读计数。全部已读的防重复/禁用/失败反馈、下拉刷新、30 秒轮询、前后台恢复、详情返回刷新及四 Tab 导航均保留，没有修改 API、模型、后端或数据库。

## 主要文件

- `lib/features/enterprise/notification/message_center_page.dart`：组合背景、页头和会话卡片，保留业务回调。
- `widgets/message_center_visuals.dart`：背景曲线、响应式页头与空状态。
- `widgets/message_session_tile.dart`：头像、姓名、摘要、时间和未读布局。
- `widgets/message_avatar.dart`、`widgets/system_message_icon.dart`：未读徽标及消息中心铃铛样式；聊天头像加载行为与系统通知详情的默认圆形铃铛保留。
- `lib/features/enterprise/assistant/enterprise_ai_launcher.dart`：AI 浮钮外观与留白。
- `lib/theme/app_theme.dart`：新增消息页色板，其他已有颜色值保持。

## 预览与运行

[消息中心预览](messages-redesign-20261203.png) · [空状态预览](messages-empty-20261203.png)

截图由中文字体和隔离示例数据渲染，未写入数据库；姓名首字头像为示例无图片时的原有回退。正式入口 `lib/main.dart` 继续使用接口数据，不将图片中的示例计数、姓名或时间硬编码到页面。

```text
cd e-app
flutter run -d emulator-5554
```

登录后打开底部「消息」。

## 验证

51 项定向业务/布局测试与 1 项中文字体渲染通过，覆盖真实数据绑定、消息入口、全部已读及部分失败、下拉刷新、系统消息、AI 打开/拖动/吸边、导航，以及 320dp 窄屏、双倍字号、横屏、长名称/摘要、跨年时间、99+ 和空状态。

相关静态分析与 9 个本轮 Dart 文件的格式检查通过，正式入口 Debug 已使用原依赖缓存离线构建并安装 `emulator-5554`。已检查真实会话头像、系统消息摘要与未读 9、圆角会话卡片、蓝白背景、AI 浮钮、底部选中态与安全区域；实际设备检查保留未读状态，全部已读及聊天跳转由隔离测试验证。设备截图仅保留在本地 `build/`，不将真实会话信息纳入预览文档。

```text
flutter test --no-pub test/message_center_page_test.dart test/message_center_layout_test.dart test/system_messages_test.dart test/enterprise_ai_launcher_test.dart test/enterprise_shell_test.dart
```
