package com.ruoyi.web.controller.system;

import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.system.service.IImCallService;

/**
 * IM 一对一语音/视频通话接口。
 *
 * 与面试场次、岗位、候选人流程完全解耦，仅按聊天会话双方控制权限。
 */
@RestController
@RequestMapping("/system/im/calls")
public class ImCallController extends BaseController
{
    @Autowired
    private IImCallService callService;

    @PostMapping
    public AjaxResult start(@RequestBody Map<String, Object> body)
    {
        Long peerId = longValue(body == null ? null : body.get("peerId"));
        Integer mediaType = intValue(body == null ? null : body.get("mediaType"));
        return success(callService.startCall(getUserId(), peerId, mediaType));
    }

    @GetMapping("/incoming")
    public AjaxResult incoming()
    {
        Map<String, Object> call = callService.selectIncomingCall(getUserId());
        return call == null ? success() : success(call);
    }

    @GetMapping("/{callId}")
    public AjaxResult detail(@PathVariable Long callId)
    {
        return success(callService.getCall(getUserId(), callId));
    }

    @PostMapping("/{callId}/accept")
    public AjaxResult accept(@PathVariable Long callId)
    {
        return success(callService.acceptCall(getUserId(), callId));
    }

    @PostMapping("/{callId}/reject")
    public AjaxResult reject(@PathVariable Long callId)
    {
        return success(callService.rejectCall(getUserId(), callId));
    }

    @PostMapping("/{callId}/cancel")
    public AjaxResult cancel(@PathVariable Long callId)
    {
        return success(callService.cancelCall(getUserId(), callId));
    }

    @PostMapping("/{callId}/end")
    public AjaxResult end(@PathVariable Long callId)
    {
        return success(callService.endCall(getUserId(), callId));
    }

    @GetMapping("/{callId}/token")
    public AjaxResult token(@PathVariable Long callId)
    {
        return success(callService.issueCallToken(getUserId(), callId));
    }

    private Long longValue(Object value)
    {
        if (value == null) return null;
        try
        {
            return Long.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ex)
        {
            return null;
        }
    }

    private Integer intValue(Object value)
    {
        if (value == null) return null;
        try
        {
            return Integer.valueOf(String.valueOf(value));
        }
        catch (NumberFormatException ex)
        {
            return null;
        }
    }
}
