package com.ruoyi.web.controller.system;

import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import com.ruoyi.common.annotation.Anonymous;
import com.ruoyi.common.annotation.RateLimiter;
import com.ruoyi.common.enums.LimitType;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.constant.HttpStatus;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.common.core.domain.entity.SysMenu;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.core.domain.model.LoginBody;
import com.ruoyi.common.core.domain.model.LoginUser;
import com.ruoyi.common.core.text.Convert;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.framework.web.service.SysLoginService;
import com.ruoyi.framework.web.service.SysPermissionService;
import com.ruoyi.framework.web.service.TokenService;
import com.ruoyi.system.service.ISysConfigService;
import com.ruoyi.system.service.ISysMenuService;

/**
 * 登录验证
 * 
 * @author ruoyi
 */
@RestController
public class SysLoginController
{
    @Autowired
    private SysLoginService loginService;

    @Autowired
    private ISysMenuService menuService;

    @Autowired
    private SysPermissionService permissionService;

    @Autowired
    private TokenService tokenService;

    @Autowired
    private ISysConfigService configService;

    /**
     * 求职者 PC 登录：两种登录方式均先校验图形验证码。
     * 原登录入口保留给现有 App 和管理端，避免改变其接口契约。
     */
    @Anonymous
    @PostMapping("/candidate/auth/login")
    public AjaxResult candidateLogin(@RequestBody LoginBody loginBody)
    {
        String type = loginBody.getLoginType();
        if (!"sms".equalsIgnoreCase(type) && !"account_password".equalsIgnoreCase(type))
        {
            return AjaxResult.error("请选择有效的登录方式");
        }
        String identifier = "sms".equalsIgnoreCase(type) ? loginBody.getPhone()
                : (loginBody.getAccount() == null ? loginBody.getUsername() : loginBody.getAccount());
        loginService.validateCaptcha(identifier, loginBody.getCode(), loginBody.getUuid());
        return login(loginBody);
    }

    @Anonymous
    @RateLimiter(time = 60, count = 5, limitType = LimitType.IP)
    @PostMapping("/candidate/auth/email/code")
    public AjaxResult sendCandidateLoginEmailCode(@RequestBody CandidateEmailLoginBody body)
    {
        loginService.sendCandidateLoginEmailCode(body.email());
        return AjaxResult.success();
    }

    @Anonymous
    @RateLimiter(time = 60, count = 15, limitType = LimitType.IP)
    @PostMapping("/candidate/auth/email/login")
    public AjaxResult loginCandidateByEmailCode(@RequestBody CandidateEmailLoginBody body)
    {
        String token = loginService.loginCandidateByEmailCode(body.email(), body.emailCode());
        AjaxResult ajax = AjaxResult.success();
        ajax.putAll(tokenService.createTokenPair(token));
        return ajax;
    }

    public record CandidateEmailLoginBody(String email, String emailCode)
    {
    }

    /**
     * 登录方法
     * 
     * @param loginBody 登录信息
     * @return 结果
     */
    @PostMapping("/login")
    public AjaxResult login(@RequestBody LoginBody loginBody)
    {
        AjaxResult ajax = AjaxResult.success();
        // 生成令牌
        String token;
        if ("sms".equalsIgnoreCase(loginBody.getLoginType()))
        {
            token = loginService.loginBySms(loginBody.getPhone(), loginBody.getSmsCode());
        }
        else if ("account_password".equalsIgnoreCase(loginBody.getLoginType()))
        {
            String account = loginBody.getAccount() == null ? loginBody.getUsername() : loginBody.getAccount();
            token = loginService.loginByAccountPassword(account, loginBody.getPassword());
        }
        else
        {
            token = loginService.login(loginBody.getUsername(), loginBody.getPassword(), loginBody.getCode(),
                    loginBody.getUuid());
        }
        // 返回访问令牌与刷新令牌
        ajax.putAll(tokenService.createTokenPair(token));
        return ajax;
    }

    /**
     * 企业端邮箱验证码登录：发送验证码。
     */
    @Anonymous
    @PostMapping("/enterprise/auth/email/code")
    public AjaxResult sendEnterpriseEmailCode(@RequestBody Map<String, String> body)
    {
        loginService.sendEnterpriseLoginEmailCode(body == null ? null : body.get("email"));
        return AjaxResult.success("若该邮箱已绑定企业账号，验证码将发送至该邮箱");
    }

    /**
     * 企业端邮箱验证码登录。
     */
    @Anonymous
    @PostMapping("/enterprise/auth/email/login")
    public AjaxResult loginEnterpriseByEmailCode(@RequestBody Map<String, String> body)
    {
        String token = loginService.loginByEnterpriseEmailCode(
                body == null ? null : body.get("email"),
                body == null ? null : body.get("emailCode"));
        AjaxResult ajax = AjaxResult.success();
        ajax.putAll(tokenService.createTokenPair(token));
        return ajax;
    }

    /**
     * 刷新访问令牌方法
     *
     * @param body 请求体，包含刷新令牌
     * @return 结果
     */
    @PostMapping("/auth/refresh")
    public AjaxResult refresh(@RequestBody Map<String, String> body)
    {
        Map<String, Object> tokenPair = tokenService.refreshAccessToken(body.get(Constants.REFRESH_TOKEN));
        if (tokenPair == null)
        {
            return AjaxResult.error(HttpStatus.UNAUTHORIZED, "刷新令牌无效或已过期");
        }
        AjaxResult ajax = AjaxResult.success();
        ajax.putAll(tokenPair);
        return ajax;
    }

    /**
     * 获取用户信息
     * 
     * @return 用户信息
     */
    @GetMapping("getInfo")
    public AjaxResult getInfo()
    {
        LoginUser loginUser = SecurityUtils.getLoginUser();
        SysUser user = loginUser.getUser();
        // 角色集合
        Set<String> roles = permissionService.getRolePermission(user);
        // 权限集合
        Set<String> permissions = permissionService.getMenuPermission(user);
        if (!loginUser.getPermissions().equals(permissions))
        {
            loginUser.setPermissions(permissions);
            tokenService.refreshToken(loginUser);
        }
        AjaxResult ajax = AjaxResult.success();
        ajax.put("user", user);
        ajax.put("roles", roles);
        ajax.put("permissions", permissions);
        ajax.put("pwdChrtype", getSysAccountChrtype());
        ajax.put("isDefaultModifyPwd", initPasswordIsModify(user.getPwdUpdateDate()));
        ajax.put("isPasswordExpired", passwordIsExpiration(user.getPwdUpdateDate()));
        return ajax;
    }

    /**
     * 获取路由信息
     * 
     * @return 路由信息
     */
    @GetMapping("getRouters")
    public AjaxResult getRouters()
    {
        Long userId = SecurityUtils.getUserId();
        List<SysMenu> menus = menuService.selectMenuTreeByUserId(userId);
        return AjaxResult.success(menuService.buildMenus(menus));
    }

    // 获取用户密码自定义配置规则
    public String getSysAccountChrtype()
    {
        return Convert.toStr(configService.selectConfigByKey("sys.account.chrtype"), "0");
    }

    // 检查初始密码是否提醒修改
    public boolean initPasswordIsModify(Date pwdUpdateDate)
    {
        Integer initPasswordModify = Convert.toInt(configService.selectConfigByKey("sys.account.initPasswordModify"));
        return initPasswordModify != null && initPasswordModify == 1 && pwdUpdateDate == null;
    }

    // 检查密码是否过期
    public boolean passwordIsExpiration(Date pwdUpdateDate)
    {
        Integer passwordValidateDays = Convert.toInt(configService.selectConfigByKey("sys.account.passwordValidateDays"));
        if (passwordValidateDays != null && passwordValidateDays > 0)
        {
            if (StringUtils.isNull(pwdUpdateDate))
            {
                // 如果从未修改过初始密码，直接提醒过期
                return true;
            }
            Date nowDate = DateUtils.getNowDate();
            return DateUtils.differentDaysByMillisecond(nowDate, pwdUpdateDate) > passwordValidateDays;
        }
        return false;
    }
}
