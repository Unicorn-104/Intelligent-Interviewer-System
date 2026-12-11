package com.ruoyi.framework.web.service;

import java.security.SecureRandom;
import java.time.Duration;
import java.util.List;
import java.util.Locale;
import java.util.regex.Pattern;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Service;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.service.EmailService;

@Service
public class RegistrationEmailCodeService
{
    private static final int MAX_EMAIL_LENGTH = 50;
    private static final Pattern EMAIL = Pattern.compile(
            "[a-z0-9_+%-]+(?:\\.[a-z0-9_+%-]+)*@(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}");
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final DefaultRedisScript<Long> VERIFY_CODE = new DefaultRedisScript<>("""
            local entry = redis.call('GET', KEYS[1])
            if not entry then return 0 end
            if string.sub(entry, 1, 6) == ARGV[1] then
                redis.call('DEL', KEYS[1])
                return 1
            end
            local remaining = tonumber(string.sub(entry, 8)) - 1
            local ttl = redis.call('PTTL', KEYS[1])
            if remaining > 0 and ttl > 0 then
                redis.call('PSETEX', KEYS[1], ttl, string.sub(entry, 1, 7) .. remaining)
            else
                redis.call('DEL', KEYS[1])
            end
            return -1
            """, Long.class);

    private final StringRedisTemplate redis;
    private final EmailService emailService;

    public RegistrationEmailCodeService(StringRedisTemplate redis, EmailService emailService)
    {
        this.redis = redis;
        this.emailService = emailService;
    }

    static boolean isValidAddress(String email)
    {
        return email != null && email.length() <= MAX_EMAIL_LENGTH && EMAIL.matcher(email).matches();
    }

    static String normalizeAddress(String email)
    {
        String normalized = email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
        if (!isValidAddress(normalized))
        {
            throw new ServiceException("请输入不超过 50 个字符的有效邮箱");
        }
        return normalized;
    }

    public void send(String email)
    {
        send(normalizeAddress(email), "registration_email_code:", "注册");
    }

    void sendLoginCode(String address)
    {
        send(address, "login_email_code:", "登录");
    }

    private void send(String address, String namespace, String purpose)
    {
        String key = namespace + address;
        if (!Boolean.TRUE.equals(redis.opsForValue().setIfAbsent(key + ":cooldown", "1", Duration.ofMinutes(1))))
        {
            throw new ServiceException("发送过于频繁，请稍后再试");
        }

        String code = String.format(Locale.ROOT, "%06d", RANDOM.nextInt(1_000_000));
        if (!emailService.sendSimpleMail(address, "智聘助手" + purpose + "验证码",
                "你的" + purpose + "验证码为 " + code + "，5 分钟内有效，请勿转发。"))
        {
            throw new ServiceException("验证码发送失败，请稍后重试");
        }
        redis.opsForValue().set(key, code + ":5", Duration.ofMinutes(5));
    }

    void verify(String address, String code)
    {
        verifyCode("registration_email_code:" + address, code);
    }

    void verifyLoginCode(String address, String code)
    {
        verifyCode("login_email_code:" + address, code);
    }

    private void verifyCode(String key, String code)
    {
        if (code == null || !code.matches("[0-9]{6}"))
        {
            throw new ServiceException("请输入 6 位邮箱验证码");
        }
        Long result = redis.execute(VERIFY_CODE, List.of(key), code);
        if (Long.valueOf(-1).equals(result))
        {
            throw new ServiceException("邮箱验证码错误");
        }
        if (!Long.valueOf(1).equals(result))
        {
            throw new ServiceException("邮箱验证码已失效，请重新获取");
        }
    }
}
