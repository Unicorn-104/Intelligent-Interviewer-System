package com.ruoyi.web.controller.system;

import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.core.domain.model.LoginUser;
import com.ruoyi.enterprise.domain.RecruitmentActivity;
import com.ruoyi.enterprise.mapper.EnterpriseHomeMapper;
import com.ruoyi.enterprise.service.EnterpriseHomeService;
import com.ruoyi.framework.web.exception.GlobalExceptionHandler;
import com.ruoyi.system.service.IDashboardService;

class EnterpriseHomeControllerTest
{
    private final EnterpriseHomeMapper mapper = mock(EnterpriseHomeMapper.class);
    private MockMvc mvc;

    @BeforeEach void setup()
    {
        DashboardController controller = new DashboardController();
        Clock clock = Clock.fixed(Instant.parse("2026-12-02T06:00:00Z"), ZoneOffset.UTC);
        ReflectionTestUtils.setField(controller, "enterpriseHomeService", new EnterpriseHomeService(mapper, clock));
        ReflectionTestUtils.setField(controller, "dashboardService", mock(IDashboardService.class));
        mvc = MockMvcBuilders.standaloneSetup(controller).setControllerAdvice(new GlobalExceptionHandler()).build();
        var login = new LoginUser(10L, 1L, new SysUser(), Set.of());
        SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(login, null, Set.of()));
    }

    @AfterEach void cleanup() { SecurityContextHolder.clearContext(); }

    @Test void homeContractUsesAuthenticatedBindingAndPreservesZeros() throws Exception
    {
        when(mapper.selectCompanyId(10L)).thenReturn(2L);
        mvc.perform(get("/system/dashboard/home").param("companyId", "999"))
            .andExpect(status().isOk()).andExpect(jsonPath("$.code").value(200))
            .andExpect(jsonPath("$.data.date").value("2026-12-02"))
            .andExpect(jsonPath("$.data.stats.applications.count").value(0))
            .andExpect(jsonPath("$.data.stats.positions.change").value(0))
            .andExpect(jsonPath("$.data.briefs").isArray());
        verify(mapper, times(2)).countActivities(eq(2L), any(), any());
    }

    @Test void activitiesHaveStableIdsAndExplicitOffset() throws Exception
    {
        when(mapper.selectCompanyId(10L)).thenReturn(2L);
        when(mapper.selectActivities(eq(2L), any(), any(), isNull(), isNull(), isNull(), eq(21)))
            .thenReturn(List.of(new RecruitmentActivity(1, 42L, 7L, "Test role", java.time.LocalDateTime.parse("2026-12-02T10:00:00"))));
        mvc.perform(get("/system/dashboard/activities"))
            .andExpect(status().isOk()).andExpect(jsonPath("$.data.items[0].id").value("1-42"))
            .andExpect(jsonPath("$.data.items[0].kind").value("application"))
            .andExpect(jsonPath("$.data.items[0].occurredAt").value("2026-12-02T10:00:00+08:00"));
    }

    @Test void unboundAccountsCannotQueryAnyCompany() throws Exception
    {
        when(mapper.selectCompanyId(10L)).thenReturn(null);
        mvc.perform(get("/system/dashboard/home").param("companyId", "2"))
            .andExpect(jsonPath("$.code").value(403));
        verify(mapper, never()).countActivities(anyLong(), any(), any());
    }

    @Test void invalidPagingReturnsBusinessErrorRatherThanUnboundedQuery() throws Exception
    {
        mvc.perform(get("/system/dashboard/activities").param("pageSize", "1000"))
            .andExpect(jsonPath("$.code").value(400));
        mvc.perform(get("/system/dashboard/activities").param("cursor", "invalid!"))
            .andExpect(jsonPath("$.code").value(400));
        verifyNoInteractions(mapper);
    }
}
