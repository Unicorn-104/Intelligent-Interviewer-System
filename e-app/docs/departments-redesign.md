# 部门管理：逐级浏览与底部抽屉

## 部门详情视觉优化（2026-12-04）

按新参考图仅优化部门详情：蓝色渐变与柔和波纹页头、白色返回/标题及浅色状态栏图标；全页浅蓝环境光背景、图标式路径导航、圆角资料卡、负责人/上级信息图标、三张独立浅蓝统计卡。编辑与删除移入右上更多菜单，仍复用原编辑抽屉、二次删除确认和服务端门禁。下级部门改为独立圆角卡片，添加浅色负责人图标；右下新增子部门改为蓝色渐变胶囊按钮。

新增 `widgets/department_detail_visuals.dart`，颜色集中于 `AppColors`。共用列表新增可选详情样式，目录默认保持原紧凑行；没有改动真实数据绑定、API、后端、数据库或依赖。23 项部门业务/布局与中文渲染验证通过，覆盖更多菜单进入编辑/删除、原逐级浏览与搜索筛选、320dp/双倍字号/横屏/软键盘、中文长部门名和编辑抽屉返回；本轮 6 文件静态分析无问题、格式检查通过。

正式入口 Debug 已离线构建并安装模拟器，实际已登录会话中确认真实人力资源部与直属组、白色状态栏图标、更多菜单、编辑回填及取消返回。没有输入、保存或删除真实部门。真实截图仅留本地 `build/`；以下预览为隔离合成数据。

[详情示例](departments-detail-blue-20261204.png) · [更多菜单示例](departments-detail-blue-menu-20261204.png)

本轮按移动端通讯录方式重新组织部门管理。首页不再展开整棵树：企业只有一个根部门时，显示总部入口与直属部门；多个根部门则显示根部门列表。点击整行进入部门详情，在详情中查看下一级，列表不会因层级增加而被缩进挤窄。

普通字号行高约 72dp，只展示部门名称、负责人和直属人数；状态、在招岗位数、子部门数与管理动作集中在详情。大字号允许自然增高。三项企业统计压缩为一条横向栏，列表按需构建，底部保留 FAB 与安全区空间。

## 交互

- 右下角 FAB 新增一级部门；详情的 FAB 新增当前部门的子部门，自动预选上级。
- 新建与编辑使用底部抽屉，保留名称校验、取消关闭、保存中防重复、失败保留输入，以及横屏/软键盘下的滚动与底部确认按钮。
- 搜索覆盖已完整加载的企业部门，可按部门名与负责人匹配。筛选改为与招聘团队一致的独立全屏分栏页：左侧“搜索范围 / 部门状态”，右侧单选选项，底部“清除 / 确定”；关闭或返回取消草稿，确定后应用，清除恢复默认条件。搜索结果直接显示深层部门及其所属路径，点击可进入详情；无需展开祖先才能查找。
- 目录与详情共用数据控制器，新增、编辑、删除成功后刷新各层页面；返回保留目录关键词与筛选条件。写入成功但刷新失败时，独立显示刷新失败及重试，不把已成功的写入误报为保存失败。
- 删除仅在详情触发，再由底部抽屉二次确认；明确说明成员不会自动转移或被删除，必须先调整成员归属并处理子部门。已知仍有直属成员或子部门时确认按钮禁用；空部门提交仍由后端最终校验，失败保留抽屉与提示。真实数据验收不执行删除、改名或新增。

## 业务边界

继续使用 `/system/enterprise/settings/depts` 原有查询和增删改接口，没有更改后端、数据库、状态值或统计口径，也没有新增成员转移接口。

负责人仍为可选姓名字符串。现有后端新增固定默认启用，UI 对应展示启用；编辑可选择启用/停用。现后端编辑不更新上级，因此编辑抽屉将上级设为只读，新增可以选择上级。统计和每行人数使用接口真实值，不累加后代重复计算。

## 代码

- `lib/features/enterprise/profile/enterprise_management_page.dart`：原入口委托新部门页面，成员/模板入口保留。
- `lib/features/enterprise/profile/department_management_page.dart`：目录、搜索筛选、首页 FAB。
- `lib/features/enterprise/profile/department_detail_page.dart`：逐级详情、路径、下级列表及管理入口。
- `lib/features/enterprise/profile/data/department_data_source.dart`：原 API 适配和共享刷新控制器，可在测试中注入隔离数据。
- `lib/features/enterprise/profile/widgets/department_directory_layout.dart`：页面背景、列表、安全区、重试提示和打开表单的共享方法。
- `lib/features/enterprise/profile/widgets/department_tree.dart`：层级投影、路径/搜索与紧凑统计、图文空状态；原树形文件保留作为内部工具，不再全树铺开。
- `lib/features/enterprise/profile/widgets/department_tree_tile.dart`：无编辑/删除按钮的整行入口。
- `lib/features/enterprise/profile/widgets/department_form_dialog.dart`：改为 `DepartmentFormSheet` 底部表单。
- `lib/features/enterprise/profile/widgets/department_sheets.dart`：全屏部门筛选页和删除确认抽屉。
- `test/department_management_test.dart` 与 `test/support/department_fixture.dart`：隔离接口、导航、查询、保存、删除及布局回归。

## 验证与预览

23 项部门业务/布局、25 项既有个人中心回归及 1 项中文渲染，共 49 项通过。覆盖逐级进入/返回、跨层搜索和路径、负责人/状态组合筛选、取消/清除、焦点释放、全屏筛选页小屏大字号、FAB 与表单字段、保存失败和防重复、删除确认/取消/阻断/服务端拒绝、写入成功后刷新失败，以及 320dp/双倍字号/横屏/键盘。静态检查无 error/warning，共用页面其他代码仍保留 4 项既有 info；格式和差异空白检查通过。

正式入口 Debug 已离线构建并安装 `emulator-5554`。当前已登录会话中确认真实总部与直属部门、研发部详情及下级组、预选上级的新建抽屉、编辑字段回填、停用筛选的真实空状态与清除恢复。未在真实部门表单中输入或保存修改，未提交删除；设备截图仅留本地 `build/`。默认搜索范围与全部状态已恢复。

以下为通过正式页面组件渲染的隔离合成预览，不代表真实接口数据：

- [目录](departments-directory-20261204.png)
- [详情](departments-detail-blue-20261204.png)
- [新建抽屉](departments-drawer-20261204.png)
- [筛选](departments-filters-20261204.png)
- [删除确认](departments-delete-20261204.png)
- [空状态](departments-directory-empty-20261204.png)

运行：在 `e-app` 执行 `flutter run -t lib/main.dart`，沿用项目现有接口配置，登录后进入「我的 → 部门管理」。离线 Android 构建在 `e-app/android` 执行 `./gradlew.bat --offline assembleDebug '-Ptarget=lib/main.dart'`。
