# 隐患排查与逐条最小修复 —— 规格说明

## 1. 背景与目标

用户要求：对招聘系统做端到端隐患排查，逐条以**最小改动**修复，**暂不提交 git**。
本规格承载本轮新增排查结论与后续修复项，作为评审与执行依据。

约束：
- 不提交、不推送、不建 PR。
- 每处修复尽量单文件、小改动，贴合现有风格。
- 不改无关模块，不动 `process.md`、凭据与真实数据。

## 2. 已完成（本会话，均未提交）

业务/安全/配置类修复已落地并实测（详见会话记录）：
1. Offer 创建校验候选人归属公司、必须存在投递。
2. 对象存储未启用时 `s3:` 引用回退本地读取。
3. 探查接口表列名修正（`t_app_record`），企业端探针统计。
4. Offer 过期提醒发送前原子认领，幂等。
5. `/profile/export/**` 需登录。
6. Swagger 相关路径移除 permitAll，需登录。
7. CORS 收紧为 localhost/127.0.0.1。
8. 知识库 PDF 解析加 200 页上限。
9. 企业端 22 个控制器补齐 `@PreAuthorize` 企业角色。
10. enterprise_pc 登录页清空硬编码预填。
11. Druid StatView 限制 allow=127.0.0.1。
12. JWT secret 更换。

## 3. 本轮新增发现

### F1【中】LiveKit Webhook 匿名且无签名校验
- 位置：`backend/ruoyi-admin/.../system/ConferenceController.java:489`（`@Anonymous /webhook/livekit`）；
  `backend/ruoyi-system/.../service/impl/ConferenceServiceImpl.java:1864 handleLiveKitWebhook`。
- 现象：任何人可匿名 POST 伪造 `egress_ended` 事件，凭可猜的 `egressId` 篡改任意录制记录的
  状态、字节数、时长与 `recUrl`（`finishRecordingByEgressId` 仅按 egressId 匹配）。
- 影响：录制元数据被伪造/破坏；`recUrl` 可指向 `EGRESS_OUTPUT_ROOT` 下任意文件名。
- 修复（最小）：在 webhook 入口校验共享密钥请求头（如 `X-Webhook-Token`），密钥从配置注入，
  与 LiveKit 侧配置一致；缺失/不匹配直接拒绝（返回 401 语义）。不改变现有事件处理逻辑。

### F2【低】user-PC 登录页硬编码预填账号密码
- 位置：`user-PC/src/views/login.vue:82-83`（`username:"admin"`、`password:"admin123"`）。
- 修复：清空为 `""`，与企业端一致。

### F3【低】笔试到期结算“已开考未交卷”分支非原子认领
- 位置：`backend/ruoyi-system/.../enterprise/service/impl/CandidateExamServiceImpl.java:520-536`。
- 现象：第二段（未开考缺考）用 `updateRecordAbandoned(...) != 1` 做原子认领；
  第一段直接 `updateRecordSubmitted(recordId)` 未检查影响行数，多实例并发下可能重复交卷并重复
  触发 `talStatusService.change`。
- 修复（最小）：`updateRecordSubmitted` 增加 `WHERE 状态=进行中` 守卫并返回影响行数，
  调用处 `if (... != 1) continue;`。

### F4【低/信息】前端 HTML 渲染未尽过滤
- `admin_pc/.../layout/components/HeaderNotice/DetailView.vue:53`：通知正文 `v-html` 未清洗（管理员内容，风险低）。
- `admin_pc/.../components/AiAssistant/index.vue:694 renderMd`：基础内容已转义，但链接 `href` 未拦截
  `javascript:` 伪协议（AI 输出，风险中低）。
- 处置：本轮仅记录，不强制修改；如需处理，统一用 DOMPurify（与企业端 AI 助手一致）。

## 4. 已排查确认安全（不改）

- SQL 注入：业务 mapper 无 `${}`（仅 RuoYi 内置数据权限/代码生成，受权限保护）。
- 对象存储路径穿越：`S3FileStorage.location` 严格正则白名单，`..` 与非白名单 key 直接拒绝。
- 通用上传：扩展名白名单 + 50MB 上限 + 图片/PDF 文件头校验。
- `agent/*`、`app/*` 简历与投递接口：全部 `getUserId()` 隔离，无 IDOR。
- `biz/*`、`tenant/*`、`member/*` 控制器：`@PreAuthorize` 齐全。
- 匿名接口 `@Anonymous`：ExamSubCamera（recordId+接入码）、会议链接 verify（token）、
  问卷填写（token）、岗位浏览（公开）均为令牌/公开数据门控，无越权。
- 企业端 AI 助手：`marked + DOMPurify` 已清洗。

## 5. 验收标准

- F1：未携带/错误 `X-Webhook-Token` 的 `/webhook/livekit` 返回未授权，合法头可正常回填。
- F2：user-PC 登录页默认账号密码为空。
- F3：重复调用 `settleExpiredRecords` 对同一条“已开考未交卷”记录只处理一次（影响行数守卫）。
- 构建：`mvn -q install -pl ruoyi-admin -am '-Dmaven.test.skip=true'` 通过；前端无新增报错。
- 全程不提交 git。

## 6. 待用户决策 / 审批点

- F1 采用“共享密钥请求头”方案是否符合部署实际（LiveKit 需配置发送该头）。
- F4 是否本轮处理（默认不处理）。
- 确认后按 `tasks.md` 逐条执行。
