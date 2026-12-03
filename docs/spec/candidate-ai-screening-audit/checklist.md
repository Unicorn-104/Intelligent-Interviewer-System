# 候选人与 AI 评分整改 Checklist

## 代码与构建

- [x] 后端 `mvn -pl ruoyi-system,ruoyi-admin -am -DskipTests compile` 通过
- [x] `ScreeningServiceImplTest` 26 项通过（含新增归属校验、人工评分回填）
- [x] `ScreeningControllerTest` 5 项通过（同步入口已改异步委托）
- [x] 企业端 `npm run build:prod` 通过

## 功能验证

- [x] 复核/人工评分请求体包含 `applicationId`，缺失时前端拦截
- [x] 后端复核按 `company + position + candidate + applicationId` 精确校验
- [x] 人工评分结果回填 `totalScore`，可进入「已评分」
- [x] 「未AI评分」口径统一为 `app_status in (0,1)`
- [x] 投递终止/批量流转校验企业归属
- [x] 招呼语按 `grt_position_id → pos_company_id` 企业隔离
- [x] CSV 导出公式注入转义

## 数据与安全

- [x] DB 级校验：`countOwnedApplicationById` 本企业=1、跨候选人=0
- [x] DB 级校验：`countOwnedApplicationByCompany` 本企业=1、跨企业=0
- [x] DB 级校验：招呼语企业隔离 SQL 正常执行
- [x] DB 级校验：未评分 `in (0,1)` 口径 SQL 正常执行
- [x] 本次验证仅只读查询 + Mock 单测，未写入测试数据，无需清理

## 待人工/上线后

- [ ] 企业端浏览器手工链路验收（发起初筛 → 复核 → 人工评分 → 列表状态）
- [ ] 上线后监控与 24h 观察（G3/G5）
