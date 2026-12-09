package com.ruoyi.system.config;

import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpHeaders;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.util.StringUtils;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.socket.WebSocketHandler;
import org.springframework.web.socket.config.annotation.EnableWebSocket;
import org.springframework.web.socket.config.annotation.WebSocketConfigurer;
import org.springframework.web.socket.config.annotation.WebSocketHandlerRegistry;
import org.springframework.web.socket.server.HandshakeInterceptor;

import com.ruoyi.system.asr.ConferenceAsrWebSocketHandler;

/**
 * 实时字幕 WebSocket 端点注册。
 */
@Configuration
@EnableWebSocket
public class ConferenceAsrWebSocketConfig implements WebSocketConfigurer
{
    private final ConferenceAsrWebSocketHandler handler;

    /** 浏览器 Origin 白名单，逗号分隔；默认仅本机开发端口，生产跨域部署需显式配置 */
    @Value("${conference.asr.allowed-origin-patterns:http://localhost:[*],https://localhost:[*],http://127.0.0.1:[*],https://127.0.0.1:[*]}")
    private String allowedOriginPatterns;

    public ConferenceAsrWebSocketConfig(ConferenceAsrWebSocketHandler handler)
    {
        this.handler = handler;
    }

    @Override
    public void registerWebSocketHandlers(WebSocketHandlerRegistry registry)
    {
        registry.addHandler(handler, "/ws/conference-asr")
                .addInterceptors(new OriginHandshakeInterceptor(parsePatterns(allowedOriginPatterns)));
    }

    private static List<String> parsePatterns(String value)
    {
        List<String> patterns = new ArrayList<>();
        if (StringUtils.hasText(value))
        {
            for (String item : value.split(","))
            {
                String pattern = item.trim();
                if (!pattern.isEmpty())
                {
                    patterns.add(pattern);
                }
            }
        }
        return patterns;
    }

    /**
     * 浏览器握手按 Origin 白名单校验；原生客户端不带 Origin，继续依赖一次性票据鉴权。
     */
    private static final class OriginHandshakeInterceptor implements HandshakeInterceptor
    {
        private final CorsConfiguration cors = new CorsConfiguration();

        private OriginHandshakeInterceptor(List<String> patterns)
        {
            cors.setAllowedOriginPatterns(patterns);
        }

        @Override
        public boolean beforeHandshake(ServerHttpRequest request, ServerHttpResponse response,
                WebSocketHandler wsHandler, Map<String, Object> attributes)
        {
            String origin = request.getHeaders().getOrigin();
            if (!StringUtils.hasText(origin))
            {
                return true;
            }
            // 同源部署（Origin 主机与请求 Host 一致）无需额外配置
            String host = request.getHeaders().getFirst(HttpHeaders.HOST);
            try
            {
                URI originUri = URI.create(origin);
                if (host != null && host.equalsIgnoreCase(originUri.getAuthority()))
                {
                    return true;
                }
            }
            catch (IllegalArgumentException ignored)
            {
                // 非法 Origin 交由白名单判断
            }
            try
            {
                return cors.checkOrigin(origin) != null;
            }
            catch (IllegalArgumentException ex)
            {
                return false;
            }
        }

        @Override
        public void afterHandshake(ServerHttpRequest request, ServerHttpResponse response,
                WebSocketHandler wsHandler, Exception exception)
        {
        }
    }
}
