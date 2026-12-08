package com.ruoyi.web.controller.enterprise;

import java.io.File;
import java.io.IOException;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.util.List;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpRange;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.annotation.Anonymous;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.enterprise.service.IExamRecordingService;

/**
 * 企业端 - 在线笔试录制回放（录制状态查询 + 签名流式播放）
 *
 * <p>录制文件不暴露物理路径：渠道播放使用短时签名 URL，支持 HTTP Range 拖动。</p>
 *
 * @author enterprise
 */
@RestController
@RequestMapping("/enterprise/exam")
public class ExamRecordingController extends BaseController
{
    @Autowired
    private IExamRecordingService examRecordingService;

    /** 考试记录录制状态与回放地址（每次打开详情重新签发） */
    @PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
    @GetMapping("/records/{recordId}/recording")
    public AjaxResult recording(@PathVariable("recordId") Long recordId)
    {
        return success(examRecordingService.recordingInfo(getUserId(), recordId));
    }

    /**
     * 录制文件流式播放（短时签名即凭证，支持 Range 拖动）
     *
     * <p>直接写响应流而非返回 ResourceRegion：本项目 MVC 未注册支持 video/mp4 的
     * ResourceRegion 转换器，返回 ResourceRegion 会抛 HttpMessageNotWritableException。</p>
     */
    @Anonymous
    @GetMapping("/recordings/{recordId}/stream")
    public void stream(@PathVariable Long recordId, @RequestParam long exp,
            @RequestParam Long uid, @RequestParam String sig,
            @RequestHeader(value = "Range", required = false) String rangeHeader,
            HttpServletResponse response) throws IOException
    {
        File file = examRecordingService.resolveRecordingFile(recordId, exp, uid, sig);
        long length = file.length();
        long start = 0L;
        long end = length - 1;
        boolean partial = false;
        if (rangeHeader != null && rangeHeader.startsWith("bytes="))
        {
            try
            {
                List<HttpRange> ranges = HttpRange.parseRanges(rangeHeader);
                if (!ranges.isEmpty())
                {
                    HttpRange range = ranges.get(0);
                    start = range.getRangeStart(length);
                    end = range.getRangeEnd(length);
                    partial = true;
                }
            }
            catch (IllegalArgumentException ex)
            {
                response.sendError(HttpServletResponse.SC_REQUESTED_RANGE_NOT_SATISFIABLE);
                return;
            }
        }
        long contentLength = end - start + 1;
        response.setStatus(partial ? HttpServletResponse.SC_PARTIAL_CONTENT : HttpServletResponse.SC_OK);
        response.setContentType("video/mp4");
        response.setHeader(HttpHeaders.ACCEPT_RANGES, "bytes");
        response.setHeader(HttpHeaders.CACHE_CONTROL, "private, no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        if (partial)
        {
            response.setHeader(HttpHeaders.CONTENT_RANGE, "bytes " + start + "-" + end + "/" + length);
        }
        response.setContentLengthLong(contentLength);
        OutputStream out = response.getOutputStream();
        try (RandomAccessFile raf = new RandomAccessFile(file, "r"))
        {
            raf.seek(start);
            byte[] buffer = new byte[8192];
            long remaining = contentLength;
            while (remaining > 0)
            {
                int toRead = (int) Math.min(buffer.length, remaining);
                int read = raf.read(buffer, 0, toRead);
                if (read == -1)
                {
                    break;
                }
                out.write(buffer, 0, read);
                remaining -= read;
            }
            out.flush();
        }
    }
}
