package com.alumvid.gateway.config;

import jakarta.servlet.*;
import jakarta.servlet.http.*;
import java.io.IOException;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.cors.*;

/** Gateway owns CORS: exact origins in production, no browser cookie authentication. */
@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
public class CorsDeduplicatingFilter implements Filter {
    private final CorsConfiguration config = new CorsConfiguration();
    public CorsDeduplicatingFilter(@Value("${app.cors.allowed-origins:${CORS_ALLOWED_ORIGINS:http://localhost:8090,http://localhost:7357}}") String origins) {
        var allowed = Arrays.stream(origins.split(",")).map(String::trim).filter(s -> !s.isEmpty()).toList();
        if (allowed.isEmpty() || allowed.stream().anyMatch(s -> s.contains("*")))
            throw new IllegalArgumentException("Configure explicit CORS_ALLOWED_ORIGINS without wildcards");
        config.setAllowedOrigins(allowed);
        config.setAllowedMethods(List.of("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"));
        config.setAllowedHeaders(List.of("Authorization", "Content-Type", "Accept", "X-Requested-With"));
        config.setExposedHeaders(List.of("Content-Disposition"));
        config.setAllowCredentials(false);
        config.setMaxAge(3600L);
    }
    @Override public void doFilter(ServletRequest req, ServletResponse res, FilterChain chain) throws IOException, ServletException {
        var request = (HttpServletRequest) req;
        var response = (HttpServletResponse) res;
        if (!new DefaultCorsProcessor().processRequest(config, request, response) || CorsUtils.isPreFlightRequest(request)) return;
        chain.doFilter(request, new HttpServletResponseWrapper(response) {
            private boolean cors(String name) { return name != null && name.toLowerCase(Locale.ROOT).startsWith("access-control-"); }
            @Override public void addHeader(String n, String v) { if (!cors(n)) super.addHeader(n, v); }
            @Override public void setHeader(String n, String v) { if (!cors(n)) super.setHeader(n, v); }
        });
    }
}
