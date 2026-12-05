# 企业端搜索框取消焦点

## 行为

- 手机触摸点击搜索框之外的位置时，显式释放当前输入节点的焦点。只收起输入状态，保留关键词，不触发搜索或清空条件。
- 首页搜索按钮、键盘提交搜索及切换底部 Tab 前释放焦点，避免结果页返回或再次进入原 Tab 时恢复搜索焦点。
- 人才库、知识库、笔试和岗位分享中的独立搜索按钮同样先释放焦点，再执行原查询。
- 使用 Flutter 原生 `TextField.onTapOutside`，不拦截其他控件的点击事件；框内编辑、清除文字和重新点击聚焦沿用原行为。

## 覆盖范围

首页搜索栏、首页搜索页、岗位页（沿用已存在的焦点处理）、人才库、感兴趣人才、岗位候选人、笔试候选人、部门/城市选择弹层、面试官选择弹层、聊天岗位分享、通知模板、通知日志、知识库检索、笔试题目和试卷检索。

主要修改位于上述页面的搜索 `TextField`，以及 `enterprise_shell.dart` 的 Tab 切换方法、首页和部分独立搜索按钮的提交方法。没有全局更改普通表单或聊天输入框的外部点击行为，没有修改接口、模型、后端或数据库。

## 实现说明

使用 `FocusManager.instance.primaryFocus?.unfocus()` 释放实际输入节点。导航前仅对上层 `FocusScope` 调用取消焦点，可能仍保留输入节点在当前路由中的焦点历史；本轮回归覆盖了这个返回恢复场景。

## 验证

77 项定向验证通过，包含 `test/search_focus_test.dart` 的 7 项焦点回归：首页手机触摸外部、按钮/键盘搜索后返回、Tab 切换返回、岗位搜索、人才库搜索、部门弹层选择。验证保留文字、不额外查询、外部按钮仍执行以及重新点击仍可聚焦；另回归首页、岗位、导航和发布页原有功能。

相关 15 个文件静态检查通过，首页/导航和新增回归文件的格式检查通过；原有其他页面仅改焦点相关行。正式入口 Debug 离线构建并安装 `emulator-5554`。真实登录会话中通过 Android UI 层级确认：首页搜索聚焦时输入节点 `focused=true`，触摸「今日概览」后为 `false`；再次聚焦后切至岗位再返回首页，仍为 `false`。设备检查没有提交搜索、发送消息或写入业务数据。

```text
cd e-app
flutter test --no-pub test/search_focus_test.dart test/enterprise_home_page_test.dart test/jobs_page_test.dart test/enterprise_shell_test.dart test/job_publish_page_test.dart
```
