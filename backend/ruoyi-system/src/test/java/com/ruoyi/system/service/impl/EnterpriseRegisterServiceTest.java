package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.LinkedHashMap;
import java.util.Map;

import com.ruoyi.common.core.domain.entity.SysRole;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.domain.Company;
import com.ruoyi.system.mapper.CompanyMapper;
import com.ruoyi.system.mapper.SysRoleMapper;
import com.ruoyi.system.service.ISysUserService;
import com.ruoyi.system.service.EmailCodeService;
import com.ruoyi.system.service.storage.PublicUploadStorage;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/** 企业自助注册：资质路径与基础字段写入回归。 */
@ExtendWith(MockitoExtension.class)
public class EnterpriseRegisterServiceTest
{
    @Mock
    private CompanyMapper companyMapper;

    @Mock
    private ISysUserService userService;

    @Mock
    private SysRoleMapper roleMapper;

    @Mock
    private PublicUploadStorage uploadStorage;

    @Mock
    private EmailCodeService emailCodeService;

    @Mock
    private EnterpriseMemberRoleService memberRoleService;

    @InjectMocks
    private EnterpriseRegisterServiceImpl service;

    @Test
    void joiningExistingCompanyCreatesPendingBinding()
    {
        Map<String, Object> form = baseForm();
        form.put("companyId", 5L);
        form.put("roleId", 102L);
        Company company = new Company();
        company.setCmpId(5L);
        company.setCmpStatus(1);
        company.setCmpVerifyStatus(1);
        when(companyMapper.selectCompanyByCmpId(5L)).thenReturn(company);
        when(memberRoleService.validateJoinRole(5L, 102L)).thenReturn("招聘HR");
        when(userService.checkUserNameUnique(any(SysUser.class))).thenReturn(true);
        when(userService.checkPhoneUnique(any(SysUser.class))).thenReturn(true);
        when(userService.registerUser(any(SysUser.class))).thenAnswer(invocation -> {
            SysUser user = invocation.getArgument(0);
            user.setUserId(88L);
            return true;
        });

        String message = service.register(form);

        assertEquals("加入申请已提交，请等待企业管理员或平台管理员审核", message);
        verify(companyMapper).updateUserCompanyId(88L, 5L);
        verify(companyMapper).insertEnterpriseBinding(88L, 5L, "招聘HR", 0);
        verify(memberRoleService).assignJoinRole(5L, 88L, 102L);
        verify(companyMapper, org.mockito.Mockito.never()).insertCompany(any(Company.class));
    }

    @Test
    void rejectsJoinWhenCompanyNotApproved()
    {
        Map<String, Object> form = baseForm();
        form.put("companyId", 5L);
        form.put("roleId", 102L);
        Company company = new Company();
        company.setCmpId(5L);
        company.setCmpStatus(1);
        company.setCmpVerifyStatus(0);
        when(companyMapper.selectCompanyByCmpId(5L)).thenReturn(company);

        ServiceException error = assertThrows(ServiceException.class, () -> service.register(form));
        assertEquals("企业不存在或未通过审核", error.getMessage());
    }

    @Test
    void appRegistrationWritesLicenseAndAddress()
    {
        Map<String, Object> form = baseForm();
        form.put("address", "杭州市西湖区文三路 90 号");
        form.put("licenseUrl", "/profile/storage/uploads/0/2026/12/08/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png");
        form.put("clientType", "eapp");
        stubRegistration();

        service.register(form);

        ArgumentCaptor<Company> company = ArgumentCaptor.forClass(Company.class);
        verify(companyMapper).insertCompany(company.capture());
        assertEquals("杭州市西湖区文三路 90 号", company.getValue().getCmpAddress());
        assertEquals("/profile/storage/uploads/0/2026/12/08/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png",
                company.getValue().getCmpBusinessLicenseUrl());
    }

    @Test
    void appRegistrationStoresLicenseDuringFinalSubmit() throws Exception
    {
        Map<String, Object> form = baseForm();
        form.put("clientType", "eapp");
        stubRegistration();
        MockMultipartFile license = new MockMultipartFile(
                "file", "license.png", "image/png", new byte[] { 1, 2, 3 });
        String path = "/profile/storage/uploads/0/2026/12/09/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.png";
        when(uploadStorage.storeRegistration(license))
                .thenReturn(new PublicUploadStorage.Uploaded(path, "license.png", 3, "image/png"));

        service.register(form, license);

        verify(uploadStorage).storeRegistration(license);
        ArgumentCaptor<Company> company = ArgumentCaptor.forClass(Company.class);
        verify(companyMapper).insertCompany(company.capture());
        assertEquals(path, company.getValue().getCmpBusinessLicenseUrl());
    }

    @Test
    void failedRegistrationDeletesLicenseAfterRollback() throws Exception
    {
        Map<String, Object> form = baseForm();
        form.put("clientType", "eapp");
        stubRegistrationChecks();
        MockMultipartFile license = new MockMultipartFile(
                "file", "license.png", "image/png", new byte[] { 1, 2, 3 });
        String path = "/profile/storage/uploads/0/2026/12/09/cccccccccccccccccccccccccccccccc.png";
        when(uploadStorage.storeRegistration(license))
                .thenReturn(new PublicUploadStorage.Uploaded(path, "license.png", 3, "image/png"));
        doThrow(new ServiceException("写入企业失败")).when(companyMapper).insertCompany(any(Company.class));

        TransactionSynchronizationManager.initSynchronization();
        try
        {
            assertThrows(ServiceException.class, () -> service.register(form, license));
            for (TransactionSynchronization synchronization : TransactionSynchronizationManager.getSynchronizations())
            {
                synchronization.afterCompletion(TransactionSynchronization.STATUS_ROLLED_BACK);
            }
        }
        finally
        {
            TransactionSynchronizationManager.clearSynchronization();
        }

        verify(uploadStorage).deleteNewObject(0L, path);
    }

    @Test
    void appRegistrationRequiresLicense()
    {
        Map<String, Object> form = baseForm();
        form.put("clientType", "eapp");

        ServiceException error = assertThrows(ServiceException.class, () -> service.register(form));
        assertEquals("请上传营业执照", error.getMessage());
    }

    @Test
    void rejectsExternalLicenseUrl()
    {
        Map<String, Object> form = baseForm();
        form.put("licenseUrl", "https://example.com/license.png");

        ServiceException error = assertThrows(ServiceException.class, () -> service.register(form));
        assertEquals("营业执照地址无效，请重新上传", error.getMessage());
    }

    @Test
    void rejectsOverlongCreditCodeBeforeDatabaseWrite()
    {
        Map<String, Object> form = baseForm();
        form.put("creditCode", "1234567890123456789012345678901");

        ServiceException error = assertThrows(ServiceException.class, () -> service.register(form));
        assertEquals("统一社会信用代码不能超过30个字符", error.getMessage());
    }

    @Test
    void appEmailRegistrationVerifiesCodeBeforeCreatingUser() throws Exception
    {
        Map<String, Object> form = baseForm();
        form.put("clientType", "eapp");
        form.put("email", "HR@Example.com");
        form.put("emailCode", "123456");
        stubRegistration();
        when(userService.checkEmailUnique(any(SysUser.class))).thenReturn(true);
        MockMultipartFile license = new MockMultipartFile(
                "file", "license.png", "image/png", new byte[] { 1, 2, 3 });
        when(uploadStorage.storeRegistration(license))
                .thenReturn(new PublicUploadStorage.Uploaded(
                        "/profile/storage/uploads/0/2026/12/11/test.png", "license.png", 3, "image/png"));

        service.register(form, license);

        verify(emailCodeService).verifyEnterpriseRegistrationCode("hr@example.com", "123456");
        ArgumentCaptor<SysUser> user = ArgumentCaptor.forClass(SysUser.class);
        verify(userService).registerUser(user.capture());
        assertEquals("hr@example.com", user.getValue().getEmail());
    }

    @Test
    void invalidEmailCodeFailsBeforeLicenseIsStored() throws Exception
    {
        Map<String, Object> form = baseForm();
        form.put("clientType", "eapp");
        form.put("email", "hr@example.com");
        form.put("emailCode", "000000");
        stubRegistrationChecks();
        when(userService.checkEmailUnique(any(SysUser.class))).thenReturn(true);
        doThrow(new ServiceException("邮箱验证码错误")).when(emailCodeService)
                .verifyEnterpriseRegistrationCode("hr@example.com", "000000");
        MockMultipartFile license = new MockMultipartFile(
                "file", "license.png", "image/png", new byte[] { 1, 2, 3 });

        ServiceException error = assertThrows(ServiceException.class,
                () -> service.register(form, license));

        assertEquals("邮箱验证码错误", error.getMessage());
        verify(uploadStorage, org.mockito.Mockito.never()).storeRegistration(any());
    }

    private Map<String, Object> baseForm()
    {
        Map<String, Object> form = new LinkedHashMap<>();
        form.put("companyName", "测试入驻企业");
        form.put("contactName", "张三");
        form.put("phone", "13800138000");
        form.put("username", "register-test");
        form.put("password", "123456");
        return form;
    }

    private void stubRegistration()
    {
        stubRegistrationChecks();
        when(userService.registerUser(any(SysUser.class))).thenAnswer(invocation -> {
            SysUser user = invocation.getArgument(0);
            user.setUserId(77L);
            return true;
        });
    }

    private void stubRegistrationChecks()
    {
        when(companyMapper.selectCompanyByNameExact("测试入驻企业")).thenReturn(null);
        when(userService.checkUserNameUnique(any(SysUser.class))).thenReturn(true);
        when(userService.checkPhoneUnique(any(SysUser.class))).thenReturn(true);
        SysRole role = new SysRole();
        role.setRoleId(9L);
        when(roleMapper.checkRoleKeyUnique("biz_1")).thenReturn(role);
    }
}
