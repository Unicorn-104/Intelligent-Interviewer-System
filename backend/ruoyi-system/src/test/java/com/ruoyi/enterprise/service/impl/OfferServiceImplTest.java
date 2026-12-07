package com.ruoyi.enterprise.service.impl;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;
import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.mapper.OfferMapper;

/**
 * Offer 管理：租户隔离、入参校验、状态迁移与个人 SMTP 限制。
 */
public class OfferServiceImplTest
{
    private OfferServiceImpl service;
    private OfferMapper offerMapper;

    @BeforeEach
    void setUp()
    {
        offerMapper = mock(OfferMapper.class);
        service = new OfferServiceImpl();
        ReflectionTestUtils.setField(service, "offerMapper", offerMapper);
    }

    @Test
    void listOffersRejectsUnboundCompany()
    {
        when(offerMapper.selectCompanyIdByUser(101L)).thenReturn(null);
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.listOffers(101L, null, 1, 10));
        assertEquals("当前账号未绑定企业", ex.getMessage());
        verify(offerMapper, never()).selectOfferList(any(), any());
    }

    @Test
    void triggerOfferRejectsForeignPosition()
    {
        when(offerMapper.selectCompanyIdByUser(103L)).thenReturn(2L);
        Map<String, Object> session = new LinkedHashMap<>();
        session.put("candidateId", 9L);
        session.put("positionId", 7L);
        when(offerMapper.selectSessionBase(11L)).thenReturn(session);
        Map<String, Object> position = new LinkedHashMap<>();
        position.put("companyId", 1L);
        when(offerMapper.selectPositionBase(7L)).thenReturn(position);

        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.triggerOffer(103L, 11L, new LinkedHashMap<>()));
        assertEquals("岗位不存在或无权访问", ex.getMessage());
        verify(offerMapper, never()).insertOffer(any(), any(), any(), any(), any());
    }

    @Test
    void triggerOfferRejectsForeignCandidate()
    {
        when(offerMapper.selectCompanyIdByUser(103L)).thenReturn(2L);
        Map<String, Object> session = new LinkedHashMap<>();
        session.put("candidateId", 9L);
        session.put("positionId", 7L);
        when(offerMapper.selectSessionBase(11L)).thenReturn(session);
        Map<String, Object> position = new LinkedHashMap<>();
        position.put("companyId", 2L);
        when(offerMapper.selectPositionBase(7L)).thenReturn(position);
        Map<String, Object> candidate = new LinkedHashMap<>();
        candidate.put("companyId", 1L);
        when(offerMapper.selectCandidateBase(9L)).thenReturn(candidate);

        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.triggerOffer(103L, 11L, new LinkedHashMap<>()));
        assertEquals("候选人不存在或无权访问", ex.getMessage());
        verify(offerMapper, never()).insertOffer(any(), any(), any(), any(), any());
    }

    @Test
    void createOfferRejectsOverlongSalary()
    {
        when(offerMapper.selectCompanyIdByUser(1L)).thenReturn(1L);
        Map<String, Object> position = new LinkedHashMap<>();
        position.put("companyId", 1L);
        when(offerMapper.selectPositionBase(7L)).thenReturn(position);
        Map<String, Object> candidate = new LinkedHashMap<>();
        candidate.put("companyId", 1L);
        when(offerMapper.selectCandidateBase(9L)).thenReturn(candidate);
        when(offerMapper.countApplication(9L, 7L)).thenReturn(1);

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("candidateId", 9L);
        body.put("positionId", 7L);
        body.put("salaryOffer", "A".repeat(51));

        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.createOffer(1L, body));
        assertEquals("薪资报价不能超过50个字符", ex.getMessage());
        verify(offerMapper, never()).insertOfferDraft(any(), any(), any(), any(), any(), any(), any());
    }

    @Test
    void withdrawOfferRejectsWhenStatusChanged()
    {
        when(offerMapper.selectCompanyIdByUser(1L)).thenReturn(1L);
        Map<String, Object> offer = new LinkedHashMap<>();
        offer.put("offerId", 5L);
        offer.put("status", 0);
        offer.put("candidateId", 9L);
        offer.put("positionId", 7L);
        when(offerMapper.selectOfferById(5L, 1L)).thenReturn(offer);
        when(offerMapper.updateOfferWithdraw(5L, "组织调整")).thenReturn(0);

        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.withdrawOffer(1L, 5L, "组织调整"));
        assertEquals("Offer 状态已变化，请刷新后重试", ex.getMessage());
    }

    @Test
    void saveMailProfileRejectsUnsafeHostAndPort()
    {
        assertMailProfileRejected("http://evil", 465, "SMTP 服务器地址不合法，请填写主机名或 IP");
        assertMailProfileRejected("127.0.0.1", 465, "SMTP 服务器地址不允许使用本机或链路本地地址");
        assertMailProfileRejected("localhost", 465, "SMTP 服务器地址不允许使用本机或链路本地地址");
        assertMailProfileRejected("smtp.qq.com", 8080, "SMTP 端口仅支持 25、465、587");
    }

    private void assertMailProfileRejected(String host, int port, String expectedMessage)
    {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("smtpHost", host);
        body.put("smtpPort", port);
        body.put("username", "hr@example.com");
        body.put("password", "secret");
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.saveMailProfile(1L, body));
        assertEquals(expectedMessage, ex.getMessage());
        verify(offerMapper, never()).upsertMailConfig(any(), any(), any(), any(), any(), any());
    }
}
