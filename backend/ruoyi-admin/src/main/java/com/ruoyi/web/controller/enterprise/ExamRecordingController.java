package com.ruoyi.web.controller.enterprise;

import java.io.File;
import java.util.List;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.support.ResourceRegion;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpRange;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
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
import com.ruoyi.common.exception.ServiceException;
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

    /** 录制文件流式播放（短时签名即凭证，支持 Range 拖动） */
    @Anonymous
    @GetMapping("/recordings/{recordId}/stream")
    public ResponseEntity<?> stream(@PathVariable Long recordId, @RequestParam long exp,
            @RequestParam Long uid, @RequestParam String sig,
            @RequestHeader(value = "Range", required = false) String rangeHeader)
    {
        File file = examRecordingService.resolveRecordingFile(recordId, exp, uid, sig);
        FileSystemResource resource = new FileSystemResource(file);
        if (rangeHeader != null && rangeHeader.startsWith("bytes="))
        {
            try
            {
                List<HttpRange> ranges = HttpRange.parseRanges(rangeHeader);
                if (!ranges.isEmpty())
                {
                    ResourceRegion region = ranges.get(0).toResourceRegion(resource);
                    return ResponseEntity.status(HttpStatus.PARTIAL_CONTENT)
                            .contentType(MediaType.parseMediaType("video/mp4"))
                            .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                            .header(HttpHeaders.CACHE_CONTROL, "private, no-store")
                            .header("X-Content-Type-Options", "nosniff")
                            .body(region);
                }
            }
            catch (IllegalArgumentException ex)
            {
                throw new ServiceException("Range 请求不合法");
            }
        }
        return ResponseEntity.status(HttpStatus.OK)
                .contentType(MediaType.parseMediaType("video/mp4"))
                .header(HttpHeaders.ACCEPT_RANGES, "bytes")
                .header(HttpHeaders.CACHE_CONTROL, "private, no-store")
                .header("X-Content-Type-Options", "nosniff")
                .contentLength(file.length())
                .body(resource);
    }
}
