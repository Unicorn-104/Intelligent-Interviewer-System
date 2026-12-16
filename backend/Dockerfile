# =====================================================================
# 后端多阶段构建：Maven 3.9 + JDK 17 构建 → eclipse-temurin:17-jre 运行
# =====================================================================

# ---------- 阶段一：构建 ----------
FROM maven:3.9-eclipse-temurin-17 AS builder

WORKDIR /build

# 先只复制各模块的 pom.xml，让依赖下载单独成为一层缓存
COPY pom.xml ./
COPY ruoyi-admin/pom.xml     ./ruoyi-admin/
COPY ruoyi-common/pom.xml    ./ruoyi-common/
COPY ruoyi-framework/pom.xml ./ruoyi-framework/
COPY ruoyi-system/pom.xml    ./ruoyi-system/
COPY ruoyi-quartz/pom.xml    ./ruoyi-quartz/
COPY ruoyi-generator/pom.xml ./ruoyi-generator/

# 提前下载 Maven 依赖
RUN mvn -B dependency:go-offline

# 复制源码并打包
COPY . .
RUN mvn -B clean package -Dmaven.test.skip=true

# ---------- 阶段二：运行 ----------
FROM eclipse-temurin:17-jre

# 导入宝塔自签名证书到 Java truststore
COPY baota_root.pem /usr/local/share/ca-certificates/baota_root.crt
RUN update-ca-certificates && \
    keytool -importcert -trustcacerts -noprompt \
        -keystore $JAVA_HOME/lib/security/cacerts \
        -storepass changeit \
        -alias baota_root \
        -file /usr/local/share/ca-certificates/baota_root.crt

# 装 Tesseract OCR 运行库（Tess4J 需要本地 libtesseract）
RUN apt-get update || true && \
    sed -i 's|http://archive.ubuntu.com|https://mirrors.aliyun.com|g; s|http://security.ubuntu.com|https://mirrors.aliyun.com|g' /etc/apt/sources.list* 2>/dev/null || true && \
    apt-get update && apt-get install -y \
    tesseract-ocr \
    libtesseract5 \
    && rm -rf /var/lib/apt/lists/*

# 时区
ENV TZ=Asia/Shanghai
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo "$TZ" > /etc/timezone

# 创建上传目录
RUN mkdir -p /home/ruoyi/uploadPath

# 拷贝 fat jar
COPY --from=builder /build/ruoyi-admin/target/ruoyi-admin.jar /app/ruoyi-admin.jar

# 拷贝外部配置目录（Spring Boot 会读 jar 同目录下的 config/）
COPY config/ /app/config/

WORKDIR /app

EXPOSE 8080

ENTRYPOINT ["java", "-Xmx512m", "-Xms256m", "-Djava.security.egd=file:/dev/./urandom", "-jar", "/app/ruoyi-admin.jar", "--spring.profiles.active=druid,docker"]