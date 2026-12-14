package com.ruoyi.system.service.storage;

import java.io.IOException;
import java.io.InputStream;

/**
 * 可随机读取的录制文件源，屏蔽本地文件与对象存储差异。
 */
public interface RecordingSource
{
    /** 文件总字节数，必须大于 0 */
    long length();

    /**
     * 打开指定闭区间的读取流。
     *
     * @param startInclusive 起始字节（含）
     * @param endInclusive   结束字节（含）
     */
    InputStream open(long startInclusive, long endInclusive) throws IOException;
}
