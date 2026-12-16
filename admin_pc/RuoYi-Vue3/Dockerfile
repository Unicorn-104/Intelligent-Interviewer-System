# =====================================================================
# 管理端（A-PC）多阶段构建：Node 20 构建 → Nginx 托管静态产物
# =====================================================================

# ---------- 阶段一：构建 ----------
FROM node:20-alpine AS builder

WORKDIR /app

# 先复制依赖清单并安装，让 npm 依赖下载单独成为一层缓存：
# 源码不变时重复构建命中缓存层，无需重新安装依赖
COPY package*.json ./
# 使用国内镜像源加速 npm 安装
RUN npm install --registry=https://registry.npmmirror.com

# 复制源码并执行生产构建（读取 .env.production，VITE_APP_BASE_API=/prod-api）
COPY . .
RUN npm run build:prod

# ---------- 阶段二：运行 ----------
FROM nginx:1.26-alpine

# 时区
ENV TZ=Asia/Shanghai

# 拷贝构建产物到 Nginx 站点根目录
COPY --from=builder /app/dist /usr/share/nginx/html
# 覆盖 Nginx 默认站点配置（SPA 回退 + /prod-api 反向代理）
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80

# =====================================================================
# 文件作用：构建 admin-pc 管理端前端镜像。
# 本地命令：
#   cd admin_pc/RuoYi-Vue3
#   docker build -t admin-pc:latest .
# 服务器命令：镜像 docker load 后由根目录 docker-compose up -d 启动（映射 80 端口）。
# =====================================================================
