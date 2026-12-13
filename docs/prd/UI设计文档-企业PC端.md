# 慧科智聘 UI 设计文档（企业 PC 端）

| 项目 | 内容 |
| --- | --- |
| 项目名称 | 慧科智聘（智能招聘与面试系统） |
| 文档名称 | UI 设计文档 —— 企业 HR 前台（PC 端） |
| 编制单位 | 贵州慧科未来科技有限公司 |
| 编制日期 | 2026-12-10 |
| 技术栈 | Vue3 + Vite + Element Plus（RuoYi-Vue3 基座）+ 自研企业端布局 + LiveKit |

## 3 HR 前台（PC 端）

企业 HR 前台是面向企业 HR、招聘专员的核心作业平台，覆盖岗位发布、简历接入与 AI 评分、在线笔试、视频面试、Offer 发放与系统配置，AI 以辅助形态嵌入各业务节点。本章按设计思路、参考原型、UI 效果图三部分说明。

### 3.1 设计思路

**产品定位**：企业 PC 端是「慧科智聘」三端体系中的企业作业端——求职者端负责投递与面试，管理端负责平台运营，企业端负责招聘执行。它把「岗位发布 → 简历接入 → AI 评分 → 笔试 → 面试 → Offer → 入职」串成一条可在单一系统内完成的闭环流水线，避免 HR 在多套工具之间搬运数据。

**目标用户与角色**：

| 角色 | 典型用户 | 主要诉求 |
| --- | --- | --- |
| 企业管理员 | 招聘负责人、HRD | 组织架构、成员权限、公司资料、全局招聘数据 |
| 招聘 HR | 招聘专员、HRBP | 岗位发布、候选人筛选、笔试面试安排、Offer 跟进 |
| 面试官 | 业务部门负责人、技术专家 | 查看面试安排、进入会议、填写面试评估 |
| 访客 | 潜在企业客户 | 了解平台能力、提交入驻申请 |

**设计目标**：

- **高效**：高频操作前置（发布岗位、批量安排、批量打标签）；列表页统一「筛选栏 + 表格 + 批量操作条」三段式；详情优先用抽屉 / 弹窗承载。
- **清晰**：招聘漏斗、候选人阶段、面试与笔试状态用进度条、阶段标签、状态点可视化；页头固定「标题 + 一句话说明」。
- **可控**：AI 输出需人工确认后生效；关闭招聘、撤回 Offer、删除部门等危险操作二次确认。
- **闭环**：全链路在同一导航体系内完成，面试、监考、回放等全屏页提供明确返回路径。

**设计原则**：

- 一屏一任务：每个页面只承担一个主任务，页头标题 + 右上角主操作按钮。
- 状态可视化：用颜色与形状表达状态，而非纯文字。
- 批量高效：多选 + 底部浮出批量操作条，面向大量候选人与多场次面试。
- AI 辅助不越权：AI 给建议、人做决策，界面明确标注「系统建议」与「人工结论」。
- 少跳转：详情留在列表上下文，独立页只用于长流程。

### 3.2 参考原型

- 整体框架：RuoYi-Vue3 后台管理系统（侧边导航 + 内容区、权限路由、Element Plus 组件规范）。
- 业务交互：企业级招聘 SaaS 的岗位漏斗、候选人流水线、日历排期与三栏聊天范式。
- 创新场景：AI 面试协同面板、在线笔试双机位监考、会议录制回放为定制设计。

![企业端导航信息架构](assets/ui/nav-tree.png)

图 3-2-1 企业端导航信息架构

![核心业务任务流](assets/ui/task-flow.png)

图 3-2-2 核心业务任务流

![企业端整体布局框架](assets/ui/layout.png)

图 3-2-3 企业端整体布局框架

### 3.3 UI 效果图

以下为企业端主要页面效果图，按左侧导航顺序排列，图中数据为演示数据。

**门户与登录**

![企业招聘门户首页](assets/ui/screens/3-8-1-portal-home.png)

图 3-3-1 企业招聘门户首页

![平台能力页](assets/ui/screens/3-8-2-portal-features.png)

图 3-3-2 平台能力页

![企业入驻流程页](assets/ui/screens/3-8-3-portal-onboarding.png)

图 3-3-3 企业入驻流程页

![企业入驻注册页](assets/ui/screens/3-8-4-enterprise-register.png)

图 3-3-4 企业入驻注册页

![入驻审核状态页](assets/ui/screens/3-8-5-audit-status.png)

图 3-3-5 入驻审核状态页

![登录页](assets/ui/screens/3-8-6-login.png)

图 3-3-6 登录页

**招聘总览**

![招聘总览](assets/ui/screens/3-8-7-dashboard.png)

图 3-3-7 招聘总览

**岗位管理**

![岗位管理列表](assets/ui/screens/3-8-8-jobs.png)

图 3-3-8 岗位管理列表

![发布岗位弹窗](assets/ui/screens/3-8-9-job-publish.png)

图 3-3-9 发布岗位弹窗

![岗位详情页](assets/ui/screens/3-8-10-job-detail.png)

图 3-3-10 岗位详情页

![岗位导入与草稿](assets/ui/screens/3-8-11-job-import.png)

图 3-3-11 岗位导入与草稿

**候选人与 AI 评分**

![候选人列表](assets/ui/screens/3-8-12-candidates.png)

图 3-3-12 候选人列表

![候选人详情抽屉](assets/ui/screens/3-8-13-candidate-resume.png)

图 3-3-13 候选人详情抽屉

![候选人流程](assets/ui/screens/3-8-14-candidate-process.png)

图 3-3-14 候选人流程

![AI 评分详情](assets/ui/screens/3-8-15-ai-screening.png)

图 3-3-15 AI 评分详情

![人才库](assets/ui/screens/3-8-16-talent.png)

图 3-3-16 人才库

**视频面试管理**

![面试安排中心](assets/ui/screens/3-8-17-interviews.png)

图 3-3-17 面试安排中心

![面试详情抽屉](assets/ui/screens/3-8-18-interview-detail.png)

图 3-3-18 面试详情抽屉

![录制回放与存储管理](assets/ui/screens/3-8-20-conference-records.png)

图 3-3-19 录制回放与存储管理

**在线笔试管理**

![笔试管理](assets/ui/screens/3-8-22-exam.png)

图 3-3-20 笔试管理

![监考监控](assets/ui/screens/3-8-23-proctor.png)

图 3-3-21 监考监控

![满意度调研](assets/ui/screens/3-8-26-survey.png)

图 3-3-22 满意度调研

**笔试面试安排中心**

![笔试面试安排中心](assets/ui/screens/3-8-27-send.png)

图 3-3-23 笔试面试安排中心

**Offer 管理**

![Offer 管理](assets/ui/screens/3-8-28-offer.png)

图 3-3-24 Offer 管理

![Offer 详情与审批](assets/ui/screens/3-8-29-offer-approval.png)

图 3-3-25 Offer 详情与审批

**消息与 AI 助手**

![消息中心](assets/ui/screens/3-8-30-messages.png)

图 3-3-26 消息中心

![AI 助手](assets/ui/screens/3-8-31-ai-assistant.png)

图 3-3-27 AI 助手

**系统设置与个人档案**

![系统设置 - 组织架构](assets/ui/screens/3-8-32-settings-org.png)

图 3-3-28 系统设置 - 组织架构

![系统设置 - 用户权限](assets/ui/screens/3-8-33-settings-member.png)

图 3-3-29 系统设置 - 用户权限

![个人档案](assets/ui/screens/3-8-35-profile.png)

图 3-3-30 个人档案

**全局搜索**

![全局搜索](assets/ui/screens/3-8-36-search.png)

图 3-3-31 全局搜索
