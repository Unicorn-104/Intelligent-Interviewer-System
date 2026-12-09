package com.ruoyi.system.service.impl;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Date;
import java.util.LinkedHashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import com.ruoyi.common.exception.ServiceException;
import com.ruoyi.system.domain.ImCall;
import com.ruoyi.system.mapper.ImCallMapper;
import com.ruoyi.system.mapper.ImMessageMapper;
import com.ruoyi.system.mapper.ImSessionMapper;
import com.ruoyi.system.service.ILiveKitTokenService;

@ExtendWith(MockitoExtension.class)
class ImCallServiceImplTest
{
    @Mock private ImCallMapper callMapper;
    @Mock private ImMessageMapper messageMapper;
    @Mock private ImSessionMapper sessionMapper;
    @Mock private ILiveKitTokenService liveKitTokenService;
    @InjectMocks private ImCallServiceImpl service;

    private ImCall ringingCall()
    {
        return ringingCall(ImCall.MEDIA_VIDEO);
    }

    private ImCall ringingCall(int mediaType)
    {
        ImCall call = new ImCall();
        call.setCallId(7L);
        call.setSessionId(9L);
        call.setCallerId(1L);
        call.setCalleeId(2L);
        call.setMediaType(mediaType);
        call.setStatus(ImCall.STATUS_RINGING);
        call.setRoom("CALL-test-1-2");
        call.setStartedAt(new Date());
        call.setDuration(0);
        return call;
    }

    @Test
    void callerCanGetPreviewTokenWhileRinging()
    {
        ImCall call = ringingCall();
        when(callMapper.selectCallById(7L)).thenReturn(call);
        when(liveKitTokenService.issueCallToken(1L, call.getRoom()))
                .thenReturn(new LinkedHashMap<>());

        Map<String, Object> token = service.issueCallToken(1L, 7L);

        verify(liveKitTokenService).issueCallToken(1L, call.getRoom());
        assertEquals(7L, token.get("callId"));
        assertEquals(ImCall.MEDIA_VIDEO, token.get("mediaType"));
    }

    @Test
    void callerCannotGetTokenWhileAudioCallIsRinging()
    {
        when(callMapper.selectCallById(7L))
                .thenReturn(ringingCall(ImCall.MEDIA_AUDIO));

        ServiceException error = assertThrows(
                ServiceException.class,
                () -> service.issueCallToken(1L, 7L));

        assertEquals("通话尚未接通", error.getMessage());
    }

    @Test
    void calleeCannotGetTokenWhileRinging()
    {
        when(callMapper.selectCallById(7L)).thenReturn(ringingCall());

        ServiceException error = assertThrows(
                ServiceException.class,
                () -> service.issueCallToken(2L, 7L));

        assertEquals("通话尚未接通", error.getMessage());
    }
}
