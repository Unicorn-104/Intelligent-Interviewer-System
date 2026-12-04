package com.ruoyi.enterprise.service.impl;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.mapper.ConferenceMapper;
import com.ruoyi.system.mapper.DashboardMapper;

/**
 * 发送中心上下文：租户解析未绑定时拒绝，跨企业岗位拒绝。
 */
public class SendCenterServiceImplTest
{
    private SendCenterServiceImpl service;
    private DashboardMapper dashboardMapper;
    private ConferenceMapper conferenceMapper;

    @BeforeEach
    void setUp()
    {
        dashboardMapper = mock(DashboardMapper.class);
        conferenceMapper = mock(ConferenceMapper.class);
        service = new SendCenterServiceImpl();
        ReflectionTestUtils.setField(service, "dashboardMapper", dashboardMapper);
        ReflectionTestUtils.setField(service, "conferenceMapper", conferenceMapper);
    }

    @Test
    void getContextRejectsUnboundCompany()
    {
        when(dashboardMapper.selectCompanyIdByUser(101L)).thenReturn(null);
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.getContext(101L, 11L, 7L));
        assertEquals("当前账号未绑定企业", ex.getMessage());
        verifyNoInteractions(conferenceMapper);
    }

    @Test
    void getContextRejectsForeignPosition()
    {
        when(dashboardMapper.selectCompanyIdByUser(101L)).thenReturn(2L);
        when(conferenceMapper.selectPositionCompanyId(7L)).thenReturn(1L);
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.getContext(101L, 11L, 7L));
        assertEquals("岗位不存在或无权访问", ex.getMessage());
    }

    @Test
    void getContextRejectsMissingPositionOwner()
    {
        when(dashboardMapper.selectCompanyIdByUser(101L)).thenReturn(2L);
        when(conferenceMapper.selectPositionCompanyId(7L)).thenReturn(null);
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.getContext(101L, 11L, 7L));
        assertEquals("岗位不存在或无权访问", ex.getMessage());
    }
}
