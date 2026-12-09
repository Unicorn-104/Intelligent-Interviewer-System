# E-App 面试卡片候选人头像修复

## 原因与修复

- 首页近期面试与面试日程卡片原先仅绘制人形图标，没有加载头像图片。
- `InterviewScheduleMapper.xml` 的预约公共查询已经关联候选人的 `sys_user`，但未返回 `avatar`。补充 `u.avatar as candidateAvatar`，列表、详情与候选人预约查询共用该字段，保持原有企业范围和筛选条件。
- E-App 的 `HomeInterview` 保留 `candidateAvatar`，兼容已有 `avatar` 字段；两种卡片统一使用 `HomeInterviewAvatar` 加载图片。
- 复用 `resolveResourceUrl`，将旧上传路径、RustFS `/profile/storage/...` 和旧网关地址映射到当前 API 网关。图片不携带登录 Token，沿用现有私有 CA 与 TLS 校验，不新增逐条候选人详情请求。
- 图片居中裁剪，保留首页圆形与日程圆角外观；空地址、非法地址、加载中及加载失败显示默认图标。预约失效不会导致真实头像被替换为图标，点击头像仍进入对应候选人详情。

## 接口与部署

`GET /enterprise/interview/list` 的 `rows[]` 新增可空字段 `candidateAvatar`，例如 `/profile/storage/avatars/synthetic.png`。来源为当前候选人账号的头像，更新头像后重新查询可得到最新地址，不取面试官头像，也不存预约头像快照。

无建表或迁移。客户端和服务器都需要更新；旧服务器不返回头像时客户端仍显示默认图标，本轮未远程部署服务器。部署前确认相关预约关联账号确有头像，且图片资源能通过现有网关公开读取。

已准备包含该字段的 `backend/ruoyi-admin/target/ruoyi-admin.jar`，为本地当前源码的构建产物，不代表已发布或完成生产验收。不应将本机配置或 JAR 纳入代码提交。

## 验证

- Flutter 74 项定向测试通过：真实 PNG 解码，两种卡片的地址转换、错误和空地址回退、失效状态、数据源保留头像字段、候选人点击及首页/日程现有交互。相关静态分析、格式检查通过。
- 新增 `InterviewScheduleAvatarMapperTest`：2 项隔离 H2/MyBatis 测试通过，覆盖列表与详情返回候选人头像、无头像、账号头像更新，以及企业范围。
- Backend `ruoyi-admin` 及依赖模块离线打包通过。
- 正式入口 Android Debug 离线构建通过，已安装 `emulator-5554`；服务器未更新，因此不将模拟器中默认图标视为真实头像验收通过。
- 原 `InterviewScheduleServiceImplTest`、`InterviewerSlotServiceTest`、`RescheduleRequestServiceTest` 运行存在流程快照测试表缺少 `pin_id` 等字段的错误，本轮未修改对应业务逻辑。为公共查询新增头像字段，三个测试类的合成 `sys_user` 表同步增加 `avatar` 列；这些历史回归不能报告为全通过。
- 真实 MySQL 只读验证未执行：现有本机数据源与用户指定服务器不一致，校验脚本在连接前跳过，没有查询或修改业务记录；不以隔离测试代替服务器联调。

定向命令：

```text
cd e-app
flutter test --no-pub test/home_interview_avatar_test.dart test/home_data_source_test.dart test/enterprise_home_page_test.dart test/home_interviews_page_test.dart test/home_interview_start_test.dart test/resource_url_test.dart

cd backend
mvn -o -q -pl ruoyi-system -am -Dtest=InterviewScheduleAvatarMapperTest -Dsurefire.failIfNoSpecifiedTests=false test
mvn -o -q -pl ruoyi-admin -am -DskipTests package
```
