package com.ruoyi.framework.config;

import java.util.concurrent.TimeUnit;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.CacheControl;
import org.springframework.web.cors.CorsConfiguration;
import org.springframework.web.cors.UrlBasedCorsConfigurationSource;
import org.springframework.web.filter.CorsFilter;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.ResourceHandlerRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;
import com.ruoyi.common.config.RuoYiConfig;
import com.ruoyi.common.constant.Constants;
import com.ruoyi.common.utils.StringUtils;
import com.ruoyi.framework.interceptor.PageContextCleanInterceptor;
import com.ruoyi.framework.interceptor.RepeatSubmitInterceptor;

/**
 * 通用配置
 * 
 * @author ruoyi
 */
@Configuration
public class ResourcesConfig implements WebMvcConfigurer
{
    @Autowired
    private RepeatSubmitInterceptor repeatSubmitInterceptor;

    @Autowired
    private PageContextCleanInterceptor pageContextCleanInterceptor;

    /**
     * 额外允许的跨域来源（逗号分隔）。本机开发端口已默认放行，
     * 内网/域名部署在 application-docker.yml 或环境变量
     * APP_CORS_ALLOWED_ORIGIN_PATTERNS 里补充，例如 https://192.168.100.3:1269
     */
    @Value("${app.cors.allowed-origin-patterns:}")
    private String extraAllowedOrigins;

    @Override
    public void addResourceHandlers(ResourceHandlerRegistry registry)
    {
        /** 本地文件上传路径 */
        registry.addResourceHandler(Constants.RESOURCE_PREFIX + "/**")
                .addResourceLocations("file:" + RuoYiConfig.getProfile() + "/");

        /** swagger配置 */
        registry.addResourceHandler("/swagger-ui/**")
                .addResourceLocations("classpath:/META-INF/resources/webjars/springfox-swagger-ui/")
                .setCacheControl(CacheControl.maxAge(5, TimeUnit.HOURS).cachePublic());
    }

    /**
     * 自定义拦截规则
     */
    @Override
    public void addInterceptors(InterceptorRegistry registry)
    {
        registry.addInterceptor(repeatSubmitInterceptor).addPathPatterns("/**");
        // 分页线程变量兜底清理：须注册在业务拦截器之后，afterCompletion 才会最先执行
        registry.addInterceptor(pageContextCleanInterceptor).addPathPatterns("/**");
    }

    /**
     * 跨域配置
     */
    @Bean
    public CorsFilter corsFilter()
    {
        CorsConfiguration config = new CorsConfiguration();
        // 设置访问源地址（仅允许本机开发端口；生产同源部署无需跨域）
        config.addAllowedOriginPattern("http://localhost:[*]");
        config.addAllowedOriginPattern("http://127.0.0.1:[*]");
        config.addAllowedOriginPattern("https://localhost:[*]");
        config.addAllowedOriginPattern("https://127.0.0.1:[*]");
        // 内网/域名部署的额外来源（app.cors.allowed-origin-patterns，逗号分隔）
        // 浏览器对 POST/PUT/DELETE 会带 Origin 头，白名单缺了本机对外地址就会 403 Invalid CORS request
        if (StringUtils.isNotEmpty(extraAllowedOrigins))
        {
            for (String origin : extraAllowedOrigins.split(","))
            {
                String pattern = origin.trim();
                if (StringUtils.isNotEmpty(pattern))
                {
                    config.addAllowedOriginPattern(pattern);
                }
            }
        }
        // 设置访问源请求头
        config.addAllowedHeader("*");
        // 设置访问源请求方法
        config.addAllowedMethod("*");
        // 有效期 1800秒
        config.setMaxAge(1800L);
        // 添加映射路径，拦截一切请求
        UrlBasedCorsConfigurationSource source = new UrlBasedCorsConfigurationSource();
        source.registerCorsConfiguration("/**", config);
        // 返回新的CorsFilter
        return new CorsFilter(source);
    }
}