# C-App 邮箱认证

C-App 注册以邮箱为登录名，创建求职者账号。注册和登录分别发送验证码，验证码为六位数字，有效期为五分钟，校验成功后失效。

| 接口 | 请求字段 | 成功行为 |
| --- | --- | --- |
| `POST /register/email/code` | `email` | 发送注册验证码 |
| `POST /register` | `registerType: "email"`、`email`、`emailCode`、`password` | 创建求职者账号 |
| `POST /candidate/auth/email/code` | `email` | 为符合登录条件的求职者发送登录验证码 |
| `POST /candidate/auth/email/login` | `email`、`emailCode` | 返回现有登录会话令牌 |

登录要求账号状态正常、拥有启用的求职者角色，并且登录名和绑定邮箱一致。客户端取得令牌后调用 `GET /getInfo` 加载账号信息。

部署沿用服务端现有 Redis 和全局 SMTP，无需数据库迁移。邮箱注册由 `sys.account.registerUser` 控制。SMTP 主机、发件账号和授权码由服务器配置提供。
