package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.Mockito;
import org.springframework.test.util.ReflectionTestUtils;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.mapper.EnterpriseSettingsMapper;

/** 企业级通过分默认比例的读取、保存和校验。 */
class EnterpriseSettingsPassScoreDefaultsTest
{
    private static final String KEY = "enterprise.pass-score.defaults.7";
    private EnterpriseSettingsMapper mapper;
    private EnterpriseSettingsServiceImpl service;

    @BeforeEach
    void setUp()
    {
        mapper = Mockito.mock(EnterpriseSettingsMapper.class);
        service = new EnterpriseSettingsServiceImpl();
        ReflectionTestUtils.setField(service, "settingsMapper", mapper);
    }

    @Test
    void returnsSystemDefaultsWhenCompanyHasNoConfig()
    {
        when(mapper.selectConfigValue(KEY)).thenReturn(null);
        Map<String, Object> values = service.passScoreDefaults(7L);
        assertEquals(30, values.get("ai"));
        assertEquals(70, values.get("exam"));
        assertEquals(70, values.get("interview"));
    }

    @Test
    void readsConfiguredValues()
    {
        when(mapper.selectConfigValue(KEY))
                .thenReturn("{\"ai\":42,\"exam\":73,\"interview\":67}");
        Map<String, Object> values = service.passScoreDefaults(7L);
        assertEquals(42, values.get("ai"));
        assertEquals(73, values.get("exam"));
        assertEquals(67, values.get("interview"));
    }

    @Test
    void savesMergedValuesAndReturnsUpdatedDefaults()
    {
        AtomicReference<String> stored = new AtomicReference<>();
        when(mapper.selectConfigValue(anyString())).thenAnswer(invocation -> stored.get());
        when(mapper.insertConfig(anyString(), eq(KEY), anyString())).thenAnswer(invocation -> {
            stored.set(invocation.getArgument(2));
            return 1;
        });

        Map<String, Object> body = new LinkedHashMap<>();
        body.put("ai", 45);
        body.put("exam", 75);
        Map<String, Object> values = service.updatePassScoreDefaults(7L, body);

        verify(mapper).insertConfig(anyString(), eq(KEY), anyString());
        assertEquals(45, values.get("ai"));
        assertEquals(75, values.get("exam"));
        assertEquals(70, values.get("interview"));
        assertEquals("{\"ai\":45,\"exam\":75,\"interview\":70}", stored.get());
    }

    @Test
    void rejectsOutOfRangeValueWithoutWriting()
    {
        when(mapper.selectConfigValue(KEY)).thenReturn(null);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("ai", 101);
        assertThrows(ServiceException.class, () -> service.updatePassScoreDefaults(7L, body));
        verify(mapper, never()).insertConfig(anyString(), anyString(), anyString());
        verify(mapper, never()).updateConfigValue(anyString(), anyString());
    }
}
