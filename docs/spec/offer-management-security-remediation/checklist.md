# Offer 管理安全整改验收清单

配套方案：[spec.md](file:///d:/java/JavaProgram/Intelligent-Interviewer-System/docs/spec/offer-management-security-remediation/spec.md)

勾选规则：只有“已验证且留痕”的项才能勾选；环境阻塞项保持未勾选并注明原因，不得写成通过。

## 一、改动范围

- [x] 仅修改 `OfferServiceImpl.java`、`OfferMapper.java`、`OfferMapper.xml`，新增 1 个单测类与 3 个文档。
- [x] 未修改 Controller 路径、请求/响应结构、错误码约定。
- [x] 未修改前端页面、候选人 App、平台运营 `/biz/offer` 及其他模块。
- [x] 未执行 DDL，未新增表/字段/索引。

## 二、P0 租户隔离

- [x] `triggerOffer` 解析当前企业，校验岗位 `pos_company_id` 与候选人 `tal_company_id`。
- [x] 不满足返回“岗位不存在或无权访问”/“候选人不存在或无权访问”，不插入 Offer。
- [x] `resolveCompanyId` 未绑定企业抛“当前账号未绑定企业”。
- [x] 单测覆盖未绑定、跨企业岗位、跨企业候选人 3 类场景。
- [x] 运行时 S1/S2/S3/S4 全部拒绝，DB 无跨租户新增。

## 三、P1 入参、SMTP 与状态迁移

- [x] 薪资 ≤50、职级 ≤50、福利 ≤500、撤回原因 ≤255；日期格式校验。
- [x] 个人 SMTP 禁止协议/路径/回环/链路本地地址，端口仅 25/465/587。
- [x] `updateOfferSent` 增加 `ofr_status=4`，`updateOfferWithdraw` 增加 `ofr_status=0`，`updateOfferStatus` 增加期望状态；影响行数 0 抛“Offer 状态已变化，请刷新后重试”。
- [x] `selectLastOffer` 按候选人与岗位回读，两个调用点同步。
- [x] 单测覆盖超长薪资、撤回状态冲突、SMTP 四类非法输入。
- [x] 运行时 S5/S7/S8 符合期望，DB 无脏数据。

## 四、编译、测试与前端构建

- [x] `mvn -pl ruoyi-admin -am -DskipTests clean package` BUILD SUCCESS。
- [x] `mvn -pl ruoyi-system "-Dtest=OfferServiceImplTest" test`：6 项通过，0 失败。
- [ ] `OfferServiceConcurrencyIT` 执行 —— 未执行：本机 `docker` CLI 可用（29.3.1），但 Testcontainers 2.0.5 报 `Could not find a valid Docker environment`，且 PATH 存在异常条目；属本机环境问题，非代码失败。
- [x] `enterprise_pc/RuoYi-Vue3` 下 `npm run build:prod` exit 0。

## 五、运行时全链路（26 PASS / 0 FAIL）

- [x] R1 列表、R2 候选人下拉 200。
- [x] R3 创建草稿（offerId=30，`ofr_status=4`）。
- [x] R4 提交审批（status=5，审批节点生成）。
- [x] R5 审批通过（DB `ofr_status=4`、`ofr_approval_status=2`）。
- [x] R6 发送（`intentMailSent=true`、`guideMailSent=true`、DB `ofr_status=0`、收件人 `3165429358@qq.com`）。
- [x] R7 详情与审批跟踪字段一致。
- [x] R8 接受（tal=4、app=4）。
- [x] R9 拒绝（tal=3、archive=5、app=5）。
- [x] R10 撤回（DB 6、app=5/OFFER_CANCELLED、站内消息“录用意向书已撤回”）。
- [x] R11 过期（DB 3、站内消息“录用意向书已过期”）。
- [x] S1 未绑定账号列表/创建均返回“当前账号未绑定企业”。
- [x] S2 企业 2 访问企业 1 Offer 的详情/发送/接受/撤回全部拒绝。
- [x] S3 跨企业触发返回“岗位不存在或无权访问”。
- [x] S4 跨企业创建返回“岗位不存在或无权访问”。
- [x] S5 超长薪资/福利/撤回原因返回对应长度错误，DB 无脏数据。
- [x] S6 候选人角色返回 body `code=403`（HTTP 200，RuoYi 统一异常包装）。
- [x] S7 个人 SMTP 四类非法输入全部拒绝，原配置 `smt.qq.com:465` 未变。
- [x] S8 非草稿发送、已接受后撤回均返回状态错误。

## 六、邮箱替换与恢复

- [x] 按方案优先项创建 4 个隔离候选人，`sys_user.email` 直接设为 `3165429358@qq.com`。
- [x] 未修改任何现有候选人邮箱，因此无需恢复；SQL 复核隔离账号邮箱一致。
- [x] 共发送 8 封测试邮件（A/B/C/D 各 2 封）。
- [x] 测试候选人已全部删除，SQL 复检为 0。

## 七、清理与恢复

- [x] 删除 Offer 4、审批节点 5、站内消息 10、投递日志 12、人才日志 7、投递 4、场次 1、预约 1、人才 4、账号 4。
- [x] `SECVERIFY-OFFER-` 在 Offer、消息、账号中命中数为 0。
- [x] `sys.account.captchaEnabled` 恢复 `true`，重启后无验证码登录返回“验证码已失效”。
- [x] 临时脚本、manifest、日志、构建产物均未进入 Git。

## 八、提交与交付

- [x] 可独立验证的改动按可编译单元提交（P0/P1 合并在同一 `fix` 提交），测试与文档各自独立提交，正文含现象、根因、验证结果。
- [x] 提交本目录 spec/tasks/checklist 文档。
- [ ] 推送 `fix/late-bugfix-YLX` 并创建/更新到 `dev` 的 PR —— 分支已推送；本机无 `gh`/Token，PR 需人工通过 compare 链接创建并保持 Draft，注明 `origin/dev` 未包含前两轮整改提交、IT 未执行、P2/P3 记录项。
