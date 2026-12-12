package com.ruoyi.system.service;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.exception.ServiceException;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

/** 企业绑定邮箱：验证码通过后写入当前账号，邮箱冲突提前拒绝。 */
@ExtendWith(MockitoExtension.class)
public class EnterpriseAccountSecurityServiceTest
{
    @Mock
    private ISysUserService userService;

    @Mock
    private EmailCodeService emailCodeService;

    @InjectMocks
    private EnterpriseAccountSecurityService service;

    @Test
    void bindsEmailAfterVerifyingCode()
    {
        SysUser current = new SysUser();
        current.setUserId(7L);
        current.setUserName("hr-admin");
        when(userService.selectUserById(7L)).thenReturn(current);
        when(userService.selectUserByEmail("new@example.com")).thenReturn(null);
        when(userService.updateUserProfile(any(SysUser.class))).thenReturn(1);

        String email = service.bindEmail(7L, " NEW@Example.com ", "123456");

        assertEquals("new@example.com", email);
        verify(emailCodeService).verifyBindCode("new@example.com", "123456");
        ArgumentCaptor<SysUser> update = ArgumentCaptor.forClass(SysUser.class);
        verify(userService).updateUserProfile(update.capture());
        assertEquals(7L, update.getValue().getUserId());
        assertEquals("new@example.com", update.getValue().getEmail());
    }

    @Test
    void rejectsEmailOwnedByAnotherAccount()
    {
        SysUser current = new SysUser();
        current.setUserId(7L);
        SysUser owner = new SysUser();
        owner.setUserId(8L);
        when(userService.selectUserById(7L)).thenReturn(current);
        when(userService.selectUserByEmail("used@example.com")).thenReturn(owner);

        ServiceException error = assertThrows(ServiceException.class,
                () -> service.sendBindCode(7L, "used@example.com"));

        assertEquals("该邮箱已被其他账号绑定", error.getMessage());
        verify(emailCodeService, never()).sendBindCode(any());
    }
}
