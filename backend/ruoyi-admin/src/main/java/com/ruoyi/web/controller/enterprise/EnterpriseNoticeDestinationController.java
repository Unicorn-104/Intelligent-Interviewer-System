package com.ruoyi.web.controller.enterprise;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.enterprise.service.EnterpriseNoticeDestinationService;

@PreAuthorize("@ss.hasAnyRoles('admin,biz_1,biz_2,biz_3')")
@RestController
@RequestMapping("/enterprise/system-notices")
public class EnterpriseNoticeDestinationController extends BaseController
{
    @Autowired private EnterpriseNoticeDestinationService destinations;
    @GetMapping("/{messageId}/destination")
    public AjaxResult destination(@PathVariable Long messageId)
    {
        return success(destinations.resolve(getUserId(),messageId));
    }
}
