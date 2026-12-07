# 企业端「我的」页面改造

## 页面与交互

- 后续尺寸调整：红框中的企业管理与招聘工具网格图标由 62dp 缩为 48dp（约缩小 23%），背景圆角由 15dp 改为 12dp，图标到文字间距由 8dp 收至 6dp、行间距由 18dp 收至 14dp；文字字号、入口点击区域宽度、个人头像及企业信息横幅图标保持。
- 蓝白渐变背景、页头建筑装饰、深蓝标题及右侧设置齿轮。
- 20dp 圆角个人资料卡，保留真实姓名、头像、资料编辑入口和保存后的头像刷新；底部采用原生绘制的浅蓝波纹。无头像或加载失败继续使用原姓名首字回退。
- 企业管理采用白色分组卡片、蓝色标题短线、企业信息横幅和四个立体图标入口；保留企业信息、部门管理、成员管理、通知模板、集成配置的原导航。
- 招聘工具采用相同卡片和图标规范，保留人才库、录播、改期审批、笔试管理及监控监考，审批角标仍使用原接口计数，超过 99 显示 `99+`。
- 常规字号每行四项，大字号切为两项，文字随系统字号放大，不用缩小文字来挤进固定网格；页面整体滚动并适配底部导航和安全区域。
- 加载、失败重试、退出登录、下拉刷新、重复点击 Tab 回顶、路由返回与数据回读沿用原逻辑。本轮没有修改接口、数据模型、后端或数据库。

## 文件

- `lib/features/enterprise/profile/account_page.dart`：组合页头、身份卡和招聘工具，保留原业务方法。
- `lib/features/enterprise/profile/settings_page.dart`：企业管理分组、企业信息入口及原回调。
- `lib/features/enterprise/profile/widgets/profile_home_visuals.dart`：背景、建筑装饰、页头和个人卡片波纹。
- `lib/features/enterprise/profile/widgets/profile_identity_card.dart`：真实姓名/头像及个人资料入口。
- `lib/features/enterprise/profile/widgets/profile_feature_grid.dart`：共用立体图标、响应式功能网格和审批角标。
- `lib/theme/app_theme.dart`：新增个人中心色板，既有颜色保持。
- `pubspec.yaml`：注册本地图片素材。

## 素材与来源

使用内置 `image_gen` 生成一张透明 PNG 图标图集，保存到 `e-app/assets/images/profile-feature-atlas.png`。该文件随 App 打包，页面从同一图集中显示十个功能图标，无外部图片服务依赖。原始透明度保留，未修改或替换用户头像。

图集为五列两行：企业信息、部门、成员、通知、集成；人才库、录播、改期审批、笔试管理、监控监考。原生代码负责背景、卡片及文字，图集只承载装饰图标。

最终生成提示词：

```text
Create ONE production-ready transparent PNG sprite atlas for a modern Chinese enterprise recruitment mobile app. This is one cohesive icon sprite-sheet asset, NOT a screenshot or UI mockup. Wide landscape canvas with EXACTLY 5 EQUAL COLUMNS and 2 EQUAL ROWS, each cell same size, objects centered at the geometric center of each cell, consistent object size about 65% of the cell width and height, generous transparent gutters, no overlap between cells, no text, no letters, no labels, no dividing lines, no background panels. Soft premium 3D clay/glass app illustrations, rounded bevels, soft studio lighting from upper left, clean silhouettes, delicate contact shadows only, pearl whites and pastel azure/royal blue primary palette, subtle purple/teal accents. Exact order left to right: TOP ROW: (1) company office buildings, blue glass two towers with small mint trees on an isometric base; (2) department org chart, blue rounded node tree with one upper node and three lower nodes; (3) team members, two round soft blue human bust silhouettes; (4) notification bell, warm golden yellow bell tilted gently with subtle ringing accents; (5) integration settings, two stacked lavender rounded slabs and small purple gear. BOTTOM ROW: (1) talent folder, two azure file folders with white person silhouette; (2) video recording, a bright blue rounded media screen with white play triangle and little progress line underneath; (3) reschedule approval, a white and azure calendar with blue binder rings and small mint check badge; (4) written test management, a lavender clipboard with checklist and blue pen; (5) exam monitoring, a jade mint green shield with white checkmark and small translucent mint oval platform. Keep the ten pictograms charming, clear and legible at 56 pixels. All icons fully within their own equal cell with transparent margins. No user portrait. Do not render an app page, navigation bars, Chinese text or captions.
```

## 预览与运行

[个人中心预览](profile-redesign-20261203.png)

预览使用隔离示例姓名和首字头像，并复用正式四 Tab 容器；未写入真实资料或数据库。正式 `lib/main.dart` 读取真实账号资料。

```text
cd e-app
flutter run -d emulator-5554
```

登录后打开底部「我的」。

## 验证

51 项定向业务/布局测试及 1 项中文字体与图标渲染通过，覆盖资料编辑/头像更新/取消/保存失败、设置、企业信息、原工具入口、下拉刷新、错误重试、导航、审批角标及 320dp/双倍字号/横屏/长姓名布局。相关静态分析通过。

8 个本轮 Dart 文件格式检查通过，正式入口 Debug APK 已使用原依赖缓存离线构建并安装 `emulator-5554`，已核对 APK 包含新图集。实际登录会话确认真实头像/姓名、十个立体图标、两组功能卡片、设置与个人资料的打开/返回、下方完整滚动及底部导航安全区；未保存资料或改动业务数据。真实页面截图仅保存在本地 `build/`。

```text
flutter test --no-pub test/profile_page_test.dart test/profile_home_layout_test.dart test/profile_data_source_test.dart test/company_info_page_test.dart test/enterprise_shell_test.dart
```
