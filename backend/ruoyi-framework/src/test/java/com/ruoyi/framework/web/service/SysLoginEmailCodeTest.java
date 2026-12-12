package com.ruoyi.framework.web.service;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.List;
import com.ruoyi.common.core.domain.entity.SysRole;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.system.service.EmailCodeService;
import com.ruoyi.system.service.ISysConfigService;
import com.ruoyi.system.service.ISysUserService;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

/** 企业邮箱验证码登录只允许企业身份，候选人邮箱不发送验证码。 */
@ExtendWith(MockitoExtension.class)
public class SysLoginEmailCodeTest
{
    @Mock
    private TokenService tokenService;

    @Mock
    private AuthenticationManager authenticationManager;

    @Mock
    private ISysUserService userService;

    @Mock
    private ISysConfigService configService;

    @Mock
    private SmsCodeService smsCodeService;

    @Mock
    private SysPermissionService permissionService;

    @Mock
    private EmailCodeService emailCodeService;

    @InjectMocks
    private SysLoginService loginService;

    @BeforeEach
    void allowIp()
    {
        RequestContextHolder.setRequestAttributes(
                new ServletRequestAttributes(new MockHttpServletRequest()));
        when(configService.selectConfigByKey("sys.login.blackIPList")).thenReturn("");
    }

    @AfterEach
    void clearRequest()
    {
        RequestContextHolder.resetRequestAttributes();
    }

    @Test
    void sendsCodeForEnterpriseAccount()
    {
        when(userService.selectUserByEmail("hr@example.com"))
                .thenReturn(user(2, "biz_1"));

        loginService.sendEnterpriseLoginEmailCode("HR@Example.com");

        verify(emailCodeService).sendLoginCode("hr@example.com");
    }

    @Test
    void doesNotSendCodeForCandidateAccount()
    {
        when(userService.selectUserByEmail("candidate@example.com"))
                .thenReturn(user(1, "biz_4"));

        loginService.sendEnterpriseLoginEmailCode("candidate@example.com");

        verify(emailCodeService, never()).sendLoginCode(any());
    }

    private SysUser user(int identityType, String roleKey)
    {
        SysUser user = new SysUser();
        user.setUserId(9L);
        user.setUserName("synthetic");
        user.setEmail("hr@example.com");
        user.setUserIdentityType(identityType);
        user.setStatus("0");
        user.setDelFlag("0");
        SysRole role = new SysRole();
        role.setRoleKey(roleKey);
        user.setRoles(List.of(role));
        return user;
    }
}
