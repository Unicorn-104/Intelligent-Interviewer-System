package com.ruoyi.system.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.concurrent.TimeUnit;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.core.redis.RedisCache;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

/** 邮箱验证码：发送冷却、邮箱规范化与校验消费。 */
@ExtendWith(MockitoExtension.class)
public class EmailCodeServiceTest
{
    @Mock
    private RedisCache redisCache;

    @Mock
    private EmailService emailService;

    @InjectMocks
    private EmailCodeService service;

    @Test
    void sendsEnterpriseRegistrationCodeToNormalizedAddress()
    {
        when(emailService.sendSimpleMail(anyString(), anyString(), anyString())).thenReturn(true);

        service.sendEnterpriseRegistrationCode(" HR@Example.com ");

        ArgumentCaptor<String> code = ArgumentCaptor.forClass(String.class);
        verify(redisCache).setCacheObject(
                eq("enterprise_register_email_code:hr@example.com"), code.capture(), eq(300),
                eq(TimeUnit.SECONDS));
        assertTrue(code.getValue().matches("[0-9]{6}:5"));
        verify(emailService).sendSimpleMail(eq("hr@example.com"), contains("企业入驻"), contains("验证码"));
    }

    @Test
    void rejectsFrequentSends()
    {
        when(redisCache.hasKey("enterprise_register_email_code:hr@example.com:cooldown")).thenReturn(true);

        ServiceException error = assertThrows(ServiceException.class,
                () -> service.sendEnterpriseRegistrationCode("hr@example.com"));

        assertEquals("发送过于频繁，请稍后再试", error.getMessage());
        verify(emailService, never()).sendSimpleMail(anyString(), anyString(), anyString());
    }

    @Test
    void verifiesAndConsumesCorrectCode()
    {
        when(redisCache.getCacheObject("enterprise_register_email_code:hr@example.com"))
                .thenReturn("123456:5");

        service.verifyEnterpriseRegistrationCode("hr@example.com", "123456");

        verify(redisCache).deleteObject("enterprise_register_email_code:hr@example.com");
    }

    @Test
    void decrementsAttemptsOnWrongCode()
    {
        when(redisCache.getCacheObject("enterprise_register_email_code:hr@example.com"))
                .thenReturn("654321:3");
        when(redisCache.getExpire("enterprise_register_email_code:hr@example.com")).thenReturn(120L);

        ServiceException error = assertThrows(ServiceException.class,
                () -> service.verifyEnterpriseRegistrationCode("hr@example.com", "123456"));

        assertEquals("邮箱验证码错误", error.getMessage());
        verify(redisCache).setCacheObject("enterprise_register_email_code:hr@example.com",
                "654321:2", 120, TimeUnit.SECONDS);
    }

    @Test
    void rejectsInvalidEmailFormat()
    {
        ServiceException error = assertThrows(ServiceException.class,
                () -> service.sendEnterpriseRegistrationCode("not-email"));

        assertTrue(error.getMessage().contains("有效邮箱"));
    }
}
