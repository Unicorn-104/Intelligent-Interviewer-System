package com.ruoyi.system.service;

import java.security.SecureRandom;
import java.util.Locale;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import com.ruoyi.common.core.redis.RedisCache;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.StringUtils;

/**
 * 邮箱验证码服务：注册、企业入驻、邮箱登录、绑定邮箱共用 Redis 存储。
 *
 * <p>6 位数字、5 分钟有效、60 秒发送冷却、最多 5 次校验尝试。</p>
 *
 * @author ruoyi
 */
@Service
public class EmailCodeService
{
    private static final int MAX_EMAIL_LENGTH = 100;
    private static final int CODE_EXPIRATION_SECONDS = 300;
    private static final int SEND_COOLDOWN_SECONDS = 60;
    private static final int MAX_ATTEMPTS = 5;
    private static final Pattern EMAIL = Pattern.compile(
            "[a-z0-9_+%-]+(?:\\.[a-z0-9_+%-]+)*@(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}");
    private static final SecureRandom RANDOM = new SecureRandom();

    private static final String REGISTRATION_NAMESPACE = "registration_email_code:";
    private static final String ENTERPRISE_REGISTRATION_NAMESPACE = "enterprise_register_email_code:";
    private static final String LOGIN_NAMESPACE = "login_email_code:";
    private static final String BIND_NAMESPACE = "bind_email_code:";

    private final RedisCache redisCache;
    private final EmailService emailService;

    public EmailCodeService(RedisCache redisCache, EmailService emailService)
    {
        this.redisCache = redisCache;
        this.emailService = emailService;
    }

    public static boolean isValidAddress(String email)
    {
        return email != null && email.length() <= MAX_EMAIL_LENGTH
                && EMAIL.matcher(email.trim().toLowerCase(Locale.ROOT)).matches();
    }

    public static String normalizeAddress(String email)
    {
        String normalized = email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
        if (!isValidAddress(normalized))
        {
            throw new ServiceException("请输入不超过 " + MAX_EMAIL_LENGTH + " 个字符的有效邮箱");
        }
        return normalized;
    }

    /** 求职者注册验证码（保持与 C-App 接口兼容）。 */
    public void sendRegistrationCode(String email)
    {
        send(normalizeAddress(email), REGISTRATION_NAMESPACE, "注册");
    }

    /** 企业入驻注册验证码。 */
    public void sendEnterpriseRegistrationCode(String email)
    {
        send(normalizeAddress(email), ENTERPRISE_REGISTRATION_NAMESPACE, "企业入驻");
    }

    /** 登录验证码。 */
    public void sendLoginCode(String address)
    {
        send(address, LOGIN_NAMESPACE, "登录");
    }

    /** 绑定邮箱验证码。 */
    public void sendBindCode(String email)
    {
        send(normalizeAddress(email), BIND_NAMESPACE, "绑定邮箱");
    }

    public void verifyRegistrationCode(String address, String code)
    {
        verifyCode(REGISTRATION_NAMESPACE + address, code);
    }

    public void verifyEnterpriseRegistrationCode(String address, String code)
    {
        verifyCode(ENTERPRISE_REGISTRATION_NAMESPACE + address, code);
    }

    public void verifyLoginCode(String address, String code)
    {
        verifyCode(LOGIN_NAMESPACE + address, code);
    }

    public void verifyBindCode(String address, String code)
    {
        verifyCode(BIND_NAMESPACE + address, code);
    }

    private void send(String address, String namespace, String purpose)
    {
        String key = namespace + address;
        if (Boolean.TRUE.equals(redisCache.hasKey(key + ":cooldown")))
        {
            throw new ServiceException("发送过于频繁，请稍后再试");
        }
        String code = String.format(Locale.ROOT, "%06d", RANDOM.nextInt(1_000_000));
        if (!emailService.sendSimpleMail(address, "智能面试官" + purpose + "验证码",
                "你的" + purpose + "验证码为 " + code + "，5 分钟内有效，请勿转发。"))
        {
            throw new ServiceException("验证码发送失败，请稍后重试");
        }
        redisCache.setCacheObject(key, code + ":" + MAX_ATTEMPTS, CODE_EXPIRATION_SECONDS,
                TimeUnit.SECONDS);
        redisCache.setCacheObject(key + ":cooldown", "1", SEND_COOLDOWN_SECONDS, TimeUnit.SECONDS);
    }

    private void verifyCode(String key, String code)
    {
        String normalized = code == null ? "" : code.trim();
        if (!normalized.matches("[0-9]{6}"))
        {
            throw new ServiceException("请输入 6 位邮箱验证码");
        }
        String entry = redisCache.getCacheObject(key);
        if (StringUtils.isEmpty(entry))
        {
            throw new ServiceException("邮箱验证码已失效，请重新获取");
        }
        String[] parts = entry.split(":", 2);
        if (StringUtils.isEmpty(parts[0]))
        {
            redisCache.deleteObject(key);
            throw new ServiceException("邮箱验证码已失效，请重新获取");
        }
        if (parts[0].equals(normalized))
        {
            redisCache.deleteObject(key);
            return;
        }
        int remaining = MAX_ATTEMPTS;
        if (parts.length > 1)
        {
            try
            {
                remaining = Integer.parseInt(parts[1]);
            }
            catch (NumberFormatException ignored)
            {
                remaining = MAX_ATTEMPTS;
            }
        }
        remaining--;
        long ttl = redisCache.getExpire(key);
        if (remaining > 0 && ttl > 0)
        {
            redisCache.setCacheObject(key, parts[0] + ":" + remaining, (int) ttl, TimeUnit.SECONDS);
        }
        else
        {
            redisCache.deleteObject(key);
        }
        throw new ServiceException("邮箱验证码错误");
    }
}
