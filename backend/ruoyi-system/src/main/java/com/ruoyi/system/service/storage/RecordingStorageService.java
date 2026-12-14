package com.ruoyi.system.service.storage;

import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import com.ruoyi.common.config.RuoYiConfig;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.system.config.FileStorageProperties;
import com.ruoyi.system.config.RecordingStorageProperties;
import software.amazon.awssdk.core.exception.SdkException;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectRequest;
import software.amazon.awssdk.services.s3.model.HeadObjectResponse;
import software.amazon.awssdk.services.s3.model.S3Exception;

/**
 * 面试录制存储：默认 S3 兼容对象存储（MinIO / RustFS），可选本地磁盘。
 *
 * <p>录制存储与业务文件存储相互独立：默认 {@code app.recording.storage.provider=s3}，
 * Egress 直接上传对象存储，服务器重启不会丢失录像；只有显式改为 {@code local} 才写本地磁盘。</p>
 */
@Component
public class RecordingStorageService
{
    /** 明确的“对象尚未生成”错误码，供报告等待逻辑重试。 */
    public static final int NOT_FOUND_CODE = 404;

    private static final String S3_PREFIX = "s3:";
    private static final String LOCAL_ROOT = "upload/recording/";
    private static final String EGRESS_OUTPUT_ROOT = "/out";

    /** 只允许本服务生成的对象命名，避免数据库引用被篡改后读取任意对象。 */
    private static final Pattern OBJECT_KEY = Pattern.compile(
            "recordings/[0-9]+/\\d{4}/\\d{2}/\\d{2}/REC-\\d{8}-\\d{3,}-\\d{2,}\\.mp4");

    private final FileStorageProperties properties;
    private final RecordingStorageProperties recordingProperties;
    private final ObjectProvider<S3Client> clients;

    /** Egress 容器访问 MinIO 的地址；为空时复用后端 S3 endpoint。 */
    @Value("${livekit.egress-s3-endpoint:}")
    private String egressS3Endpoint;

    public RecordingStorageService(FileStorageProperties properties,
            RecordingStorageProperties recordingProperties, ObjectProvider<S3Client> clients)
    {
        this.properties = properties;
        this.recordingProperties = recordingProperties;
        this.clients = clients;
    }

    public boolean s3Enabled()
    {
        return recordingProperties.getProvider() == RecordingStorageProperties.Provider.S3;
    }

    /**
     * 生成一条录制记录的存储目标。默认 S3：Egress 直接上传对象，数据库保存
     * {@code s3:recruit-files/recordings/...}；显式改为 local 后才写
     * {@code /out/...} 和 {@code /profile/upload/recording/...}。
     */
    public Target createTarget(Long companyId, String datePath, String fileName)
    {
        if (companyId == null || companyId <= 0)
        {
            throw new ServiceException("面试场次缺少企业信息，无法选择录制存储");
        }
        if (datePath == null || !datePath.matches("\\d{4}/\\d{2}/\\d{2}"))
        {
            throw new ServiceException("录制日期路径无效");
        }
        if (fileName == null || !fileName.matches("[A-Za-z0-9._-]+\\.mp4"))
        {
            throw new ServiceException("录制文件名无效");
        }
        if (!s3Enabled())
        {
            String reference = Constants.RESOURCE_PREFIX + "/" + LOCAL_ROOT + datePath + "/" + fileName;
            return new Target("local", reference, null, EGRESS_OUTPUT_ROOT + "/" + datePath + "/" + fileName, null);
        }
        String key = "recordings/" + companyId + "/" + datePath + "/" + fileName;
        String reference = S3_PREFIX + properties.getS3().getBucket() + "/" + key;
        return new Target("s3", reference, key, key, egressS3());
    }

    /** 当前配置下 Egress 上传 S3 所需的参数；本地模式返回 null。 */
    public Map<String, Object> egressS3()
    {
        if (!s3Enabled())
        {
            return null;
        }
        if (properties.getProvider() != FileStorageProperties.Provider.S3)
        {
            throw new ServiceException("录像 S3 模式需要同时启用 APP_STORAGE_PROVIDER=s3");
        }
        FileStorageProperties.S3 s3 = properties.getS3();
        Map<String, Object> value = new LinkedHashMap<>();
        value.put("access_key", s3.getAccessKey());
        value.put("secret", s3.getSecretKey());
        value.put("region", s3.getRegion());
        value.put("endpoint", StringUtils.isNotEmpty(egressS3Endpoint) ? egressS3Endpoint : s3.getEndpoint());
        value.put("bucket", s3.getBucket());
        value.put("force_path_style", s3.isPathStyle());
        return value;
    }

    public boolean isS3Reference(String reference)
    {
        if (reference == null || !reference.startsWith(S3_PREFIX))
        {
            return false;
        }
        try
        {
            location(reference);
            return true;
        }
        catch (ServiceException error)
        {
            return false;
        }
    }

    /** 读取对象长度；对象尚未生成时抛出 code=404 的业务异常。 */
    public long length(String reference)
    {
        if (!isS3Reference(reference))
        {
            File file = localFile(reference);
            return file.length();
        }
        String[] location = location(reference);
        try
        {
            HeadObjectResponse head = client().headObject(HeadObjectRequest.builder()
                    .bucket(location[0]).key(location[1]).build());
            Long length = head.contentLength();
            return length == null ? 0L : length;
        }
        catch (S3Exception error)
        {
            if (error.statusCode() == NOT_FOUND_CODE)
            {
                throw new ServiceException("录制文件尚未生成", NOT_FOUND_CODE);
            }
            throw new ServiceException("对象存储暂时无法访问");
        }
        catch (SdkException error)
        {
            throw new ServiceException("对象存储暂时无法访问");
        }
    }

    /** 打开可随机读取的录制源，供 HTTP Range 播放/下载。 */
    public RecordingSource open(String reference)
    {
        if (!isS3Reference(reference))
        {
            File file = localFile(reference);
            long length = file.length();
            if (length <= 0)
            {
                throw new ServiceException("录制文件不存在或不可访问", NOT_FOUND_CODE);
            }
            return new RecordingSource()
            {
                @Override
                public long length()
                {
                    return length;
                }

                @Override
                public InputStream open(long startInclusive, long endInclusive) throws IOException
                {
                    FileInputStream input = new FileInputStream(file);
                    try
                    {
                        input.getChannel().position(startInclusive);
                        return input;
                    }
                    catch (IOException error)
                    {
                        input.close();
                        throw error;
                    }
                }
            };
        }

        String[] location = location(reference);
        long length = length(reference);
        if (length <= 0)
        {
            throw new ServiceException("录制文件尚未生成", NOT_FOUND_CODE);
        }
        return new RecordingSource()
        {
            @Override
            public long length()
            {
                return length;
            }

            @Override
            public InputStream open(long startInclusive, long endInclusive) throws IOException
            {
                if (startInclusive < 0 || endInclusive < startInclusive || endInclusive >= length)
                {
                    throw new IOException("录制文件 Range 无效");
                }
                try
                {
                    return client().getObject(GetObjectRequest.builder()
                            .bucket(location[0]).key(location[1])
                            .range("bytes=" + startInclusive + "-" + endInclusive)
                            .build());
                }
                catch (SdkException error)
                {
                    throw new IOException("对象存储读取失败", error);
                }
            }
        };
    }

    /**
     * 下载到本地临时文件，供 SenseVoice 等只接受 File 的组件使用。
     * 调用方负责删除返回的临时文件；本地模式直接返回原文件。
     */
    public File materialize(String reference)
    {
        if (!isS3Reference(reference))
        {
            File file = localFile(reference);
            if (!file.isFile() || file.length() <= 0)
            {
                throw new ServiceException("录制文件不存在或不可访问", NOT_FOUND_CODE);
            }
            return file;
        }
        long length = length(reference);
        if (length <= 0)
        {
            throw new ServiceException("录制文件尚未生成", NOT_FOUND_CODE);
        }
        Path temp = null;
        try
        {
            temp = Files.createTempFile("interview-recording-", ".mp4");
            try (InputStream input = open(reference).open(0, length - 1))
            {
                Files.copy(input, temp, StandardCopyOption.REPLACE_EXISTING);
            }
            return temp.toFile();
        }
        catch (IOException error)
        {
            if (temp != null)
            {
                try
                {
                    Files.deleteIfExists(temp);
                }
                catch (IOException ignored)
                {
                }
            }
            throw new ServiceException("录制文件下载失败，请稍后重试");
        }
    }

    private File localFile(String reference)
    {
        String prefix = Constants.RESOURCE_PREFIX + "/";
        if (reference == null || !reference.startsWith(prefix + LOCAL_ROOT))
        {
            throw new ServiceException("录制文件地址无效");
        }
        File profile = new File(RuoYiConfig.getProfile());
        File file = new File(profile, reference.substring(prefix.length()));
        try
        {
            File root = new File(profile, LOCAL_ROOT);
            if (!file.getCanonicalPath().startsWith(root.getCanonicalPath() + File.separator))
            {
                throw new ServiceException("录制文件地址无效");
            }
            return file;
        }
        catch (IOException error)
        {
            throw new ServiceException("录制文件读取失败");
        }
    }

    private String[] location(String reference)
    {
        if (reference == null || !reference.startsWith(S3_PREFIX))
        {
            throw new ServiceException("对象文件引用无效");
        }
        String body = reference.substring(S3_PREFIX.length());
        int slash = body.indexOf('/');
        if (slash <= 0 || slash == body.length() - 1)
        {
            throw new ServiceException("对象文件引用无效");
        }
        String bucket = body.substring(0, slash);
        String key = body.substring(slash + 1);
        if (!bucket.equals(properties.getS3().getBucket()) || !OBJECT_KEY.matcher(key).matches())
        {
            throw new ServiceException("对象文件引用无效");
        }
        return new String[] { bucket, key };
    }

    private S3Client client()
    {
        S3Client client = clients.getIfAvailable();
        if (client == null)
        {
            throw new ServiceException("对象存储未启用，无法访问录制文件");
        }
        return client;
    }

    /** 一条录制记录的存储目标。 */
    public record Target(String storage, String reference, String objectKey,
            String egressPath, Map<String, Object> egressS3)
    {
    }
}
