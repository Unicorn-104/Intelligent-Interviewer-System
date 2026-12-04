package com.ruoyi.enterprise.service.impl;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.enterprise.mapper.TalentPoolMapper;
import com.ruoyi.system.mapper.DashboardMapper;

/**
 * 人才库：租户解析未绑定时拒绝；关怀通知批量上限、去重与文本截断。
 */
public class TalentPoolServiceImplTest
{
    private TalentPoolServiceImpl service;
    private DashboardMapper dashboardMapper;
    private TalentPoolMapper talentPoolMapper;

    @BeforeEach
    void setUp()
    {
        dashboardMapper = mock(DashboardMapper.class);
        talentPoolMapper = mock(TalentPoolMapper.class);
        service = new TalentPoolServiceImpl();
        ReflectionTestUtils.setField(service, "dashboardMapper", dashboardMapper);
        ReflectionTestUtils.setField(service, "talentPoolMapper", talentPoolMapper);
    }

    @Test
    void archiveTalentRejectsUnboundCompany()
    {
        when(dashboardMapper.selectCompanyIdByUser(101L)).thenReturn(null);
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.archiveTalent(101L, 11L, true));
        assertEquals("当前账号未绑定企业", ex.getMessage());
        verifyNoInteractions(talentPoolMapper);
    }

    @Test
    void careNotifyRejectsTooManyCandidates()
    {
        when(dashboardMapper.selectCompanyIdByUser(1L)).thenReturn(2L);
        List<Long> ids = new ArrayList<>();
        for (long i = 1; i <= 501; i++)
        {
            ids.add(i);
        }
        ServiceException ex = assertThrows(ServiceException.class,
                () -> service.careNotify(1L, ids, "标题", "正文"));
        assertEquals("单次最多向 500 名候选人发送关怀通知", ex.getMessage());
        verifyNoInteractions(talentPoolMapper);
    }

    @Test
    void careNotifyDeduplicatesAndTruncates()
    {
        when(dashboardMapper.selectCompanyIdByUser(1L)).thenReturn(2L);
        Map<String, Object> talent = new HashMap<>();
        talent.put("userId", 99L);
        when(talentPoolMapper.selectTalentById(2L, 5L)).thenReturn(talent);
        String longTitle = "T".repeat(200);
        String longContent = "C".repeat(3000);

        Map<String, Object> result = service.careNotify(1L, List.of(5L, 5L), longTitle, longContent);

        assertEquals(1, ((Number) result.get("sent")).intValue());
        verify(talentPoolMapper, times(1)).selectTalentById(2L, 5L);
        verify(talentPoolMapper, times(1)).insertCareMessage(99L, "T".repeat(120), "C".repeat(2000));
    }
}
