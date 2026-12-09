package com.ruoyi.web.controller.system;

import com.ruoyi.common.core.domain.model.LoginBody;
import com.ruoyi.common.exception.user.CaptchaException;
import com.ruoyi.common.exception.user.CaptchaExpireException;
import com.ruoyi.framework.web.service.SysLoginService;
import com.ruoyi.framework.web.service.TokenService;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.InOrder;
import org.springframework.test.util.ReflectionTestUtils;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

class CandidateLoginCaptchaTest
{
    private SysLoginController controller;
    private SysLoginService loginService;
    private TokenService tokenService;

    @BeforeEach
    void setUp()
    {
        controller = new SysLoginController();
        loginService = mock(SysLoginService.class);
        tokenService = mock(TokenService.class);
        ReflectionTestUtils.setField(controller, "loginService", loginService);
        ReflectionTestUtils.setField(controller, "tokenService", tokenService);
        when(tokenService.createTokenPair(anyString())).thenReturn(Map.of("token", "test-token"));
    }

    private LoginBody body(String type)
    {
        LoginBody body = new LoginBody();
        body.setLoginType(type);
        body.setAccount("test-candidate");
        body.setPhone("13800000000");
        body.setPassword("test-password");
        body.setSmsCode("123456");
        body.setCode("7");
        body.setUuid("test-challenge");
        return body;
    }

    @Test
    void validatesCaptchaBeforePasswordAuthentication()
    {
        when(loginService.loginByAccountPassword("test-candidate", "test-password")).thenReturn("access");
        assertEquals("test-token", controller.candidateLogin(body("account_password")).get("token"));
        InOrder order = inOrder(loginService, tokenService);
        order.verify(loginService).validateCaptcha("test-candidate", "7", "test-challenge");
        order.verify(loginService).loginByAccountPassword("test-candidate", "test-password");
        order.verify(tokenService).createTokenPair("access");
    }

    @Test
    void validatesCaptchaBeforeConsumingSmsCode()
    {
        when(loginService.loginBySms("13800000000", "123456")).thenReturn("access");
        controller.candidateLogin(body("sms"));
        InOrder order = inOrder(loginService);
        order.verify(loginService).validateCaptcha("13800000000", "7", "test-challenge");
        order.verify(loginService).loginBySms("13800000000", "123456");
    }

    @Test
    void wrongCaptchaDoesNotAuthenticateEitherLoginMode()
    {
        doThrow(new CaptchaException()).when(loginService).validateCaptcha(anyString(), anyString(), anyString());
        assertThrows(CaptchaException.class, () -> controller.candidateLogin(body("account_password")));
        assertThrows(CaptchaException.class, () -> controller.candidateLogin(body("sms")));
        verify(loginService, never()).loginByAccountPassword(any(), any());
        verify(loginService, never()).loginBySms(any(), any());
        verifyNoInteractions(tokenService);
    }

    @Test
    void missingChallengeDoesNotIssueToken()
    {
        LoginBody body = body("account_password");
        body.setCode(null);
        body.setUuid(null);
        doThrow(new CaptchaExpireException()).when(loginService).validateCaptcha("test-candidate", null, null);
        assertThrows(CaptchaExpireException.class, () -> controller.candidateLogin(body));
        verify(loginService, never()).loginByAccountPassword(any(), any());
        verifyNoInteractions(tokenService);
    }

    @Test
    void unknownLoginModeCannotSkipCaptcha()
    {
        assertEquals(500, controller.candidateLogin(body("legacy")).get("code"));
        verifyNoInteractions(loginService, tokenService);
    }

    @Test
    void legacyAppLoginContractRemainsUnchanged()
    {
        when(loginService.loginByAccountPassword("test-candidate", "test-password")).thenReturn("access");
        controller.login(body("account_password"));
        verify(loginService, never()).validateCaptcha(any(), any(), any());
        verify(loginService).loginByAccountPassword("test-candidate", "test-password");
    }
}
