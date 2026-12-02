# 项目协作记忆

开发、提交、推送或创建 PR 前阅读 docs/spec/development.md、docs/spec/git.md、docs/spec/coding-style.md、c-app/提交与发布规范.md；Backend 与 C-App 业务开发同时遵守本地 process.md（保持忽略，不提交）。

## 修改 UI 交付（2026-12-01）

- 用户指定完整功能“修改 UI”、姓名缩写 MZR。遵循 feature/* -> dev -> main，分支 feature/capp-ui-refresh-MZR 从交付时最新 origin/dev 创建。
- 详细范围、子功能提交、验证与回滚见 [UI 修改提交与交付](c-app/UI修改提交与交付.md)。一个可独立理解、验证和回滚的子功能一个 Conventional Commit；完整功能统一一个 PR 到 dev。
- 使用独立 worktree 保留原开发目录的所有已有修改；只迁移 C-App UI 及必要交互、组件、测试与文档，不上传 Backend、其他端、历史 SQL 删除、process.md、本机配置、凭据、业务数据、日志、APK 或私有证书。
- 保留最新 dev 的资源地址校验、游客检索、会话安全、会议流程与其他无关更新，不用旧源码整目录覆盖。
- 交付涵盖首页/底部导航、岗位卡片/收藏/检索/AI推荐、登录返回、个人中心/设置、简历、职位详情、信息列表/消息历史、笔试邀请与原生笔试介绍/答题页面。
- APK 从同一完整交付分支构建，记录源码提交、构建参数与 SHA-256；私有服务器地址和公钥证书只作本地构建输入，证书信任限于配置后端，不放宽 TLS 校验。
- 授权包括创建、提交、推送该 feature、创建到 dev 的 PR 及打包 APK；不包括人工 Review 合并、直接推送 dev/main、推进 main、生产部署、修改服务器或真实考试记录。
- 未完成设备/业务验收时保持 Draft。dev -> main 必须另行完成全项目构建、测试、配置/数据迁移与回滚、核心流程、CI 和人工验收，得到完整可运行版本后才提交发布 PR。
