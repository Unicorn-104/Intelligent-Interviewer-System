# 企业端登录页视觉素材

- 素材：`assets/images/login-recruitment-hero.png`，透明背景招聘资料与玻璃办公楼插画。
- 生成方式：内置 imagegen 工具，`transparent_background: true`；参考用户提供的蓝白企业登录页风格，生成独立装饰素材。
- 消费组件：`lib/features/enterprise/login/enterprise_login_visuals.dart`。品牌标记、环境光和底部波纹由 Flutter 绘制；插画不包含表单或文案。
- 正式入口：`lib/main.dart`；登录及图形验证码继续请求现有接口。
- 页面预览：`docs/login-redesign-preview-20261203.png`，使用隔离示例验证码，未调用真实登录或写入业务数据。

## 代码变更

- `lib/features/enterprise/login_page.dart`：接入新页面布局、表单卡片、渐变按钮，调整输入框和模式切换样式；保留原认证和验证码流程。
- `lib/features/enterprise/login/enterprise_login_visuals.dart`：独立承载背景、品牌标记、招聘插画、表单容器和登录按钮，适配小屏、大字号和键盘滚动。
- `lib/theme/app_theme.dart`：补充登录页颜色，不改其他页面的既有颜色。
- `pubspec.yaml`：注册插画资源；`test/enterprise_login_page_test.dart`：验证码图片断言限定在验证码控件内，避免将装饰插画计入。

## 最终生成提示词

```text
Use case: stylized-concept. Asset type: transparent decorative hero illustration for an existing Chinese enterprise recruiting mobile app login screen. Create one polished, airy, light 3D glass illustration: a translucent white and icy blue candidate résumé ID card floating in front of a small cluster of elegant blue glass office towers, with a glossy blue rounded-square checkmark badge at the lower-left of the card and one delicate white orbital ribbon sweeping around it. Composition: isolated object cluster, landscape 4:3 ratio, front three-quarter view, towers highest at upper right, résumé card in foreground center-right. Soft bright studio lighting, very subtle contact shadows, frosted glass and smooth blue material. Palette restrained ice blue, pale sky blue, vivid blue #2878F0 in small accents, white. Main silhouette should remain clean at 200px width; minimize tiny detail. True transparent alpha background, all edges fade naturally through glass and soft shadow, no opaque rectangular background. No words, letters, numbers, logos, watermarks, UI controls, people, human faces or app screen. The resume card may show an abstract person silhouette portrait and a few unlettered blue lines. Premium modern enterprise SaaS feel, not toy-like. Leave a small transparent margin around every edge.
```
