# Project Memory

## E-App 岗位浏览量（2026-11-30）

- 求职者打开岗位详情即上报 `POST /app/jobs/{positionId}/view`，服务端仅记录 `biz_4` 求职者角色，按岗位+用户唯一键去重；重复浏览不增加。
- 企业端岗位详情展示「看过」数量，数据来自 `t_pos_view` 统计；求职者共享岗位详情页同样上报，失败不影响查看与投递。
- 迁移脚本 `backend/doc/migration_job_view_20261130.sql`、回滚脚本 `backend/doc/rollback_job_view_20261130.sql` 已生成，未由 Agent 执行；部署前必须先迁移。
- 已验证：后端编译与 `AppJobControllerTest` 通过；c-app、e-app 定向静态检查与相关测试通过。

## E-App 设置页子页化（2026-11-30）

- 设置首页改为微信式纵向菜单：`账号与安全中心`、`通知与提醒`、`隐私保护`、`通用设置`、`消息设置`、`关于智能面试官`均通过 `Navigator.push` 打开独立页面，不再使用页签或修改类弹窗；`无障碍使用`、`个人信息清单`、`第三方共享清单`已按用户要求删除。
- 新增 `e-app/lib/features/enterprise/profile/settings/settings_pages.dart`：`AccountSecurityPage` 仅保留修改密码、登录过的设备、绑定微信、登录验证四项，后三项进入占位页；另含 `ChangePasswordPage`、`PreferencesSettingsPage`、`AboutSettingsPage`、`PlaceholderSettingsPage`。
- 修改密码由 `ProfilePasswordDialog` 改为独立 `ChangePasswordPage`，沿用原字段 key（`profile-password-old/new/confirm`、`profile-password-save`）；手机号与邮箱编辑只保留在个人资料页，不再从账号与安全进入。
- `account_settings_page.dart` 不再加载偏好或渲染页签，只承载菜单与退出登录；偏好由通知/通用设置子页各自读取与保存。
- 「我的」名片不再显示“职位 · 部门”和角色标签，仅保留头像、姓名、个人资料与箭头；职务、部门、角色仍在个人资料只读分组中展示。「企业管理」标题下说明文案已删除。
- 「企业信息」编辑态移除底部取消/保存按钮，改为右上角「完成」保存；返回箭头即取消编辑并回到查看态，未保存修改丢弃。编辑字段改为微信式白底无边框行，标签在左上、字数限制在右上同框内显示，输入即更新计数。
- `通知与提醒`子页为无边框纯列表：无「通知设置」标题/说明、无恢复与保存按钮，开关切换即写入；写入失败回滚开关并提示「保存失败，请重试」。
- `通用设置`子页同步改为微信式无卡片纯行列表：仅保留偏好面试时长、日历同步偏好、通知频率偏好、语言、时区五项，显示当前值+右箭头，无标题/说明/底部按钮；改动即保存，失败回滚并提示。偏好面试时长由下拉改为独立输入页（5–240 分钟，key：`profile-pref-duration`、`profile-duration-input`、`profile-duration-done`），页面按微信「设置名字」样式：浅灰底、无边框白色输入行、右上角「完成」文字按钮，取消底部大按钮；非法/空值时「完成」置灰且不显示错误文案，输入 5–240 后恢复可点；日历/频率进入选择页（`profile-pref-calendar`、`profile-pref-frequency`、`profile-pref-option-*`）。
- 已验证：`flutter analyze` 对本轮文件无 error/warning；`profile_page_test.dart` 25 项全过（已按新页面导航、时长输入与即时保存更新）；Debug APK 构建、安装到 `emulator-5554`，实机确认设置菜单、账号与安全四项、修改密码、通知与提醒、通用设置行列表、时长输入 60 分钟并重进保持、日历改「仅导入日程」即时生效及返回链路。
- 全量 `flutter test` 仍有 52 项历史失败（聊天回执、人才库、CA 资源等），与本轮设置页改动无关；本轮以定向测试与实机验收为准。

## E-App 一对一语音/视频通话交付（2026-11-27）

- 本轮仅为 E-App 聊天补齐独立的一对一语音/视频通话，与岗位、面试场次、招聘流程完全解耦；复用 LiveKit 媒体能力，不复用 `ConferenceRoomPage` 的面试场次逻辑。
- 后端新增 `t_im_call`、`/system/im/calls` REST 接口和通用 `issueCallToken`；通话房间 `CALL-{timestamp}-{callerId}-{calleeId}`，双方 identity 为 `u{userId}`，均可发布音视频。
- E-App 聊天附件面板与标题栏均可发起视频/语音通话；全应用顶部 `IncomingCallHost` 来电横幅支持接听/拒绝；接通页视频显示远端全屏与本地小窗，语音显示头像和时长。
- 通话结束写一条 `type=6` 的 IM 记录，内容用 `kind=im_call` 与既有岗位卡片类 type=6 隔离；聊天页展示通话记录卡片，视频与语音均记录时长。
- 忙线由后端统一判定：主叫忙返回“您正在通话中”，被叫忙返回“该用户正在忙线”；忙线不产生 active 通话，但仍写聊天记录。同一用户同一时间只允许一个 active/ringing 通话。
- 迁移脚本 `backend/doc/migration_im_call_20261127.sql` 已在联调库执行；回滚脚本 `backend/doc/rollback_im_call_20261127.sql` 已生成但未执行。必须先迁移再部署新后端。
- 已验证：后端编译通过；本地后端 + LiveKit + 模拟器双端/浏览器联调通过，覆盖发起、来电横幅、接听、拒绝、视频远端画面、语音/视频时长、挂断记录、忙线记录；`flutter analyze` 无问题，`chat_composer_test.dart`、`message_data_source_test.dart`、`conference_room_page_test.dart` 通过，Debug APK 已构建。
- 联调测试通话与消息记录已清理；生产 `https://192.168.100.3:1269/prod-api` 仍为旧后端且服务器部署端口不可达，尚未部署新后端，生产 App 验证不能以本地联调替代。

## 最近增量分功能交付（2026-11-24）

- 用户指定缩写 `MZR`；固定采用 `feature/* -> dev -> main`。远端已有 dev/main，本轮各 feature 均从同步后的 `origin/dev` 创建，保留原始脏工作区，使用独立 worktree。
- 本轮将“最近开发的都上传”按完整功能拆分：消息与聊天 `feature/capp-message-experience-MZR`、面试体验 `feature/capp-interview-experience-MZR`、投递简历关联 `feature/capp-application-resume-link-MZR`、记忆设置 `feature/capp-memory-settings-MZR`；知识库存储兼容修复 `feature/capp-knowledge-storage-compatibility-MZR`；规范更新在 `feature/governance-recent-delivery-MZR`。
- 每个可独立理解、验证和回滚的子功能分别 Conventional Commit，每个完整功能统一一个 PR 到 dev。详细范围、提交顺序、验证、配置与回滚见 [最近增量交付规范](c-app/提交与发布规范.md#最近增量分功能交付2026-11-24)。
- 已合入的 RAG、游客登录、RustFS、旧版面试实现不重复提交。逐项保留最新 dev 的企业独立简历快照、游客搜索、资源地址校验和面试报告失败处理，不用旧文件覆盖新实现。
- 排除历史 SQL 删除、本机启动脚本/配置/证书、模拟岗位与业务数据、凭据、日志、APK、缓存和其他端。此次不部署、不批量改业务记录、不清理原目录。
- 授权覆盖创建、提交、推送这些 feature 及各自 PR；不包含代替人工 Review 合并、直接推送 dev/main、推进 main、打标签或生产发布。自动检查与设备/跨端验收分别记录，未完成验收保持 Draft。


## E-App 多面试官与多人会议交付（2026-11-23）

- 本轮功能为「邀请面试多选面试官 + 多人视频会议」，范围仅 `backend/` 与 `e-app/`；不修改 `c-app`、企业 PC 等其他端。继续使用现有功能分支 `feature/eapp-core-services-zx`，按 `feature/* -> dev -> main` 流转。
- 邀约阶段按预约保存完整名单到 `t_sch_appointment_interviewer`，保留 `apt_interviewer_id` 作为主面试官；冲突校验、日历占用、改期、系统消息和邮件均覆盖全部面试官。旧单面试官预约通过主面试官字段回退兼容。
- 从已有预约开始面试时，以预约名单为权威来源；场次写入完整面试官关联，人数大于 1 时自动采用多面试官模式，并向发起人以外的面试官发送带 `/conference-join?token=` 的聊天入口卡片。聊天入口必须按 token 进入指定场次，不得使用可能命中其他候选人的 `/session/current`。
- 多人会议人数大于 2 时，首页保留候选人主画面与当前登录面试官小窗；横向进入全员宫格，点击任意参会人切换主画面。人数不大于 2 时保持原双人界面。
- 迁移脚本 `backend/doc/migration_multi_interviewer_20261125.sql`、回滚脚本 `backend/doc/rollback_multi_interviewer_20261125.sql` 已生成但未由 Agent 执行；必须先迁移再部署新后端，否则预约名单相关查询会因表不存在失败。
- 已验证：后端 `InterviewScheduleServiceImplTest` 29 项通过，`ruoyi-admin` 编译通过；E-App 定向测试通过，`flutter analyze` 无 error，Debug APK 已构建并安装到模拟器。尚未完成真实“2 位 HR + 1 位候选人”联调；远端旧后端、数据库新表和部署结果必须单独记录，不能以本地测试替代。
- 工作区仍有企业 AI 记忆/RAG、考试、筛选等其他未提交增量，不得夹带入本功能提交或 PR；不提交构建产物、真实数据、凭据和本地配置。

## RAG 与游客登录联合交付（2026-11-10）

- 用户指定功能为「RAG 和游客登录」，姓名缩写 `MZR`；两个功能共用 `feature/capp-rag-guest-login-MZR`，从最新 `origin/dev` 创建，每个子功能单独 Conventional Commit，完整功能统一一个 PR 到 dev。
- 交付范围仅 backend/、c-app/ 的本轮相关代码、测试、迁移、文档及本段项目 memory；排除长期记忆管理界面、面试增量、其他端、历史 SQL 删除、私有配置、真实数据、日志和构建产物。
- 详细范围、子功能划分、接口、验证、发布与回滚见 [RAG 与游客登录交付规范](c-app/RAG与游客登录交付.md)，实现见 [个人知识库 RAG](backend/doc/capp_knowledge_rag.md)。
- 使用同一功能分支的独立 worktree 保留原工作区全部修改；只迁移相关增量，逐项保留最新 dev 的无关实现，不用旧目录整体覆盖。
- 知识库默认关闭，迁移及依赖就绪后显式启用；游客只访问必要公开 GET，私人功能强制鉴权，会话变化后更新首页与面试日程凭据。
- 授权包含创建、提交、推送该 feature 分支及统一创建到 dev 的 PR；不包含代替人工 Review 合并、直接推送 dev/main、推进 main、打标签、生产发布或生产数据迁移。验收门禁未完成时保持 Draft，分别记录交付分支验证与历史开发环境结果。


## 接入 RustFS 交付（2026-11-02）

- 本轮完整功能为「接入 RustFS」，姓名缩写由用户指定为 `MZR`；从交付时最新 `origin/dev` 创建 `feature/storage-rustfs-MZR`，统一按 `feature/* -> dev -> main` 单向流转。
- 范围包括 `backend/`、用户 PC `user-PC/`、企业 PC `enterprise_pc/RuoYi-Vue3/`、求职者 App `c-app/`、企业 App `e-app/` 的图片、简历 PDF、简历附件、聊天图片与附件存储适配，以及必要测试、部署模板、文档和本项目 memory。
- 详细子功能、接口影响、配置、冲突处理、验证、发布和回滚要求见 [提交与发布规范的 RustFS 章节](c-app/提交与发布规范.md#接入-rustfs-交付2026-11-02)，实现与容器部署说明见 [四端文件存储](backend/doc/capp_file_storage.md)。
- 用户明确要求每个可独立理解、验证和回滚的子功能单独 Conventional Commit，完整功能统一一个 PR 到 `dev`；不将原工作区的面试、长期记忆、SQL 删除或其他无关增量夹带入此 PR。
- 用户明确指定冲突以本轮 RustFS 实现为准：存储选择、对象键与引用、上传读取链路、四端资源地址适配采用 RustFS 方案，同时保留最新 dev 中不相关的新接口、字段、权限和业务行为；逐项合并，不盲目覆盖整个后端文件，不恢复本地旧版本。
- 使用独立交付 worktree，保留原始开发和正在运行的工作区。允许创建、提交、推送本功能 feature 分支并创建统一 PR；不包含代替人工 Review 合并、直接推送 dev/main、推进 dev 到 main、生产发布或创建版本标签。
- RustFS 容器与宿主机 JAR 使用映射后的 S3 API 地址；后端和 RustFS 同 Docker 网络时使用容器服务名。桶保持私有，凭据仅在后端注入；不提交真实配置、文件、聊天数据、备份、日志、APK、依赖或运行时状态。
- 本地共享后端已完成真实 RustFS 上传读取验收与 5 个既有文件迁移；该结果与交付分支自动验证分别记录，不代表服务器或四端全部设备验收完成。E-App 当前要求 Dart `^3.13.0`，本机已安装版本为 `3.12.2`；版本限制及未完成验收必须如实写入 PR，未完成门禁时保持 Draft。
- `dev -> main` 必须另行经过完整项目构建、测试、数据库与配置迁移、核心流程、CI 和人工验收，确认可运行后才可通过发布 PR 推进。本轮不自动执行生产数据迁移或删除本地备份。

## C-APP 面试交付（2026-10-30）

- 本轮完整功能为「c-app 面试」，姓名缩写由用户指定为 `MZR`；从最新 `origin/dev` 创建 `feature/capp-interview-MZR`，采用 `feature/* -> dev -> main` 单向模型。
- 用户明确限定本次只提交面试相关代码；AI 长期记忆管理 API 与面板等独立功能留在原工作区，不夹带入面试 PR。
- 交付范围包括面试邀请卡片、日程入口、设备检测与录制同意、候选人等候与会议状态、LiveKit 音视频、字幕与作答、与 E-App 对齐的会议 UI，以及必要平台配置、已有测试源码和文档。
- 按 [提交与发布规范](c-app/提交与发布规范.md) 的「C-APP 面试交付」逐子功能提交 Conventional Commits，完整功能统一一个 PR 到 `dev`；不直接推送或合并 `dev`，不推进 `main` 或创建发布标签。
- 使用最新 dev 的独立 worktree，仅迁移原工作区相对 HEAD 的面试增量，保留原工作区、dev 新后端实现及其他端代码。Backend 无新增业务源码时不重复提交，不纳入原工作区已有 SQL 删除。
- 用户此前已要求后续不再测试，本轮只整理、检查交付差异并提交；不重跑格式化、静态分析、业务测试或构建。历史验证单独标注，不能作为本轮交付分支验证；PR 保持 Draft，待 CI、人工 Review 与必要设备验收。
- 面试邀请只提取合法 room token，不向消息链接主机发送登录凭据；会议私有 CA 仅在显式开关启用时匹配指定 API 同源或同主机 `8444/livekit` 网关，保留 TLS 校验。
- 禁止纳入本机配置、凭据、真实会话数据、日志、模型缓存、APK 与 Flutter 工具状态。实现与验收边界见 [视频面试与邀请卡片](c-app/视频面试与邀请卡片.md)。

## 长期记忆增量交付（2026-10-27）

- 本轮分支为 `feature/capp-long-term-memory-MZR`，从最新 `origin/dev` 创建；主功能为长期记忆，姓名缩写由用户明确指定为 `MZR`。
- 用户随后明确要求「全部当一个提交，写主要功能，长期记忆」，因此本轮将长期记忆、必要的服务器适配、简历选择投递及撤回投递增量汇总为一个 Conventional Commit；此例外不改变后续任务默认的子功能原子提交规则。
- 具体范围、验证、发布门禁与回滚见 [提交与发布规范](c-app/提交与发布规范.md) 的「长期记忆增量交付」，部署要求见 [个人长期记忆与 Qdrant](backend/doc/capp_ai_long_term_memory_qdrant.md)。
- 使用独立 worktree 整理，保留原工作区及最新 dev 的 PDF、消息、岗位和其他端实现；不以本地旧文件整体覆盖远端代码。
- 仅提交 `backend/`、`c-app/` 与必要的项目 memory。排除本机账号和业务数据、测试岗位数据、已有 SQL 删除、私有配置、模型缓存、日志、产物及其他端修改。
- 授权包括创建、提交、推送 feature 分支和统一创建到 dev 的 PR；不包含合并 PR、直接推送 dev/main、创建发布标签或推进 dev 到 main。未完成服务器环境验收时保持 Draft，并明确验证边界。

本文件是仓库级长期协作记忆。开发、提交、推送或创建 PR 前必须阅读并遵守：

- `docs/spec/development.md`
- `docs/spec/git.md`
- `docs/spec/coding-style.md`
- `c-app/提交与发布规范.md`

## 版本控制模型

- 固定流转方向：`feature/* -> dev -> main`，禁止跳级、反向合并或直接在 `dev`、`main` 开发。
- 功能分支必须从最新 `origin/dev` 创建；若远端没有 `dev`，先从最新 `origin/main` 创建并推送 `dev`。
- 功能分支命名：`feature/<模块名>-<功能名>-<姓名缩写>`；模块名和功能名使用小写英文、数字与连字符，姓名缩写保留大写；当前开发者缩写为 `MZR`。
- 一个 feature 分支只承载一个完整功能。一个可独立理解、验证和回滚的子功能对应一个 commit；完整功能完成后统一创建一个 `feature/* -> dev` PR。
- `dev -> main` 只能通过 PR，并且候选提交必须是经过完整构建、测试和核心流程验收的可运行版本。
- 禁止直接推送或强制推送 `dev`、`main`，禁止重写共享分支历史。

## Commit 规范

- 使用 Conventional Commits：`<type>(<scope>): <中文摘要>`。
- `type` 允许：`feat`、`fix`、`refactor`、`test`、`docs`、`chore`、`build`、`ci`、`perf`、`revert`。
- `scope` 使用稳定模块名，例如 `capp`、`auth`、`job`、`resume`、`message`、`profile`、`support`、`backend`、`git`。
- 摘要使用祈使语气，说明结果而非过程，不加句号；需要时在正文写明原因、兼容性影响和验证结果。
- 禁止使用 `update`、`changes`、`fix bug` 等无法独立理解的描述，禁止把无关修改混入同一 commit。
- 破坏性变更使用 `!` 并在正文增加 `BREAKING CHANGE:`；关联事项使用 `Refs:` 或 `Closes:`。

## PR 与发布门禁

- `feature/* -> dev` PR 必须说明目标、改动范围、接口或数据结构影响、验证命令、人工验证结果、风险和回滚方式。
- 创建 PR 前同步最新 `origin/dev`，解决冲突并重新执行受影响模块的验证。
- Backend 至少通过相关 Maven 编译/测试；Flutter 至少通过格式检查、`flutter analyze`、`flutter test`，涉及构建或平台能力时补充 Debug 构建和目标设备验证。
- `dev -> main` 必须同时满足：所有计划内功能已合入、CI 通过、数据库迁移可执行且可回滚、无明文凭据、Backend 与客户端可从干净环境构建、核心业务链路验收通过。
- `main` 合并后再创建版本标签；标签采用语义化版本 `vMAJOR.MINOR.PATCH`。
- 默认保留原子提交并使用 Rebase merge；仅当分支只有一个有效提交或维护者明确要求时 Squash。
- AI Agent 可以准备和推送 feature 分支，但未经明确授权不代替人工 Review 合并 PR，也不自行推进 `dev -> main`。

## 工作区与安全

- 开始前检查分支、远端和工作区，保留用户已有修改；只暂存当前子功能的文件。
- 提交前检查 `git diff`、`git diff --cached` 和待提交文件清单，确认没有夹带日志、构建产物或无关内容。
- 禁止提交或输出密码、Token、私钥、数据库凭据、真实个人数据及本地专用配置。
- 已进入共享分支的错误使用 `git revert` 或 Revert PR 回滚；不得用破坏性命令清理不明确的修改。
- 每个模块完成后必须逐一验证接口通断、字段对齐和数据正确性，不得等到整体打包后才排查模块问题。
- Backend 只允许新增或修改当前负责模块的代码，不得修改无关模块的现有实现。
- Backend 和 `c-app` 的业务、接口、安全与验证要求同时受根目录 `process.md` 约束，但 `process.md` 作为本地开发依据不纳入版本控制。

## 简历上传解析功能

- 本功能分支：`feature/capp-resume-upload-parse-MZR`，从最新 `origin/dev` 创建，完成后统一 PR 到 `dev`。
- 提交范围为 `backend/`、`c-app/` 的简历上传、PDF 解析、AI 字段编排、原文件保存及其必要依赖、测试和文档；包含本 memory 与必要的源码忽略规则修复。
- 子功能拆分、验证与回滚要求见 `c-app/提交与发布规范.md`；实现说明见 `c-app/简历上传解析与编排原理.md`。
- Flutter 的 `lib/features/*/data/*.dart` 是接口源码，必须纳入版本控制，不能被运行时 `data/` 忽略规则排除。

## 求职者端完善交付（2026-10-16）

- 当前交付分支为 `feature/capp-improve-MZR`，功能名 `improve` 对应用户指定的「完善」，从交付时最新 `origin/dev` 创建。
- 完整功能为完善求职者端岗位发现与求职管理闭环：AI 推荐、岗位组合筛选、投递跟踪与面试日历、企业主页与收藏提醒、岗位收藏，以及必要的登录失效处理、个人中心入口和私有配置模板。
- 本次仅上传 `backend/`、`c-app/` 及必要的 `.gitignore`、本文件；不纳入 `e-app/` 等其他端的本地修改，不提交 `process.md`、本机启动说明、私有配置、缓存或构建产物。
- 按 [C-APP 与 Backend 提交及发布规范](c-app/提交与发布规范.md) 的「求职者端完善交付」拆分原子提交，完整功能统一一个 PR 到 `dev`。必要人工验收未完成时保持 Draft，明确已有验证和未验收边界。
- 使用从最新 dev 创建的独立 worktree 整理交付，保留原工作区全部修改。PR 仅包含当前工作区相对其原 HEAD 的相关增量，不用旧目录整体覆盖最新 dev。
- 本次授权包括创建、提交、推送 feature 分支并创建 PR；不包含合并 PR、直接推送 dev/main 或推进 dev 到 main。

## 求职者端 AI Agent 交付（2026-10-22）

- 功能分支为 `feature/capp-agent-MZR`，从最新 `origin/dev` 创建，完整功能统一 PR 到 `dev`。
- 范围包括服务端 AI 对话编排与受控工具、SSE 任务恢复、会话历史与记忆、投递/简历上下文校验，以及 C-APP 对话入口、选择面板和错误恢复。
- 仅纳入 `backend/`、`c-app/` 中 Agent 必需代码、迁移、回滚、测试、说明与项目 memory；不纳入 `e-app/`、本地 AI 配置、启动说明、密钥、真实简历或聊天数据。
- 子功能拆分、接口契约、迁移顺序及验证要求见 [C-APP 与 Backend 提交及发布规范](c-app/提交与发布规范.md) 的「求职者端 AI Agent 交付」。实现和部署边界见 `backend/doc/capp_ai_agent.md`。
- 功能 PR 仅推进至 `feature/* -> dev`。未经人工 Review 不合并 PR，不直接推送 `dev`/`main`，不执行生产发布。

## Backend 与 C-APP 增量交付（2026-10-23）

- 交付分支为 `feature/capp-job-assistant-delivery-MZR`，从最新 `origin/dev` 创建；姓名缩写由用户指定为 `MZR`。
- 执行 [C-APP 与 Backend 提交及发布规范](c-app/提交与发布规范.md) 的「Backend 与 C-APP 增量交付（2026-10-23）」：用户随后明确要求本轮一起提交，因此本轮汇总为一个 Conventional Commit，统一一个 PR 到 dev；其他任务仍沿用默认原子提交规则。
- 已核对的本地新增业务源码均已在 dev；保留 dev 较新的岗位接口、AI 控制器和企业岗位发布实现，仅提交尚未入库的说明与安全忽略规则，不重复提交或回退远端代码。
- 在独立 worktree 中整理，保留原工作区全部修改。排除其他端修改、已有 SQL 删除、本地账号与业务数据导出、私有配置、启动命令、凭据和产物。
- 本轮授权包括创建、提交、推送 feature 分支及创建 PR，不包含代替人工 Review 合并或推进 dev 到 main。只有完整可运行项目通过发布门禁后，才能另行通过 dev 到 main 的 PR 发布。
- 仅文档与忽略规则差异执行文档契约、链接、敏感信息和 diff 检查；历史测试结果不能作为当前全部业务验收通过的证据。
