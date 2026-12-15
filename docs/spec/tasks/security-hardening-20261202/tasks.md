# 隐患排查修复 —— 任务清单

> 关联：`spec.md`。全部改动**不提交 git**。逐条最小改动，改完即验证。

## 任务

### [x] T1【中】LiveKit Webhook 签名校验
- 文件：`backend/ruoyi-system/.../service/impl/ConferenceServiceImpl.java`、`ConferenceController.java`、对应配置项（`application.yml` 新增 `livekit.webhook-token`）。
- 动作：webhook 入口读取请求头 `X-Webhook-Token`，与配置值比对；缺失/不符拒绝。保留原事件处理。
- 验证：无头/错头 → 未授权；正确头 → 正常回填录制信息。

### [x] T2【低】清空 user-PC 登录页预填
- 文件：`user-PC/src/views/login.vue:82-83`。
- 动作：`username:"admin"→""`，`password:"admin123"→""`。
- 验证：页面默认账号密码为空。

### [x] T3【低】笔试结算原子认领
- 文件：`backend/ruoyi-system/.../enterprise/service/impl/CandidateExamServiceImpl.java`、`CandidateExamMapper`(+xml)。
- 动作：`updateRecordSubmitted` 加状态守卫并返回影响行数；调用处做 `!=1 continue`。
- 验证：重复结算同记录仅生效一次。

### T4（可选，默认不做）前端渲染过滤
- 文件：`admin_pc` 通知详情、AiAssistant `renderMd`。
- 动作：引入 DOMPurify 清洗 / 链接 `javascript:` 拦截。
- 说明：待用户确认再做。

### [x] T5 回归验证
- 后端编译：`mvn -q install -pl ruoyi-admin -am '-Dmaven.test.skip=true'`。
- 若重启：先停 8080 进程再 `java -jar`。
- 不提交 git。

## 执行顺序
T2 → T3 → T1 → T5；T4 待定。
