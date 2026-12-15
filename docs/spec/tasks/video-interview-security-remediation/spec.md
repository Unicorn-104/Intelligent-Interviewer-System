# 视频面试管理安全整改 Spec

## 1. 元信息

| 项目 | 内容 |
|---|---|
| 目标 | 修复视频面试管理全流程已确认的安全隐患，业务链路与页面行为保持不变 |
| 分支 | `fix/late-bugfix-YLX`（同步 `origin/dev`，仅推该分支，经 PR 合入 `dev`） |
| 范围 | `backend/`、`enterprise_pc/RuoYi-Vue3`、`user-PC`、`e-app` |
| 本轮实施 | P0 + P1 + P2 + P3 |
| 不实施 | 数据库 DDL、生产发布、历史数据迁移、录制过期自动清理 |
| 前置决策 | 移除下载验证码，统一为“登录+录制权限校验后返回 10 分钟签名短链” |
| 开发者缩写 | `YLX` |

## 2. 硬性约束

1. **验证优先**：任何改动前记录 V0 基线；每阶段完成后执行该阶段验证；全部完成后全量回归。
2. **数据清理**：验证通过后才允许删除验证数据；只删本轮带 `SECVERIFY-` 标记与水印 ID 之后的数据；先导出、再 `SELECT COUNT`、删除、复核；同步删除录制文件。
3. **不影响其他功能**：只改与安全问题直接相关代码；`recUrl` 字段名不变；聊天图片/头像/简历附件继续可访问；前端必须构建通过，Flutter 必须 `flutter analyze` 通过。
4. **提交**：每个安全问题一个 Conventional Commit；不提交配置、密钥、日志、产物、录制文件；不执行 DDL。
5. **安全默认值**：权限判断 fail-closed；日志不输出 token/验证码/签名/完整凭据 URL。

## 3. 现状与问题

| ID | 级别 | 问题 | 位置 |
|---|---|---|---|
| S1 | 严重 | 录制文件为匿名静态资源，文件名可枚举 | `SecurityConfig` 的 `/profile/**` permitAll；`ConferenceServiceImpl` 存储 `/profile/upload/recording/...`；`playback.vue` 直接播放 |
| S2 | 严重 | 下载验证码直接下发前端，验证无效 | `sendDownloadCode` / `verifyDownloadCode`；三端下载调用 |
| S3 | 严重 | `resolveCompanyId` 回落 `1L` 造成跨租户越权 | `ConferenceServiceImpl.resolveCompanyId` |
| H1 | 高 | 同企业任意账号可作为 OBSERVER 入会旁听 | `resolveRole` + `LiveKitTokenServiceImpl` |
| H2 | 高 | `remind` 缺企业归属校验（跨租户 IDOR） | `InterviewScheduleServiceImpl.remind` |
| H3 | 高 | 候选人可读往轮评估摘要内部字段 | `getPreviousSessionReviews` |
| M1 | 中 | 录制访问不校验过期；任意同企业账号可改访问级别 | `requireRecordingAccess`、`updateRecordingAccess` |
| M2 | 中 | 存储策略任意同企业账号可改 | `saveStoragePolicy` |
| M3 | 中 | 匿名链接校验返回候选人 PII | `verifyRoomToken` |
| M5 | 中 | Webhook 令牌非常量时间比较；保留天数不读企业策略 | `ConferenceController.livekitWebhook`、`handleLiveKitWebhook` |

不得破坏的既有良好实现：Webhook 未配置令牌时拒绝；`createRoomLink` 归属校验与行锁；场次状态迁移加锁二次校验；ASR 票据一次性；私有简历 Bearer 鉴权下载范式。

## 4. 详细改动

### 4.1 P0 —— 录制文件与下载验证码

#### S1 禁止匿名静态访问 + 签名流式回放

文件：`backend/ruoyi-framework/src/main/java/com/ruoyi/framework/config/SecurityConfig.java`

- 在 `/profile/**` 的 `permitAll` 规则**之前**新增：
  ```java
  .requestMatchers("/profile/upload/recording/**").denyAll()
  ```
- 其余 `/profile/**` 保持公开语义，保证聊天图片、头像、简历附件可访问。

文件：`backend/ruoyi-system/.../service/impl/ConferenceServiceImpl.java`

新增常量与注入：
- `RECORDING_URL_TTL_SECONDS = 600`（10 分钟）
- `RECORDING_SIGN_DOMAIN = "recording-playback"`
- `RECORDING_RELATIVE_ROOT = "upload/recording/"`
- `@Value("${token.secret}") private String tokenSecret;`

新增方法：
- `private String signRecording(Long recordingId, Long userId, long exp)`
  - HMAC-SHA256，密钥 `tokenSecret`，签名内容 `recording-playback|{recordingId}|{userId}|{exp}`，Base64URL 无填充。
- `public String buildRecordingPlaybackUrl(Long recordingId, Long userId)`
  - `exp = now/1000 + 600`；返回相对地址
    `/system/conference/recordings/{recordingId}/stream?exp={exp}&uid={userId}&sig={sig}`。
- `public File resolveRecordingFile(Long recordingId, long exp, Long uid, String sig)`
  - 校验 `exp >= now`；使用 `MessageDigest.isEqual` 常量时间比较签名。
  - 读取 `selectRecordingAccessContext`，要求存在、`status=1`、`expiresAt` 为空或未过期。
  - 从 `recUrl` 解析：必须以 `/profile/upload/recording/` 开头；去掉 `/profile/` 后在 `RuoYiConfig.getProfile()` 下解析；`getCanonicalPath` 必须位于规范化后的录制根目录内；文件存在且为普通文件，否则抛出明确业务异常。

修改方法：
- `getRecordingDetail`：加载详情后 `detail.put("recUrl", buildRecordingPlaybackUrl(recordingId, userId))`；无文件时置 `null`。
- `listRecordings`：返回前把每行 `recUrl` 替换为签名地址；无文件置 `null`（不下发裸静态路径）。

文件：`backend/ruoyi-admin/.../controller/system/ConferenceController.java`

新增接口（匿名，签名即凭证）：
```java
@Anonymous
@GetMapping("/recordings/{recordingId}/stream")
public ResponseEntity<?> stream(@PathVariable Long recordingId,
        @RequestParam long exp, @RequestParam Long uid, @RequestParam String sig,
        @RequestHeader(value = "Range", required = false) String rangeHeader)
```
- `File file = conferenceService.resolveRecordingFile(...)`，使用 `FileSystemResource`。
- 无 Range：`200`，`Content-Length`，`Accept-Ranges: bytes`，`Content-Type: video/mp4`，`Cache-Control: private, no-store`，`X-Content-Type-Options: nosniff`。
- 有单段 `Range: bytes=...`：用 `HttpRange.parseRanges(...).get(0).toResourceRegion(resource)` 返回 `206 Partial Content`，支持 `<video>` 拖动。
- 非法/过期签名返回 `403`（`ServiceException` 由统一异常处理）。

接口文件：`IConferenceService` 增加 `buildRecordingPlaybackUrl`、`resolveRecordingFile` 声明。

#### S2 移除下载验证码，统一签名短链

后端：
- 删除 `ConferenceServiceImpl.sendDownloadCode`、`verifyDownloadCode`、`downloadCodeKey`、`DOWNLOAD_CODE_KEY`、`DOWNLOAD_CODE_TTL`。
- 新增 `public Map<String,Object> prepareRecordingDownload(Long userId, Long recordingId)`：
  - `requireRecordingAccess`；`recUrl` 为空抛“该录制暂无文件，无法下载”。
  - 返回 `url=buildRecordingPlaybackUrl(...)`、`fileName={code}.mp4`、`expiresInSeconds=600`。
- `IConferenceService` 用 `prepareRecordingDownload` 替换两个验证码方法。
- `ConferenceController`：
  - 删除 `POST /recordings/{recordingId}/download-code`。
  - `POST /recordings/{recordingId}/download` 改为无请求体，调用 `prepareRecordingDownload`。
- mapper：`selectRecordingAccessContext` 增加 `rcd_code as code`。

三端：
- `enterprise_pc/RuoYi-Vue3/src/api/system/conference.js`：删除 `sendDownloadCode`、`verifyDownloadCode`；新增 `downloadRecording(recordingId)` → `POST /recordings/{id}/download`。
- `enterprise_pc/RuoYi-Vue3/src/views/enterprise/conference/records.vue`：
  - 移除验证码弹窗、`smsCode`、`devCode`、`verifyVisible`、`pendingDownload`、`confirmDownload`。
  - `openDownload(item)` 直接调用 `downloadRecording(item.rid)`，取 `url` 拼接基地址后 `downloadFile(url, fileName)`。
  - 移除“下载需短信二次验证”文案与相关图标导入（保留仍在使用的图标）。
- `user-PC/src/api/system/conference.js`：删除 `sendDownloadCode`、`verifyDownloadCode`，新增 `downloadRecording(recordingId)`。
- `e-app/lib/api/interview_room_api.dart`：删除 `requestRecordingDownloadCode`；`downloadRecording` 改为返回 `Map<String,dynamic>` 的 `requestRecordingDownload(int recordingId)`，`POST /system/conference/recordings/{id}/download` 无 body。
- `e-app/lib/features/enterprise/interview/recording_page.dart`：`_download` 移除验证码弹窗，直接调用 `requestRecordingDownload`，成功后提示“下载链接已生成”，失败展示 `ApiException.message`。

兼容性：`recUrl` 字段名不变；签名地址对 `<video>` 与 Flutter `video_player` 均可用；三端同批交付，不保留旧验证码分支。

### 4.2 P1 —— 租户与入会越权

#### S3 移除默认企业兜底

`ConferenceServiceImpl.resolveCompanyId`：未绑定企业时抛 `ServiceException("当前账号未绑定企业")`，不再返回 `1L`。

`resolveRole`：改用 `conferenceMapper.selectCompanyIdByUser(userId)` 直接查询（允许 null），仅当非空且等于场次企业时返回 `OBSERVER`，避免对候选人/无关用户抛“未绑定企业”。

`requireRecordingAccess`：企业判断改为“企业非空且相等”，未绑定企业时不得通过企业分支。

#### H1 禁止 OBSERVER 入会

- `LiveKitTokenServiceImpl.issueToken`：`role == "OBSERVER"` 时抛 `ServiceException("无权加入面试")`；仅 `CANDIDATE` / `HR` 签发 token，`canPublish=true`、`canSubscribe=true`。
- `ConferenceServiceImpl.getCaptions`：`OBSERVER` 且场次 `status < 2` 时拒绝（“无权查看实时字幕”）；场次结束后同企业观察者可读。
- 同企业 HR 结束后查看结果/报告/终审接口不变。

#### H2 `remind` 增加租户校验

`InterviewScheduleServiceImpl.remind`：加载预约后调用 `requireJob(userId, requiredId(appointment.get("positionId")))`（与列表/状态变更一致）；`selectAppointmentById` 已返回 `positionId`。

#### H3 候选人往轮评价脱敏

`ConferenceServiceImpl.getPreviousSessionReviews`：`requireAccess` 得到 `role`；`CANDIDATE` 时每条仅保留 `sessionId`、`startAt`、`overallScore`；`HR`/`OBSERVER` 保持全量。

### 4.3 P2 —— 录制访问与存储

#### M1 录制过期与访问级别授权

- `selectRecordingAccessContext` 增加 `rcd_expires_at as expiresAt`。
- `requireRecordingAccess`：`expiresAt` 非空且早于当前时间时抛“录制已超过保留期限”。
- `updateRecordingAccess`：在 `requireRecordingAccess` 后，仅允许 `userId == interviewerId`、本场次被指派面试官（`isAssignedInterviewer`）或企业管理员（新增 `countCompanyAdmin`）操作，否则抛“无权修改录制访问级别”。

#### M2 存储策略仅管理员

- `saveStoragePolicy`：解析企业后校验 `countCompanyAdmin(userId, companyId) > 0`，否则抛“仅企业管理员可修改存储策略”；读取保持不变。

#### M3 匿名校验脱敏

`verifyRoomToken`：移除 `candidateName`；`interviewerName` 使用脱敏（保留首字符 + `**`，空值不变）。`user-PC` 入口页仅使用 `companyName/positionTitle/modeName/interviewerName/时间`，无需改前端。

#### M5 Webhook 加固

- `ConferenceController.livekitWebhook`：`MessageDigest.isEqual(configured.getBytes(UTF_8), provided.getBytes(UTF_8))` 常量时间比较；未配置仍拒绝。
- `handleLiveKitWebhook`：新增 mapper `selectCompanyIdByEgressId(egressId)`（`t_int_recording`→`t_int_session`→`t_pos`），`keepDays` 取 `storagePolicy(companyId)`，缺省回落 `DEFAULT_KEEP_DAYS`。

新增 mapper：
```java
int countCompanyAdmin(@Param("userId") Long userId, @Param("companyId") Long companyId);
Long selectCompanyIdByEgressId(@Param("egressId") String egressId);
```

XML：
```sql
-- countCompanyAdmin
select count(*) from t_cmp_binding
where bnd_user_id = #{userId} and bnd_company_id = #{companyId}
  and bnd_status = 1 and bnd_job_title = '企业管理员'
-- selectCompanyIdByEgressId
select p.pos_company_id from t_int_recording r
join t_int_session s on s.ses_id = r.rcd_session_id
join t_pos p on p.pos_id = s.ses_position_id
where r.rcd_egress_id = #{egressId} limit 1
```

### 4.4 P3 —— 低风险加固

#### L1 企业侧会议接口方法级权限

`ConferenceController` 中仅企业角色可用的接口补充 `@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")`：

- 会议链接与面试官管理：`POST /link`、`GET /link/positions`、`GET /interviewers`、`GET /interviewer/notices`、`POST /interviewer/notices/{id}/respond`、`POST /interviewer/notices/{id}/conflict`、`PUT /session/{id}/interviewers`、`POST /session/{id}/interviewers/notify`、`POST /session/{id}/interviewer/join`、`POST /session/{id}/interviewer/transfer`
- 提词器与会中面试官：`GET /session/{id}/copilot`、`POST /session/{id}/copilot/{id}/handle`、`GET /session/{id}/question-hints`、`POST /session/{id}/question-hints/feedback`、`POST /session/{id}/takeover`、`GET /session/{id}/previous-reviews`
- 录制与存储：`GET /recordings`、`GET /recordings/storage`、`GET /recordings/{id}`、`POST /recordings/{id}/access`、`POST /recordings/{id}/download`、`GET /storage-policy`、`PUT /storage-policy`、`POST /session/{id}/recording/start`、`POST /session/{id}/recording/stop`

候选人仍在使用的 `schedule`、`session/current`、`link/verify|join`、`session/{id}`、`waiting-room`、`participant-state`、`environment-check`、`consent`、`start`、`progress`、`answers`、`media`、`heartbeat`、`captions`、`asr/*`、`finish/abort`、`result/report` 不加角色注解，继续由登录 + `requireAccess` / `requireParticipant` 校验。

#### L2 ASR WebSocket Origin 白名单

`ConferenceAsrWebSocketConfig` 移除 `.setAllowedOriginPatterns("*")`，改为自定义 `HandshakeInterceptor`：

- 新增配置 `conference.asr.allowed-origin-patterns`，默认 `http://localhost:[*],https://localhost:[*],http://127.0.0.1:[*],https://127.0.0.1:[*]`。
- Origin 与请求 Host 同源直接放行；无 Origin 的原生客户端继续放行（仍依赖一次性票据 + 场次/角色校验）；其余 Origin 按白名单匹配，不匹配则拒绝握手。
- 生产前后端不同源时需显式配置该属性。

#### L3 会议 token 明文（评估后保持语义）

`roomToken` 是场次查找标识而非入会凭证：`/link/verify` 仅返回脱敏信息，`/link/join` 仍需登录并 `requireAccess` 校验参与者。改为短时一次性票据会使提前发送的邀约链接失效，故不实施票据化；维持“稳定链接 + 登录 + 参与者校验”，且不在日志中输出 token。

#### L4 生产 CORS 收敛

`ResourcesConfig.corsFilter()` 已仅允许 `localhost`/`127.0.0.1` 任意端口；生产同源部署无需跨域，本轮不改动。

#### L5 SecureRandom

- `EnterpriseSettingsServiceImpl.inviteMember` 初始密码改用 `SecureRandom`（`100000 + nextInt(900000)`，取值区间不变）。
- `KaptchaTextCreator` 验证码算式改用 `SecureRandom`。
- `SmsCodeService` 已使用 `SecureRandom`；`roomToken` 与 ASR 票据使用 `UUID.randomUUID()`（内部 SecureRandom），无需改动。

## 5. 验证方案

### 5.1 自动化

```powershell
mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile
mvn -pl ruoyi-system,ruoyi-admin -am "-Dtest=ConferenceServiceImplTest,ConferenceControllerTest,InterviewScheduleServiceImplTest" "-Dsurefire.failIfNoSpecifiedTests=false" test
cd enterprise_pc/RuoYi-Vue3; npm run build:prod
cd e-app; flutter analyze
```
无对应测试类时记录“未发现测试类”，以编译 + 构建 + 手工用例为准。

### 5.2 安全用例（逐条记录）

| 用例 | 预期 |
|---|---|
| 未登录访问 `/profile/upload/recording/.../xx.mp4` | 401/403 |
| 伪造/过期签名访问 `/recordings/{id}/stream` | 403 |
| 合法签名访问并拖动进度 | 200/206，可播放 |
| 过期录制回放/下载 | 明确拒绝 |
| A 企业访问 B 企业场次/录制 | 拒绝 |
| 未绑定企业访问企业侧接口 | “当前账号未绑定企业” |
| 同企业非面试官获取 LiveKit token | 拒绝 |
| 候选人调用往轮评价 | 无 `summary`/`recommendation` |
| 未登录/无录制权限下载 | 拒绝，不返回地址 |
| 三端下载 | 均获得签名地址并成功下载 |
| 聊天图片、头像、简历 PDF | 不受影响 |
| Webhook 错误令牌 | 401 |

### 5.3 手工回归

安排 → 建会 → 邀约 → 入会 → 会前 → 进行中 → 结束 → 评估 → 录制回放；企业 PC、c-app、e-app 分别记录。

## 6. 测试数据治理

- 若产生验证数据，岗位/候选人/预约统一前缀 `SECVERIFY-`，录制路径与 ID 登记。
- 验证全部通过后才清理：按 ID 导出 → `SELECT COUNT(*)` → 按外键顺序删除 → 再核 `COUNT=0` → 删除对应录制文件 → 复核页面与接口。
- 若本轮仅只读接口、单元测试与编译，不产生数据，须在验证记录中写明“未产生测试数据”。

## 7. 提交顺序

1. `docs(spec): 新增视频面试安全整改规范`
2. `fix(conference): 禁止匿名访问录制静态文件并改用签名流式回放`（S1）
3. `fix(conference): 移除录制下载验证码并统一签名短链`（S2）
4. `fix(conference): 移除默认企业兜底避免跨租户越权`（S3）
5. `fix(conference): 禁止观察者加入视频面试`（H1）
6. `fix(schedule): 面试提醒增加企业归属校验`（H2）
7. `fix(conference): 候选人往轮评价脱敏`（H3）
8. `fix(conference): 校验录制有效期并限制访问级别修改`（M1）
9. `fix(conference): 存储策略仅企业管理员可修改`（M2）
10. `fix(conference): 匿名会议链接校验脱敏`（M3）
11. `fix(conference): Webhook 常量时间校验并读取企业保留策略`（M5）
12. `fix(conference): 企业侧会议接口增加角色校验`（L1）
13. `fix(conference): 实时字幕 WebSocket 增加 Origin 白名单`（L2）
14. `fix(system): 初始化密码与验证码改用 SecureRandom`（L5）

每个 commit 正文写明：问题现象、根因、改动内容、验证结果、回滚方式。

## 8. 回滚

- 代码级逐项回退，无数据结构变更；不删除数据。
- S1 回滚：恢复 `SecurityConfig` 公开规则与 `recUrl` 原始路径生成；签名接口可保留但不再使用。
- S2 回滚：恢复验证码接口与三端调用（仅代码）。
- M5 回滚：恢复字符串比较与默认保留天数。

## 9. 完成定义（DoD）

- [ ] V0 基线通过（当前：后端编译 exit 0）
- [ ] P0/P1/P2/P3 全部实施
- [ ] 后端编译 + 定向测试通过
- [ ] 企业端 `build:prod` 通过
- [ ] e-app `flutter analyze` 通过
- [ ] 安全用例全部符合预期
- [ ] 手工全流程回归通过（或明确记录未执行项）
- [ ] 验证数据清理/“未产生测试数据”声明完成
- [ ] 按 §7 提交并推送 `fix/late-bugfix-YLX`
- [ ] PR #154 更新，未完成人工验收保持 Draft
