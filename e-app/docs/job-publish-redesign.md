# 企业端岗位发布页 UI 改造

## 页面调整

- 按参考图采用蓝白渐变背景、顶部几何环境光、轻量波纹、透明导航栏及深蓝返回按钮，保留两步发布指示。
- 顶部 Banner 收紧高度，继续显示真实企业名和对应发布/编辑/预览文案；右侧使用原生绘制的玻璃建筑和环绕线，无新增图片或网络素材依赖。
- JD 导入区改为蓝色选择文档按钮、分隔线和文件要求说明，保留 AI 标记及「AI 结果仅供参考」。加载、进度、草稿核对、错误重试及重新选择状态继续使用原数据。
- 新增招聘流程入口缩为轻量描边行，保留新增/编辑/移除阶段及原提交顺序。
- 基本信息、薪资与任职条件、岗位描述、技能标签采用同一组白色圆角卡片，配有线性图标、01–04 编号和柔和背景曲线。
- 普通手机宽度采用左侧字段名、右侧浅蓝输入区。窄屏或大字号自动改为上下排列，姓名/城市/部门/薪资等字段不再依赖浮动标签；必填星号、原验证及错误提示保留。
- 职责与要求保留多行输入和 10000 字计数；技能添加/编辑/删除、最多 30 项及必备标识继续沿用原实现。
- 底部渐变预览/确认按钮保留安全区和键盘适配，预览态仍可返回修改。局部修复横屏下导入回填提示条被全局底部边距推到屏幕外的问题，只在此提示设置正常边距。

## 保留的业务行为

未修改 API、后端、数据模型或数据库。企业准入、部门/城市选择、薪资面议及上下限校验、JD 解析与人工核对、防止重复导入/发布、离开草稿确认、编辑岗位、创建失败重试、创建成功但流程保存失败时仅重试流程、成功响应缺少编号时返回核对等行为保留。

## 修改文件

- `lib/features/enterprise/jobs/job_publish_page.dart`：组合新版布局，保留原字段/controller/key/validator 和业务方法。
- `lib/features/enterprise/jobs/widgets/job_publish_visuals.dart`：页面背景、建筑 Banner、分组卡片及波纹。
- `lib/features/enterprise/jobs/widgets/job_publish_field_row.dart`：共用字段图标、必填标签与响应式左右/上下布局。
- `lib/features/enterprise/jobs/widgets/jd_document_import_card.dart`：导入按钮、说明及窄屏排版。
- `lib/theme/app_theme.dart`：新增岗位发布页颜色，不修改既有颜色值。
- `test/job_publish_layout_test.dart`：窄屏、大字号、横屏、键盘及字段校验布局验证。

## 预览与运行

[手机首屏](job-publish-redesign-20261203.png) · [职责与技能区](job-publish-description-20261203.png) · [完整长图](job-publish-full-20261203.png)

预览由中文字体和隔离示例企业资料渲染；完整长图使用较高画布展示全部分组，手机中仍为正常滚动页面。正式 `lib/main.dart` 继续读取真实企业发布选项，未创建测试岗位、上传真实 JD 或改动数据库。

```text
cd e-app
flutter run -d emulator-5554
```

登录后打开「岗位 → 发布岗位」。

## 验证

41 项既有发布/JD 导入/流程回归、6 项新增布局验证及 1 项中文字体渲染通过，共 48 项。覆盖表单校验、预览返回、部门和城市选择、面议、导入核对与覆盖确认、流程配置及失败恢复、重复提交保护、320dp/双倍字号/横屏/键盘。相关静态分析和 6 个本轮 Dart 文件的格式检查通过。

正式入口 Debug 已使用原依赖缓存离线构建并安装 `emulator-5554`。真实登录会话确认企业名、首屏字段、下方薪资/描述/技能区域、固定底部按钮及安全区；实际打开软键盘确认当前输入框可见，测试后恢复模拟器原键盘显示设置。未输入/提交真实岗位、上传文档或写入数据库。设备截图仅留本地 `build/`。

```text
flutter test --no-pub test/job_publish_page_test.dart test/job_publish_jd_import_test.dart test/job_publish_workflow_test.dart test/job_publish_layout_test.dart
```
