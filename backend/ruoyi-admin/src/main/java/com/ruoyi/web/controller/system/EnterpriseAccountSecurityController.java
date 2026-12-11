package com.ruoyi.web.controller.system;

import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.common.core.domain.model.LoginUser;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.framework.web.service.TokenService;
import com.ruoyi.system.service.EnterpriseAccountSecurityService;

/**
 * 企业账号安全：邮箱绑定。
 *
 * @author ruoyi
 */
@RestController
@RequestMapping("/system/enterprise/account")
public class EnterpriseAccountSecurityController extends BaseController
{
    @Autowired
    private EnterpriseAccountSecurityService securityService;

    @Autowired
    private TokenService tokenService;

    @GetMapping("/security")
    public AjaxResult security()
    {
        return success(securityService.security(getUserId()));
    }

    @PostMapping("/email/code")
    public AjaxResult sendEmailCode(@RequestBody Map<String, String> body)
    {
        securityService.sendBindCode(getUserId(), body == null ? null : body.get("email"));
        return success("验证码已发送，请查收邮箱");
    }

    @PutMapping("/email")
    public AjaxResult bindEmail(@RequestBody Map<String, String> body)
    {
        String email = securityService.bindEmail(getUserId(),
                body == null ? null : body.get("email"),
                body == null ? null : body.get("emailCode"));
        LoginUser loginUser = SecurityUtils.getLoginUser();
        if (loginUser != null && loginUser.getUser() != null)
        {
            loginUser.getUser().setEmail(email);
            tokenService.setLoginUser(loginUser);
        }
        return success("邮箱绑定成功");
    }
}
