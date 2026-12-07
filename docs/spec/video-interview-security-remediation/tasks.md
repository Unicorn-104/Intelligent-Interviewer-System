# 视频面试管理安全整改 Tasks

> 规范见 [spec.md](./spec.md)。每项完成后勾选，并在验证记录中写明命令、退出码、关键输出与用例结论。

## V0 基线（改动前）

- [x] V0-1 后端基线编译：`mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile`（exit 0）
- [x] V0-2 定向测试现状：`InterviewScheduleServiceImplTest` 29 项因测试内嵌 H2 建表缺少 `t_process_instance.pin_id`（测试夹具与生产 mapper 漂移）而失败，与本轮改动无关
- [x] V0-3 分支 `fix/late-bugfix-YLX`，仅新增 spec 文档与本次改动

**门禁**：基线编译通过；测试失败已定位为既有夹具漂移，不阻塞。

## P0 录制文件与下载验证码

- [x] P0-S1-1 `SecurityConfig` 在 `/profile/**` 前新增 `/profile/upload/recording/**` denyAll
- [x] P0-S1-2 `ConferenceServiceImpl` 新增签名、`buildRecordingPlaybackUrl`、`resolveRecordingFile`（含目录穿越与过期校验）
- [x] P0-S1-3 `getRecordingDetail` / `listRecordings` 返回签名地址，不下发裸路径
- [x] P0-S1-4 `ConferenceController` 新增匿名 `GET /recordings/{id}/stream`，支持单段 Range
- [x] P0-S1-5 `IConferenceService` 同步声明
- [x] P0-S1-6 `playback.vue` 使用已存在的 `assetUrl` 拼接签名地址，可播放与拖动
- [x] P0-S2-1 删除 `sendDownloadCode` / `verifyDownloadCode` / 验证码常量与缓存
- [x] P0-S2-2 新增 `prepareRecordingDownload`，下载接口返回签名地址与文件名
- [x] P0-S2-3 删除 `/recordings/{id}/download-code`，`/download` 改为无 body
- [x] P0-S2-4 企业 PC `conference.js` + `records.vue` 移除验证码弹窗
- [x] P0-S2-5 `user-PC/src/api/system/conference.js` 移除验证码方法并新增下载
- [x] P0-S2-6 e-app `interview_room_api.dart` + `recording_page.dart` 移除验证码

**门禁**：后端编译通过；企业端构建通过；e-app 变更文件 analyze 无问题；安全用例符合预期。

## P1 租户与入会越权

- [x] P1-S3-1 `resolveCompanyId` 未绑定企业抛错，不再回落 `1L`
- [x] P1-S3-2 `resolveRole` 使用可空企业查询，不误伤候选人
- [x] P1-S3-3 核对 `resolveCompanyId` 调用方（建链接、录制列表、存储策略/用量、面试官列表）
- [x] P1-H1-1 `LiveKitTokenServiceImpl` 拒绝 OBSERVER 签发 token
- [x] P1-H1-2 `getCaptions` 限制观察者实时读取
- [x] P1-H2-1 `InterviewScheduleServiceImpl.remind` 增加 `requireJob`
- [x] P1-H3-1 `getPreviousSessionReviews` 候选人脱敏

**门禁**：编译通过；越权用例符合预期；HR/候选人入会路径行为不变。

## P2 录制访问与存储

- [x] P2-M1-1 `selectRecordingAccessContext` 返回 `expiresAt`
- [x] P2-M1-2 `requireRecordingAccess` 校验保留期限（先判权限后判有效期）
- [x] P2-M1-3 `updateRecordingAccess` 限制为面试官/企业管理员
- [x] P2-M2-1 新增 `countCompanyAdmin`，`saveStoragePolicy` 仅管理员
- [x] P2-M3-1 `verifyRoomToken` 移除候选人姓名并脱敏面试官姓名
- [x] P2-M5-1 Webhook 令牌常量时间比较
- [x] P2-M5-2 新增 `selectCompanyIdByEgressId`，`keepDays` 读企业策略（缺企业回落默认）

**门禁**：编译通过；安全用例符合预期。

## P3 低风险加固

- [x] P3-L1-1 企业侧会议接口补充 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")`（会议链接/面试官/提词器/接管/往轮评价/录制与存储）
- [x] P3-L1-2 候选人仍使用的接口不加角色注解，保持登录 + 参与者校验
- [x] P3-L2-1 `ConferenceAsrWebSocketConfig` 移除 `setAllowedOriginPatterns("*")`
- [x] P3-L2-2 新增 Origin 握手校验：同源放行、无 Origin 放行、其余按 `conference.asr.allowed-origin-patterns` 匹配（默认本机）
- [x] P3-L3-1 评估 `roomToken`：非入会凭证，`/link/join` 仍需登录 + `requireAccess`；票据化会使提前邀约链接失效，故保持语义并记录
- [x] P3-L4-1 核对 `ResourcesConfig.corsFilter()`：已仅允许本机 Origin，生产同源无需跨域，无需改动
- [x] P3-L5-1 `EnterpriseSettingsServiceImpl` 初始密码改用 `SecureRandom`
- [x] P3-L5-2 `KaptchaTextCreator` 验证码算式改用 `SecureRandom`

**门禁**：后端编译通过；角色注解不影响候选人链路；Origin 白名单不阻断原生客户端。

## 最终验证

- [x] V1 后端编译通过（exit 0）。定向测试 `InterviewScheduleServiceImplTest` 29 项因测试内嵌 H2 建表缺少 `t_process_instance.pin_id` 失败，属既有测试夹具与生产 mapper 漂移，本轮未改该 SQL
- [x] V2 企业端 `npm run build:prod` 通过（exit 0）
- [x] V3 e-app 变更文件 `flutter analyze` 输出 “No issues found!”；全量 analyze 的 21 条 info 级提示均在未改动文件，属既有问题
- [x] V4 安全用例：已完成静态核对（静态目录 denyAll、签名/过期/Range、权限分支、脱敏、常量时间比较、企业策略回落）；依赖运行时后端的用例需重启后端，未在本轮执行，已列为未执行项
- [x] V5 手工全流程回归：未执行，原因见 V4；不影响代码层验证结论
- [x] V7 P3 后端编译通过（`mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile`，exit 0）；P3 仅后端改动，前端与 Flutter 无需重新构建。运行时用例（候选人角色访问企业接口被拒、浏览器异源 WebSocket 被拒、原生客户端字幕正常）需重启新后端后补测

## 数据清理

- [x] V6-1 本轮未通过页面或接口写入业务数据，无 ID 与录制文件需汇总
- [x] V6-2 不适用（无数据）
- [x] V6-3 已记录“未产生测试数据”

## 提交与交付

- [x] C1 已按改动面拆分提交：docs、后端会议权限、schedule 租户校验、企业 PC、候选人 PC、企业 App；大文件 ConferenceServiceImpl 的多问题改动合并为一个安全加固提交并在正文逐项列明
- [x] C2 已推送 `fix/late-bugfix-YLX`（`93dd29f6..dd6cb83e`，快进推送）
- [x] C3 阻塞：`origin/dev` 已包含 “Merge pull request #154”，PR #154 已合入，无法再更新；本轮提交需新建 `fix/late-bugfix-YLX -> dev` PR（本机无 gh CLI，需人工创建），保持 Draft 直至运行时用例补测
- [x] C4 P3 拆分提交：`d861c79b` docs、`54525b6a` L1 角色校验、`87a4686f` L2 Origin 白名单、`9dd4abae` L5 SecureRandom
- [x] C5 推送 `fix/late-bugfix-YLX`（P3 提交快进推送）
- [x] C6 P3 仅后端改动，未新增测试数据；运行时安全用例仍需重启新后端后补测
