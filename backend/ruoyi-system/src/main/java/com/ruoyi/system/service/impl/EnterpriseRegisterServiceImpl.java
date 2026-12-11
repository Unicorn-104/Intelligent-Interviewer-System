package com.ruoyi.system.service.impl;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.multipart.MultipartFile;
import com.ruoyi.common.core.domain.entity.SysRole;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.common.utils.DateUtils;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.system.domain.Company;
import com.ruoyi.system.mapper.CompanyMapper;
import com.ruoyi.system.mapper.SysRoleMapper;
import com.ruoyi.system.service.IEnterpriseRegisterService;
import com.ruoyi.system.service.ISysUserService;
import com.ruoyi.system.service.EmailCodeService;
import com.ruoyi.system.service.storage.PublicUploadStorage;

/**
 * 企业自助注册服务实现
 *
 * @author ruoyi
 */
@Service
public class EnterpriseRegisterServiceImpl implements IEnterpriseRegisterService
{
    private static final Pattern PHONE_PATTERN = Pattern.compile("^1[3-9]\\d{9}$");

    /** 入驻资质仅接受注册上传接口或本地上传目录返回的站内路径。 */
    private static final Pattern LICENSE_PATH_PATTERN =
            Pattern.compile("^/profile/(storage/uploads/0/|upload/).+");

    /** 企业超级管理员角色标识 */
    private static final String ENTERPRISE_ADMIN_ROLE = "biz_1";

    @Autowired
    private CompanyMapper companyMapper;

    @Autowired
    private EnterpriseMemberRoleService memberRoleService;

    @Autowired
    private ISysUserService userService;

    @Autowired
    private SysRoleMapper roleMapper;

    @Autowired
    private PublicUploadStorage uploadStorage;

    @Autowired
    private EmailCodeService emailCodeService;

    @Override
    @Transactional(rollbackFor = Exception.class)
    public String register(Map<String, Object> body)
    {
        return doRegister(body, null);
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void register(Map<String, Object> body, MultipartFile licenseFile)
    {
        doRegister(body, licenseFile);
    }

    private String doRegister(Map<String, Object> body, MultipartFile licenseFile)
    {
        String username = trim(str(body, "username"));
        String password = str(body, "password");
        String contactName = trim(str(body, "contactName"));
        String phone = trim(str(body, "phone"));
        String email = trim(str(body, "email"));
        String emailCode = trim(str(body, "emailCode"));
        Long joinCompanyId = toLong(body.get("companyId"));
        boolean appRegistration = "eapp".equalsIgnoreCase(trim(str(body, "clientType")));

        if (StringUtils.isEmpty(username) || username.length() < 2 || username.length() > 20)
        {
            throw new ServiceException("账号长度必须在2到20个字符之间");
        }
        if (StringUtils.isEmpty(password) || password.length() < 5 || password.length() > 20)
        {
            throw new ServiceException("密码长度必须在5到20个字符之间");
        }
        if (StringUtils.isEmpty(contactName))
        {
            throw new ServiceException("联系人不能为空");
        }
        if (contactName.length() > 50)
        {
            throw new ServiceException("联系人不能超过50个字符");
        }
        if (StringUtils.isEmpty(phone) || !PHONE_PATTERN.matcher(phone).matches())
        {
            throw new ServiceException("请输入正确的手机号");
        }
        if (!StringUtils.isEmpty(email) && email.length() > 100)
        {
            throw new ServiceException("邮箱不能超过100个字符");
        }
        if (!StringUtils.isEmpty(email))
        {
            email = EmailCodeService.normalizeAddress(email);
        }

        SysUser user = new SysUser();
        user.setUserName(username);
        user.setPhonenumber(phone);
        user.setNickName(contactName);
        user.setEmail(emptyToNull(email));
        user.setUserIdentityType(2);
        user.setStatus("0");
        user.setPwdUpdateDate(DateUtils.getNowDate());
        user.setPassword(SecurityUtils.encryptPassword(password));

        // 选择已审核通过的企业：提交加入申请，由企业管理员或平台管理员审批
        if (joinCompanyId != null)
        {
            Company company = companyMapper.selectCompanyByCmpId(joinCompanyId);
            if (company == null || !Integer.valueOf(1).equals(company.getCmpStatus())
                    || !Integer.valueOf(1).equals(company.getCmpVerifyStatus()))
            {
                throw new ServiceException("企业不存在或未通过审核");
            }
            Long roleId = toLong(body.get("roleId"));
            String roleName = memberRoleService.validateJoinRole(joinCompanyId, roleId);
            if (!userService.checkUserNameUnique(user))
            {
                throw new ServiceException("账号已存在");
            }
            if (!userService.checkPhoneUnique(user))
            {
                throw new ServiceException("该手机号已注册");
            }
            verifyRegistrationEmail(user, email, emailCode, appRegistration);
            if (!userService.registerUser(user))
            {
                throw new ServiceException("注册失败，请联系系统管理人员");
            }
            companyMapper.updateUserCompanyId(user.getUserId(), joinCompanyId);
            companyMapper.insertEnterpriseBinding(user.getUserId(), joinCompanyId, roleName, 0);
            memberRoleService.assignJoinRole(joinCompanyId, user.getUserId(), roleId);
            return "加入申请已提交，请等待企业管理员或平台管理员审核";
        }

        String companyName = trim(str(body, "companyName"));
        String creditCode = trim(str(body, "creditCode"));
        String industry = trim(str(body, "industry"));
        String city = trim(str(body, "city"));
        String companySize = trim(str(body, "companySize"));
        String address = trim(str(body, "address"));
        String licenseUrl = trim(str(body, "licenseUrl"));

        if (StringUtils.isEmpty(companyName))
        {
            throw new ServiceException("企业名称不能为空");
        }
        if (companyName.length() > 100)
        {
            throw new ServiceException("企业名称不能超过100个字符");
        }
        if (!StringUtils.isEmpty(creditCode) && creditCode.length() > 30)
        {
            throw new ServiceException("统一社会信用代码不能超过30个字符");
        }
        if (!StringUtils.isEmpty(industry) && industry.length() > 50)
        {
            throw new ServiceException("所属行业不能超过50个字符");
        }
        if (!StringUtils.isEmpty(companySize) && companySize.length() > 20)
        {
            throw new ServiceException("企业规模不能超过20个字符");
        }
        if (!StringUtils.isEmpty(address) && address.length() > 200)
        {
            throw new ServiceException("详细地址不能超过200个字符");
        }
        boolean hasLicenseFile = licenseFile != null && !licenseFile.isEmpty();
        if (StringUtils.isEmpty(licenseUrl) && !hasLicenseFile)
        {
            if (appRegistration)
            {
                throw new ServiceException("请上传营业执照");
            }
        }
        else if (!hasLicenseFile && (licenseUrl.length() > 255 || licenseUrl.contains("..")
                || !LICENSE_PATH_PATTERN.matcher(licenseUrl).matches()))
        {
            throw new ServiceException("营业执照地址无效，请重新上传");
        }
        if (companyMapper.selectCompanyByNameExact(companyName) != null)
        {
            throw new ServiceException("该企业名称已注册，请联系贵司企业管理员邀请你加入");
        }

        SysRole enterpriseRole = roleMapper.checkRoleKeyUnique(ENTERPRISE_ADMIN_ROLE);
        if (enterpriseRole == null)
        {
            throw new ServiceException("注册失败，系统未配置企业管理员角色");
        }
        if (!userService.checkUserNameUnique(user))
        {
            throw new ServiceException("账号已存在");
        }
        if (!userService.checkPhoneUnique(user))
        {
            throw new ServiceException("该手机号已注册");
        }
        verifyRegistrationEmail(user, email, emailCode, appRegistration);

        if (hasLicenseFile)
        {
            PublicUploadStorage.Uploaded uploaded;
            try
            {
                uploaded = uploadStorage.storeRegistration(licenseFile);
            }
            catch (ServiceException error)
            {
                throw error;
            }
            catch (Exception error)
            {
                throw new ServiceException("营业执照上传失败，请稍后重试");
            }
            licenseUrl = uploaded.path();
            registerUploadCleanup(uploaded.path());
        }

        Company company = new Company();
        company.setCmpName(companyName);
        company.setCmpCreditCode(emptyToNull(creditCode));
        company.setCmpIndustry(emptyToNull(industry));
        company.setCmpCity(emptyToNull(city));
        company.setCmpSize(emptyToNull(companySize));
        company.setCmpAddress(emptyToNull(address));
        company.setCmpBusinessLicenseUrl(emptyToNull(licenseUrl));
        company.setContactName(contactName);
        company.setContactPhone(phone);
        company.setCmpVerifyStatus(0);
        company.setCmpStatus(1);
        company.setCmpCreatedAt(DateUtils.getNowDate());
        try
        {
            companyMapper.insertCompany(company);
        }
        catch (DuplicateKeyException error)
        {
            throw new ServiceException("该企业名称已注册，请联系贵司企业管理员邀请你加入");
        }

        if (!userService.registerUser(user))
        {
            throw new ServiceException("注册失败，请联系系统管理人员");
        }

        companyMapper.updateUserCompanyId(user.getUserId(), company.getCmpId());
        companyMapper.insertEnterpriseBinding(user.getUserId(), company.getCmpId(), "企业管理员", 0);
        userService.insertUserAuth(user.getUserId(), new Long[] { enterpriseRole.getRoleId() });
        return "注册成功，请等待平台审核";
    }

    @Override
    public java.util.List<Map<String, Object>> searchCompanies(String keyword)
    {
        return companyMapper.selectApprovedCompanies(trim(keyword), 20);
    }

    @Override
    public java.util.List<Map<String, Object>> listJoinRoles(Long companyId)
    {
        Company company = companyId == null ? null : companyMapper.selectCompanyByCmpId(companyId);
        if (company == null || !Integer.valueOf(1).equals(company.getCmpStatus())
                || !Integer.valueOf(1).equals(company.getCmpVerifyStatus()))
        {
            throw new ServiceException("企业不存在或未通过审核");
        }
        return memberRoleService.joinableRoles(companyId);
    }

    @Override
    public Map<String, Object> accountStatus(Long userId)
    {
        Map<String, Object> status = companyMapper.selectBindingStatusByUser(userId);
        if (status == null)
        {
            status = new LinkedHashMap<>();
            status.put("companyId", null);
            status.put("companyName", null);
            status.put("bindingStatus", null);
            status.put("companyVerifyStatus", null);
            status.put("rejectReason", null);
        }
        return status;
    }

    /**
     * 企业 App 注册填写邮箱时必须完成邮箱验证码校验；邮箱为空则跳过。
     * 校验发生在写入营业执照对象和创建账号之前，失败不会留下孤立文件。
     */
    private void verifyRegistrationEmail(SysUser user, String email, String emailCode, boolean appRegistration)
    {
        if (StringUtils.isEmpty(email))
        {
            return;
        }
        if (!userService.checkEmailUnique(user))
        {
            throw new ServiceException("该邮箱已被注册");
        }
        if (appRegistration)
        {
            emailCodeService.verifyEnterpriseRegistrationCode(email, emailCode);
        }
    }

    private void registerUploadCleanup(String path)
    {
        if (!TransactionSynchronizationManager.isSynchronizationActive())
        {
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization()
        {
            @Override
            public void afterCompletion(int status)
            {
                if (status != STATUS_COMMITTED)
                {
                    uploadStorage.deleteNewObject(0L, path);
                }
            }
        });
    }

    private String str(Map<String, Object> body, String key)
    {
        Object value = body == null ? null : body.get(key);
        return value == null ? null : value.toString();
    }

    private String trim(String value)
    {
        return value == null ? null : value.trim();
    }

    private Long toLong(Object value)
    {
        if (value == null)
        {
            return null;
        }
        String text = value.toString().trim();
        if (text.isEmpty())
        {
            return null;
        }
        try
        {
            return Long.valueOf(text);
        }
        catch (NumberFormatException error)
        {
            throw new ServiceException("参数格式错误");
        }
    }

    private String emptyToNull(String value)
    {
        return StringUtils.isEmpty(value) ? null : value;
    }
}
