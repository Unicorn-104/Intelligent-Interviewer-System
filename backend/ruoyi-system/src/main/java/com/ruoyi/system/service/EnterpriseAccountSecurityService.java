package com.ruoyi.system.service;

import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.StringUtils;

/**
 * 企业账号安全：绑定邮箱、读取邮箱绑定状态。
 *
 * <p>绑定邮箱必须通过邮箱验证码校验，不依赖当前密码。</p>
 *
 * @author ruoyi
 */
@Service
public class EnterpriseAccountSecurityService
{
    @Autowired
    private ISysUserService userService;

    @Autowired
    private EmailCodeService emailCodeService;

    public Map<String, Object> security(Long userId)
    {
        SysUser user = requireUser(userId);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("userName", user.getUserName());
        result.put("email", StringUtils.isEmpty(user.getEmail()) ? "" : user.getEmail());
        result.put("phonenumber", StringUtils.isEmpty(user.getPhonenumber()) ? "" : user.getPhonenumber());
        return result;
    }

    public void sendBindCode(Long userId, String email)
    {
        requireUser(userId);
        String address = EmailCodeService.normalizeAddress(email);
        checkEmailAvailable(userId, address);
        emailCodeService.sendBindCode(address);
    }

    public String bindEmail(Long userId, String email, String emailCode)
    {
        requireUser(userId);
        String address = EmailCodeService.normalizeAddress(email);
        checkEmailAvailable(userId, address);
        emailCodeService.verifyBindCode(address, emailCode);
        SysUser update = new SysUser();
        update.setUserId(userId);
        update.setEmail(address);
        if (userService.updateUserProfile(update) <= 0)
        {
            throw new ServiceException("邮箱绑定失败，请稍后重试");
        }
        return address;
    }

    private void checkEmailAvailable(Long userId, String address)
    {
        SysUser owner = userService.selectUserByEmail(address);
        if (owner != null && !owner.getUserId().equals(userId))
        {
            throw new ServiceException("该邮箱已被其他账号绑定");
        }
    }

    private SysUser requireUser(Long userId)
    {
        SysUser user = userId == null ? null : userService.selectUserById(userId);
        if (user == null)
        {
            throw new ServiceException("账号不存在，请重新登录");
        }
        return user;
    }
}
