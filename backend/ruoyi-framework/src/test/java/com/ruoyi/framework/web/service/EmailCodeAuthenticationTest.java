package com.ruoyi.framework.web.service;

import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.AfterEach;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.core.domain.entity.SysRole;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.service.EmailService;
import com.ruoyi.system.service.ISysConfigService;
import com.ruoyi.system.service.ISysUserService;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class EmailCodeAuthenticationTest
{
    private static final String EMAIL = "candidate@example.test";

    @Test
    @SuppressWarnings("unchecked")
    void registrationAndLoginUseSeparateCodeAndCooldownKeys()
    {
        StringRedisTemplate redis = mock(StringRedisTemplate.class);
        ValueOperations<String, String> values = mock(ValueOperations.class);
        EmailService mail = mock(EmailService.class);
        when(redis.opsForValue()).thenReturn(values);
        when(values.setIfAbsent(anyString(), eq("1"), eq(Duration.ofMinutes(1)))).thenReturn(true);
        when(mail.sendSimpleMail(eq(EMAIL), anyString(), anyString())).thenReturn(true);
        when(redis.execute(any(RedisScript.class), anyList(), eq("123456"))).thenReturn(1L);

        RegistrationEmailCodeService service = new RegistrationEmailCodeService(redis, mail);
        service.send(EMAIL);
        service.sendLoginCode(EMAIL);
        service.verify(EMAIL, "123456");
        service.verifyLoginCode(EMAIL, "123456");

        for (String key : List.of("registration_email_code:" + EMAIL, "login_email_code:" + EMAIL))
        {
            verify(values).setIfAbsent(key + ":cooldown", "1", Duration.ofMinutes(1));
            verify(values).set(eq(key), matches("[0-9]{6}:5"), eq(Duration.ofMinutes(5)));
            verify(redis).execute(any(RedisScript.class), eq(List.of(key)), eq("123456"));
        }
    }

    @AfterEach
    void clearRequestContext()
    {
        RequestContextHolder.resetRequestAttributes();
    }

    @Test
    void restrictsLoginMailAndTokenToActiveEmailCandidates()
    {
        RequestContextHolder.setRequestAttributes(new ServletRequestAttributes(new MockHttpServletRequest()));
        SysLoginService service = new SysLoginService();
        ISysConfigService config = mock(ISysConfigService.class);
        ISysUserService users = mock(ISysUserService.class);
        RegistrationEmailCodeService codes = mock(RegistrationEmailCodeService.class);
        TokenService tokens = mock(TokenService.class);
        ReflectionTestUtils.setField(service, "configService", config);
        ReflectionTestUtils.setField(service, "userService", users);
        ReflectionTestUtils.setField(service, "emailCodeService", codes);
        ReflectionTestUtils.setField(service, "tokenService", tokens);
        when(config.selectConfigByKey("sys.login.blackIPList")).thenReturn("");
        SysUser user = new SysUser(101L);
        user.setEmail(EMAIL);
        user.setStatus("0");
        user.setDelFlag("0");
        SysRole role = new SysRole(8L);
        role.setStatus("0");
        role.setRoleKey("biz_4");
        user.setRoles(List.of(role));
        when(users.selectUserByUserName(EMAIL)).thenReturn(user);

        service.sendCandidateLoginEmailCode(EMAIL);
        verifyNoInteractions(codes);
        assertThrows(ServiceException.class, () -> service.loginCandidateByEmailCode(EMAIL, "123456"));
        verifyNoInteractions(tokens);

        user.setUserIdentityType(1);
        service.sendCandidateLoginEmailCode(" Candidate@Example.Test ");
        verify(codes).sendLoginCode(EMAIL);
        doThrow(new ServiceException("invalid")).when(codes).verifyLoginCode(EMAIL, "987654");
        assertThrows(ServiceException.class, () -> service.loginCandidateByEmailCode(EMAIL, "987654"));
        verifyNoInteractions(tokens);
    }
}
