package com.ruoyi.web.controller.system;

import java.util.LinkedHashMap;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import com.ruoyi.common.annotation.Anonymous;
import com.ruoyi.common.annotation.RateLimiter;
import com.ruoyi.common.core.controller.BaseController;
import com.ruoyi.common.core.domain.AjaxResult;
import com.ruoyi.common.core.domain.model.RegisterBody;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.enums.LimitType;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.framework.config.ServerConfig;
import com.ruoyi.framework.web.service.RegistrationEmailCodeService;
import com.ruoyi.framework.web.service.SysRegisterService;
import com.ruoyi.system.service.IEnterpriseRegisterService;
import com.ruoyi.system.service.ISysConfigService;
import com.ruoyi.system.service.ISysUserService;
import com.ruoyi.system.service.EmailCodeService;
import com.ruoyi.system.service.storage.PublicUploadStorage;

/**
 * 注册验证
 * 
 * @author ruoyi
 */
@RestController
public class SysRegisterController extends BaseController
{
    private static final Logger log = LoggerFactory.getLogger(SysRegisterController.class);

    @Autowired
    private SysRegisterService registerService;

    @Autowired
    private RegistrationEmailCodeService emailCodeService;

    @Autowired
    private ISysConfigService configService;

    @Autowired
    private IEnterpriseRegisterService enterpriseRegisterService;

    @Autowired
    private PublicUploadStorage uploadStorage;

    @Autowired
    private ISysUserService userService;

    @Autowired
    private EmailCodeService enterpriseEmailCodeService;

    @Autowired
    private ServerConfig serverConfig;

    @Anonymous
    @RateLimiter(time = 60, count = 5, limitType = LimitType.IP)
    @PostMapping("/register/email/code")
    public AjaxResult sendRegistrationEmailCode(@RequestBody RegisterBody request)
    {
        if (!"true".equals(configService.selectConfigByKey("sys.account.registerUser")))
        {
            return error("当前系统没有开启注册功能！");
        }
        emailCodeService.send(request.getEmail());
        return success();
    }

    @PostMapping("/register")
    public AjaxResult register(@RequestBody RegisterBody user)
    {
        if (!("true".equals(configService.selectConfigByKey("sys.account.registerUser"))))
        {
            return error("当前系统没有开启注册功能！");
        }
        String msg = registerService.register(user);
        return StringUtils.isEmpty(msg) ? success() : error(msg);
    }

    /**
     * 企业入驻资质上传：仅兼容旧版 App；新 E-App 改为在最终提交接口一并上传，
     * 避免中途取消或注册失败留下孤立图片。
     */
    @Anonymous
    @PostMapping("/register/enterprise/upload")
    public AjaxResult uploadEnterpriseLicense(@RequestParam("file") MultipartFile file)
    {
        try
        {
            PublicUploadStorage.Uploaded uploaded = uploadStorage.storeRegistration(file);
            AjaxResult ajax = AjaxResult.success();
            ajax.put("url", serverConfig.getUrl() + uploaded.path());
            ajax.put("fileName", uploaded.path());
            ajax.put("originalFilename", uploaded.originalName());
            ajax.put("contentType", uploaded.contentType());
            ajax.put("size", uploaded.size());
            return ajax;
        }
        catch (Exception e)
        {
            log.error("企业营业执照上传失败", e);
            return error(e instanceof ServiceException ? e.getMessage() : "营业执照上传失败，请稍后重试");
        }
    }

    /**
     * 企业自助注册：注册后企业与账号均处于待审核状态，不自动登录
     */
    @Anonymous
    @PostMapping("/register/enterprise")
    public AjaxResult registerEnterprise(@RequestBody Map<String, Object> body)
    {
        if (configService.selectCaptchaEnabled())
        {
            Object code = body.get("code");
            Object uuid = body.get("uuid");
            if (code == null || StringUtils.isEmpty(code.toString()))
            {
                return error("请输入验证码");
            }
            registerService.validateCaptcha(String.valueOf(body.getOrDefault("username", "")), code.toString(),
                    uuid == null ? null : uuid.toString());
        }
        return success(enterpriseRegisterService.register(body));
    }

    /**
     * 企业入驻邮箱验证码：邮箱选填，填写时用于注册校验和后续邮箱登录。
     */
    @Anonymous
    @PostMapping("/register/enterprise/email/code")
    public AjaxResult enterpriseRegisterEmailCode(@RequestBody Map<String, String> body)
    {
        String email = EmailCodeService.normalizeAddress(body == null ? null : body.get("email"));
        if (userService.selectUserByEmail(email) != null)
        {
            return error("该邮箱已被注册");
        }
        enterpriseEmailCodeService.sendEnterpriseRegistrationCode(email);
        return success("验证码已发送，请查收邮箱");
    }

    /**
     * 注册页企业远程搜索：仅返回已审核通过且启用的企业
     */
    @Anonymous
    @GetMapping("/register/enterprise/companies")
    public AjaxResult enterpriseCompanyOptions(@RequestParam(value = "keyword", required = false) String keyword)
    {
        return success(enterpriseRegisterService.searchCompanies(keyword));
    }

    /**
     * 注册页加入已有企业的可选角色（不含企业管理员）
     */
    @Anonymous
    @GetMapping("/register/enterprise/companies/{companyId}/roles")
    public AjaxResult enterpriseJoinRoles(@PathVariable Long companyId)
    {
        return success(enterpriseRegisterService.listJoinRoles(companyId));
    }

    /**
     * E-App 最终提交：表单与营业执照一次上传，图片在事务内落对象存储；
     * 事务回滚时自动清理，避免中途取消或校验失败留下孤立图片。
     */
    @Anonymous
    @PostMapping(value = "/register/enterprise/apply", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    public AjaxResult registerEnterpriseWithLicense(@RequestParam("file") MultipartFile file,
            @RequestParam Map<String, String> form)
    {
        Map<String, Object> body = new LinkedHashMap<>(form);
        validateCaptcha(body);
        enterpriseRegisterService.register(body, file);
        return success("注册成功，请等待平台审核");
    }

    private void validateCaptcha(Map<String, Object> body)
    {
        if (!configService.selectCaptchaEnabled())
        {
            return;
        }
        Object code = body.get("code");
        Object uuid = body.get("uuid");
        if (code == null || StringUtils.isEmpty(code.toString()))
        {
            throw new ServiceException("请输入验证码");
        }
        registerService.validateCaptcha(String.valueOf(body.getOrDefault("username", "")), code.toString(),
                uuid == null ? null : uuid.toString());
    }
}
