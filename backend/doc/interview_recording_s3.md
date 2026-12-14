# 面试录制保存到 MinIO（默认）

## 方案

面试录制的存储与业务文件存储解耦，默认写入 MinIO：

- 默认 `app.recording.storage.provider=s3`，LiveKit Egress 直接上传 MP4 到 MinIO，不写 Egress 容器本地 `/out`。
- 这样服务器重启、容器重建都不会丢录像。
- 对象 key：`recordings/{companyId}/{yyyy}/{MM}/{dd}/REC-<日期>-<场次ID>-<序号>.mp4`。
- 数据库 `t_int_recording`：
  - `rcd_storage=s3`
  - `rcd_object_key=recordings/...`
  - `rcd_url=s3:recruit-files/recordings/...`
- 回放、下载、ASR 都通过后端 S3 客户端读取，不需要再挂载 Egress 的 `/out`。
- 桶保持私有；客户端仍使用 `/system/conference/recordings/{id}/stream` 短时签名地址。

只有 Egress 不支持 S3 或本地调试时，才显式设置 `APP_RECORDING_STORAGE_PROVIDER=local` 回退本地。

## 后端环境变量

```ini
APP_STORAGE_PROVIDER=s3
APP_STORAGE_S3_ENDPOINT=http://minio:9000
APP_STORAGE_S3_BUCKET=recruit-files
APP_STORAGE_S3_ACCESS_KEY=<MINIO_ACCESS_KEY>
APP_STORAGE_S3_SECRET_KEY=<MINIO_ROOT_PASSWORD>
APP_STORAGE_S3_REGION=us-east-1
APP_STORAGE_S3_PATH_STYLE=true
# 录像也使用 MinIO；默认值已是 s3，显式写出便于核对
APP_RECORDING_STORAGE_PROVIDER=s3
# 可选：长面试下载转写较慢时调大，默认 300 秒
APP_STORAGE_S3_TIMEOUT_SECONDS=300
```

- 后端与 MinIO 同在 `p14` 网络：endpoint 用 `http://minio:9000`。
- 后端在宿主机/其他网络：改成 `http://192.168.100.3:1262`。
- `APP_STORAGE_*` 优先，旧 `FILE_STORAGE_*` 仍兼容。

Egress 与 MinIO 不在同一 Docker 网络时，额外配置 Egress 可访问的地址：

```ini
LIVEKIT_EGRESS_S3_ENDPOINT=http://192.168.100.3:1262
```

同网络（`p14`）时可留空，复用 `APP_STORAGE_S3_ENDPOINT` 的 `http://minio:9000`。

S3 录制复用后端已有的 S3 客户端，因此必须保留上面的 `APP_STORAGE_*` 配置。Egress 的 S3 参数由后端每次起录时下发，不需要改 `egress.yaml`；改完后端环境变量必须重启后端。

## 数据库迁移

新 JAR 会读取 `rcd_storage`、`rcd_object_key`，部署前先执行：

```bash
mysql -h 192.168.100.3 -P 1260 -u recruit_agent -p recruit_agent \
  < backend/doc/migration_interview_recording_s3_20261214.sql
```

迁移只加列和索引，不改历史数据；旧记录仍是 `rcd_storage=local`，不搬迁，此前 0 字节录制无法恢复。

## 验证

1. 开始一场面试录制，确认 `t_int_recording` 新记录：
   - `rcd_storage=s3`
   - `rcd_object_key=recordings/...`
   - `rcd_url=s3:recruit-files/...`
2. MinIO 控制台或 `mc ls` 查看 `recruit-files/recordings/` 下存在 MP4 且大小正常。
3. 重启后端或服务器后再次回放，录像仍可访问。
4. E-App 回放能拖动进度条；`rcd_size_bytes` 由 Egress Webhook 或 HEAD 回填。
5. 面试结束后的 ASR 报告能读取同一对象，不再报 `RECORDING_NOT_READY`。

## 本地回退（不推荐）

只有 Egress 不支持 S3 时才这样配：

```ini
APP_RECORDING_STORAGE_PROVIDER=local
```

此时 Egress 输出 `/out`，必须保证 `/out` 挂载到宿主机持久目录，后端按 `/profile/upload/recording/...` 读取；否则服务器重启后录像仍会丢失。

## 注意

- `APP_STORAGE_PROVIDER=s3` 是业务文件开关，切换后历史本地文件不会自动迁移；需要全量切换时先用 `mc mirror` 灌桶，否则旧附件会 404。
- MinIO S3 API 端口是 `1262 → 9000`；控制台 `1263 → 9001` 不要填到 `APP_STORAGE_S3_ENDPOINT`。
- 当前生产 Egress 若版本过旧、不支持 `file_outputs[].s3`，需要先升级 Egress；升级前只能临时使用本地回退。
- 旧 `local` 录像不会自动搬进 MinIO；需要保留就手工迁移，0 字节文件无法恢复。
