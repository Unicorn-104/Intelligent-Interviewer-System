package com.ruoyi.web.controller.system;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;

import com.ruoyi.framework.web.service.SysRegisterService;
import com.ruoyi.system.service.IEnterpriseRegisterService;
import com.ruoyi.system.service.ISysConfigService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.multipart.MultipartFile;

/** E-App 企业注册最终提交：表单与营业执照必须一次请求绑定。 */
class SysRegisterControllerTest
{
    private final ISysConfigService configService = mock(ISysConfigService.class);
    private final IEnterpriseRegisterService enterpriseRegisterService = mock(IEnterpriseRegisterService.class);
    private MockMvc mvc;

    @BeforeEach
    void setup()
    {
        when(configService.selectCaptchaEnabled()).thenReturn(false);
        SysRegisterController controller = new SysRegisterController();
        ReflectionTestUtils.setField(controller, "registerService", mock(SysRegisterService.class));
        ReflectionTestUtils.setField(controller, "configService", configService);
        ReflectionTestUtils.setField(controller, "enterpriseRegisterService", enterpriseRegisterService);
        mvc = MockMvcBuilders.standaloneSetup(controller).build();
    }

    @Test
    void finalSubmitBindsBusinessFieldsAndLicenseInOneMultipartRequest() throws Exception
    {
        MockMultipartFile license = new MockMultipartFile(
                "file", "license.png", "image/png", new byte[] { 1, 2, 3 });

        mvc.perform(multipart("/register/enterprise/apply")
                        .file(license)
                        .param("companyName", "测试入驻企业")
                        .param("clientType", "eapp")
                        .param("username", "register-test"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(200));

        @SuppressWarnings("unchecked")
        ArgumentCaptor<Map<String, Object>> body = ArgumentCaptor.forClass(Map.class);
        ArgumentCaptor<MultipartFile> file = ArgumentCaptor.forClass(MultipartFile.class);
        verify(enterpriseRegisterService).register(body.capture(), file.capture());
        assertEquals("测试入驻企业", body.getValue().get("companyName"));
        assertEquals("eapp", body.getValue().get("clientType"));
        assertEquals("register-test", body.getValue().get("username"));
        assertEquals("license.png", file.getValue().getOriginalFilename());
    }
}
