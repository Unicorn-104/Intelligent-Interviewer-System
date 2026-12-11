package com.ruoyi.framework.web.service;

import java.util.Locale;
import jakarta.annotation.PostConstruct;
import jakarta.annotation.Resource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.BadCredentialsException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Component;
import com.ruoyi.common.constant.CacheConstants;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.constant.UserConstants;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.core.domain.model.LoginUser;
import com.ruoyi.common.core.redis.RedisCache;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.exception.user.BlackListException;
import com.ruoyi.common.exception.user.CaptchaException;
import com.ruoyi.common.exception.user.CaptchaExpireException;
import com.ruoyi.common.exception.user.UserNotExistsException;
import com.ruoyi.common.exception.user.UserPasswordNotMatchException;
import com.ruoyi.common.enums.UserStatus;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.common.utils.MessageUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.common.utils.http.UserAgentUtils;
import com.ruoyi.common.utils.ip.IpUtils;
import com.ruoyi.framework.manager.AsyncManager;
import com.ruoyi.framework.manager.factory.AsyncFactory;
import com.ruoyi.framework.security.context.AuthenticationContextHolder;
import com.ruoyi.system.service.ISysConfigService;
import com.ruoyi.system.service.ISysUserService;
import com.ruoyi.system.service.EmailCodeService;

/**
 * 登录校验方法
 * 
 * @author ruoyi
 */
@Component
public class SysLoginService
{
    @Autowired
    private TokenService tokenService;

    @Resource
    private AuthenticationManager authenticationManager;

    @Autowired
    private RedisCache redisCache;
    
    @Autowired
    private ISysUserService userService;

    @Autowired
    private ISysConfigService configService;

    @Autowired
    private SmsCodeService smsCodeService;

    @Autowired
    private RegistrationEmailCodeService emailCodeService;

    @Autowired
    private EmailCodeService enterpriseEmailCodeService;

    @Autowired
    private com.ruoyi.framework.web.service.SysPermissionService permissionService;

    @PostConstruct
    public void initializeClientInfo()
    {
        String startupAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                + "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";
        UserAgentUtils.getBrowser(startupAgent);
        UserAgentUtils.getOperatingSystem(startupAgent);
    }

    /**
     * 登录验证
     * 
     * @param username 用户名
     * @param password 密码
     * @param code 验证码
     * @param uuid 唯一标识
     * @return 结果
     */
    public String login(String username, String password, String code, String uuid)
    {
        // 验证码校验
        validateCaptcha(username, code, uuid);
        return authenticateWithPassword(username, password);
    }

    /**
     * 手机号或账号密码登录，不要求图形验证码。
     */
    public String loginByAccountPassword(String account, String password)
    {
        String identifier = account == null ? null : account.trim();
        if (smsCodeService.isValidPhone(identifier))
        {
            SysUser user = userService.selectUserByPhone(identifier);
            if (user == null)
            {
                throw new UserNotExistsException();
            }
            identifier = user.getUserName();
        }
        return authenticateWithPassword(identifier, password);
    }

    /**
     * 手机短信验证码登录。
     */
    public String loginBySms(String phone, String smsCode)
    {
        smsCodeService.validateCode(phone, "login", smsCode);
        SysUser user = userService.selectUserByPhone(phone.trim());
        if (user == null)
        {
            throw new UserNotExistsException();
        }
        if (UserStatus.DELETED.getCode().equals(user.getDelFlag()))
        {
            throw new ServiceException(MessageUtils.message("user.password.delete"));
        }
        if (UserStatus.DISABLE.getCode().equals(user.getStatus()))
        {
            throw new ServiceException(MessageUtils.message("user.blocked"));
        }
        checkLoginIp(phone);

        return completeCodeLogin(user, phone);
    }

    public void sendCandidateLoginEmailCode(String email)
    {
        String address = RegistrationEmailCodeService.normalizeAddress(email);
        checkLoginIp(address);
        if (findEmailCandidate(address) != null)
        {
            emailCodeService.sendLoginCode(address);
        }
    }

    public String loginCandidateByEmailCode(String email, String code)
    {
        String address = RegistrationEmailCodeService.normalizeAddress(email);
        checkLoginIp(address);
        emailCodeService.verifyLoginCode(address, code);
        SysUser user = findEmailCandidate(address);
        if (user == null)
        {
            throw new ServiceException("邮箱验证码已失效，请重新获取");
        }
        return completeCodeLogin(user, address);
    }

    private SysUser findEmailCandidate(String address)
    {
        // Only an email used as the login name is eligible. A profile email can be edited separately.
        SysUser user = userService.selectUserByUserName(address);
        if (user == null || user.isAdmin() || !Integer.valueOf(1).equals(user.getUserIdentityType())
                || !address.equalsIgnoreCase(user.getEmail())
                || !UserStatus.OK.getCode().equals(user.getStatus())
                || !"0".equals(user.getDelFlag()) || user.getRoles() == null
                || user.getRoles().stream().noneMatch(role -> "biz_4".equals(role.getRoleKey())
                        && "0".equals(role.getStatus())))
        {
            return null;
        }
        return user;
    }

    private String completeCodeLogin(SysUser user, String identifier)
    {
        LoginUser loginUser = new LoginUser(user.getUserId(), user.getDeptId(), user,
                permissionService.getMenuPermission(user));
        AsyncManager.me().execute(AsyncFactory.recordLogininfor(identifier, Constants.LOGIN_SUCCESS,
                MessageUtils.message("user.login.success")));
        recordLoginInfo(loginUser.getUserId());
        return tokenService.createToken(loginUser);
    }

    /**
     * 企业端邮箱验证码登录：发送验证码。
     *
     * <p>为避免暴露账号是否存在，邮箱未绑定企业账号时仍返回成功但不发送邮件。</p>
     */
    public void sendEnterpriseLoginEmailCode(String email)
    {
        String address = EmailCodeService.normalizeAddress(email);
        checkLoginIp(address);
        SysUser user = findEnterpriseEmailUser(address);
        if (user != null && !UserStatus.DELETED.getCode().equals(user.getDelFlag())
                && !UserStatus.DISABLE.getCode().equals(user.getStatus()))
        {
            enterpriseEmailCodeService.sendLoginCode(address);
        }
    }

    /**
     * 企业端邮箱验证码登录。
     */
    public String loginByEnterpriseEmailCode(String email, String code)
    {
        String address = EmailCodeService.normalizeAddress(email);
        checkLoginIp(address);
        SysUser user = findEnterpriseEmailUser(address);
        if (user == null)
        {
            throw new ServiceException("该邮箱未绑定企业账号");
        }
        if (UserStatus.DELETED.getCode().equals(user.getDelFlag()))
        {
            throw new ServiceException(MessageUtils.message("user.password.delete"));
        }
        if (UserStatus.DISABLE.getCode().equals(user.getStatus()))
        {
            throw new ServiceException(MessageUtils.message("user.blocked"));
        }
        enterpriseEmailCodeService.verifyLoginCode(address, code);
        return completeCodeLogin(user, address);
    }

    /**
     * 仅允许企业身份且具备企业角色的账号通过邮箱登录，候选人邮箱不能进入企业端。
     */
    private SysUser findEnterpriseEmailUser(String address)
    {
        SysUser user = userService.selectUserByEmail(address);
        if (user == null || !Integer.valueOf(2).equals(user.getUserIdentityType()))
        {
            return null;
        }
        if (user.getRoles() == null || user.getRoles().stream().noneMatch(role ->
                role.getRoleKey() != null && role.getRoleKey().startsWith("biz_")
                        && !"biz_4".equals(role.getRoleKey())))
        {
            return null;
        }
        return user;
    }

    private String authenticateWithPassword(String username, String password)
    {
        if (username != null && RegistrationEmailCodeService.isValidAddress(username.toLowerCase(Locale.ROOT)))
        {
            username = username.toLowerCase(Locale.ROOT);
        }
        // 登录前置校验
        loginPreCheck(username, password);
        // 用户验证
        Authentication authentication = null;
        try
        {
            UsernamePasswordAuthenticationToken authenticationToken = new UsernamePasswordAuthenticationToken(username, password);
            AuthenticationContextHolder.setContext(authenticationToken);
            // 该方法会去调用UserDetailsServiceImpl.loadUserByUsername
            authentication = authenticationManager.authenticate(authenticationToken);
        }
        catch (Exception e)
        {
            if (e instanceof BadCredentialsException)
            {
                AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("user.password.not.match")));
                throw new UserPasswordNotMatchException();
            }
            else
            {
                AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, e.getMessage()));
                throw new ServiceException(e.getMessage());
            }
        }
        finally
        {
            AuthenticationContextHolder.clearContext();
        }
        AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_SUCCESS, MessageUtils.message("user.login.success")));
        LoginUser loginUser = (LoginUser) authentication.getPrincipal();
        recordLoginInfo(loginUser.getUserId());
        // 生成token
        return tokenService.createToken(loginUser);
    }

    /**
     * 校验验证码
     * 
     * @param username 用户名
     * @param code 验证码
     * @param uuid 唯一标识
     * @return 结果
     */
    public void validateCaptcha(String username, String code, String uuid)
    {
        boolean captchaEnabled = configService.selectCaptchaEnabled();
        if (captchaEnabled)
        {
            String verifyKey = CacheConstants.CAPTCHA_CODE_KEY + StringUtils.nvl(uuid, "");
            String captcha = redisCache.getCacheObject(verifyKey);
            if (captcha == null)
            {
                AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("user.jcaptcha.expire")));
                throw new CaptchaExpireException();
            }
            redisCache.deleteObject(verifyKey);
            if (StringUtils.isEmpty(code) || !code.equalsIgnoreCase(captcha))
            {
                AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("user.jcaptcha.error")));
                throw new CaptchaException();
            }
        }
    }

    /**
     * 登录前置校验
     * @param username 用户名
     * @param password 用户密码
     */
    public void loginPreCheck(String username, String password)
    {
        // 用户名或密码为空 错误
        if (StringUtils.isEmpty(username) || StringUtils.isEmpty(password))
        {
            AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("not.null")));
            throw new UserNotExistsException();
        }
        // 密码如果不在指定范围内 错误
        if (password.length() < UserConstants.PASSWORD_MIN_LENGTH
                || password.length() > UserConstants.PASSWORD_MAX_LENGTH)
        {
            AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("user.password.not.match")));
            throw new UserPasswordNotMatchException();
        }
        // 用户名不在指定范围内 错误
        if (!RegistrationEmailCodeService.isValidAddress(username)
                && (username.length() < UserConstants.USERNAME_MIN_LENGTH
                || username.length() > UserConstants.USERNAME_MAX_LENGTH))
        {
            AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("user.password.not.match")));
            throw new UserPasswordNotMatchException();
        }
        checkLoginIp(username);
    }

    /**
     * IP黑名单校验。
     */
    private void checkLoginIp(String username)
    {
        String blackStr = configService.selectConfigByKey("sys.login.blackIPList");
        if (IpUtils.isMatchedIp(blackStr, IpUtils.getIpAddr()))
        {
            AsyncManager.me().execute(AsyncFactory.recordLogininfor(username, Constants.LOGIN_FAIL, MessageUtils.message("login.blocked")));
            throw new BlackListException();
        }
    }

    /**
     * 记录登录信息
     *
     * @param userId 用户ID
     */
    public void recordLoginInfo(Long userId)
    {
        userService.updateLoginInfo(userId, IpUtils.getIpAddr(), DateUtils.getNowDate());
    }
}
