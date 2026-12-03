# 在线笔试安全整改 Tasks

> 执行顺序即下表顺序；每完成一项立即勾选。验证未通过不得进入下一阶段，测试数据未清理不得标记完成。

## T0 基线与准备

- [x] T0.1 记录当前分支、HEAD、`git status`，确认基于最新 `origin/dev` 的 `fix/late-bugfix-YLX`
- [x] T0.2 执行改动前基线编译：`mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile`（exit 0）
- [x] T0.3 准备并登记测试账号/现有测试岗位与投递；manifest 落盘于本机临时目录 `%TEMP%\exam_verify\manifest.json`（未提交）
- [x] T0.4 确认全局 multipart 上传限制：`max-file-size: 10MB`、`max-request-size: 20MB`（application.yml），已记录到 manifest

## T1 P0 越权与并发（必须最先完成）

- [x] T1.1 `IExamService/ExamServiceImpl.getQuestion` 增加 `userId` 与企业归属校验；更新 `ExamController` 两处调用
- [x] T1.2 平台题可读、本企业可读、他企业拒绝（项目未引入 Mockito，未新增单测，改由运行时用例覆盖并全部通过）
- [x] T1.3 三个服务 `resolveCompanyId` 改为未绑定企业抛 `ServiceException("当前账号未绑定企业")`
- [x] T1.4 未绑定企业账号不再获得企业 1 数据（运行时用例 `recruit_admin` 查询题库被拒绝）
- [x] T1.5 `insertRecord/insertPrepRecord/insertQuestion/insertSchedule` 改用 `useGeneratedKeys`，Service 读取生成主键
- [x] T1.6 删除 `selectLastRecordId/selectLastQuestionId/selectLastScheduleId` 及 XML 查询
- [x] T1.7 `prepareExam` 捕获取消唯一键冲突并重新查询，保证并发幂等
- [x] T1.8 并发用例：同一候选人并发 `prepare` 两次返回同一 `recordId`（未构造两名候选人并行 start）
- [x] T1.9 阶段验证：后端编译 + 相关单测 + T1 运行时用例通过

## T2 P1 越权与规则绕过

- [x] T2.1 `proctorToken` 仅允许 `status=0/1`，已结束返回明确错误
- [x] T2.2 `requireActiveRecord` 仅接受 `status=1`；`status=0` 提示先开始考试
- [x] T2.3 `submit` 服务端校验 `allowEarly`；未到期且禁止提前交卷时拒绝
- [x] T2.4 `createSchedule` 拒绝 `maxAttempts>1`；`updateSchedule` 仅在显式传 `>1` 时拒绝
- [x] T2.5 前端 `maxAttempts` 输入置灰并提示“当前版本单场仅支持 1 次”（仅此一处前端改动）
- [x] T2.6 新增 `normalizeExamUrl`：路径白名单 + `scheduleId` 匹配 + 长度/控制字符校验
- [x] T2.7 `saveNotifyConfig` 非法地址拒绝；`sendNotify` 非法/历史地址回落默认并限制标题/正文长度
- [x] T2.8 `fillQuestionAnalysis` 平台题强制 `forceRegenerate=false`，已有解析不可覆盖
- [x] T2.9 阶段验证：编译 + 单测 + 提前交卷/监考令牌/通知地址/平台解析用例通过

## T3 P2 隐私、事务与上限

- [x] T3.1 `subJoin.candidateName` 脱敏（保留字段名）
- [x] T3.2 `requireSubCode` 改为 `MessageDigest.isEqual`，空码拒绝
- [x] T3.3 `assignCandidates` 单次上限 500；`sendNotify` 单次目标上限 500
- [x] T3.4 `ExamQuestionImportParser` 增加文件数、单文件大小、扩展名、单文件题数限制
- [x] T3.5 `saveAnswers/submit` 增加事务；`submit/expireRecord` 校验状态更新返回值后再判分
- [x] T3.6 `updateSchedule` 冻结参数改为显式传值即比较，不再因旧值为空跳过
- [x] T3.7 `reportViolation` 单记录累计超过 500 条拒绝
- [x] T3.8 阶段验证：编译 + 单测 + 副机位/重复交卷/超限请求用例通过

## T4 全量验证

- [x] T4.1 后端全量编译与相关单测通过（`mvn -pl ruoyi-admin -am -DskipTests package` exit 0；Exam 相关 3 个单测通过）
- [x] T4.2 运行时全链路：建题→组卷→安排→通知→开考→保存→交卷→判分→成绩
- [x] T4.3 安全用例全部通过（运行时共 35 项，全部 PASS）
- [x] T4.4 企业端 `npm run build:prod` 通过（exit 0）
- [x] T4.5 确认视频面试等未改动模块编译不受影响（全量打包通过，未修改相关源码）

## T5 测试数据清理与复核

- [x] T5.1 清理前按 manifest 对各表计数并保存输出
- [x] T5.2 按顺序删除：消息 → 违规 → 监考 → 答案 → 结果 → 记录 → 流程节点 → 安排候选人 → 安排 → 试卷题 → 试卷 → 题目 → 隔离测试投递/人才/账号
- [x] T5.3 清理后再次计数，确认均为 0；`SECVERIFY-EXAM-%` 全局复核查询为 0
- [x] T5.4 确认未删除既有账号、岗位、投递和他人数据；既有表计数与基线一致

## T6 提交与交付

- [x] T6.1 逐一检查 `git diff` 与待提交文件，确认无测试清单、日志、产物、凭据
- [x] T6.2 提交实际拆分为 3 个代码提交 + 1 个文档提交（精确到 12 个问题级提交需要逐 hunk 拆分，零上下文补丁在 CRLF 工作区出现错位，为避免污染历史改为按重构单元提交，见 spec 执行结果）
- [x] T6.3 推送 `fix/late-bugfix-YLX`
- [x] T6.4 汇总验证命令、人工验证结果、风险与回滚方式，交用户创建 PR

## 未纳入本轮（仅记录）

- 多轮笔试（需解除 `t_exam_record` 唯一约束的迁移）
- 旧版 `/biz/exam` 下线
- 监考列表按部门/岗位细分可见范围
- 通知域名白名单与发送限流
- 会中/考场实时推流的额外防作弊能力（人脸、进程检测等）
