package com.alumvid.gateway.config;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.*;
import static org.junit.jupiter.api.Assertions.*;
class CorsFilterTest {
    final CorsDeduplicatingFilter filter = new CorsDeduplicatingFilter("https://app.mateovghost.com");
    @Test void allowedPreflight() throws Exception {
        var q = new MockHttpServletRequest("OPTIONS", "/api/auth/login");
        q.addHeader("Origin", "https://app.mateovghost.com"); q.addHeader("Access-Control-Request-Method", "POST");
        q.addHeader("Access-Control-Request-Headers", "authorization,content-type");
        var r = new MockHttpServletResponse(); filter.doFilter(q,r,(a,b)->fail("Preflight must not call backend"));
        assertEquals(200,r.getStatus()); assertEquals("https://app.mateovghost.com",r.getHeader("Access-Control-Allow-Origin"));
        assertNull(r.getHeader("Access-Control-Allow-Credentials"));
    }
    @Test void rejectsUntrustedOrigin() throws Exception {
        var q = new MockHttpServletRequest("OPTIONS", "/api/products");q.addHeader("Origin","https://evil.example");q.addHeader("Access-Control-Request-Method","GET");
        var r = new MockHttpServletResponse();filter.doFilter(q,r,(a,b)->fail("Untrusted browser blocked"));
        assertEquals(403,r.getStatus());assertNull(r.getHeader("Access-Control-Allow-Origin"));
    }
    @Test void removesBackendCorsDuplication() throws Exception {
        var q = new MockHttpServletRequest("GET", "/api/products");q.addHeader("Origin","https://app.mateovghost.com");
        var r = new MockHttpServletResponse();filter.doFilter(q,r,(a,b)-> {var h=(jakarta.servlet.http.HttpServletResponse)b;h.addHeader("Access-Control-Allow-Origin","*");h.setHeader("Access-Control-Allow-Credentials","true");h.setStatus(401);});
        assertEquals(401,r.getStatus());assertEquals(1,r.getHeaders("Access-Control-Allow-Origin").size());assertNull(r.getHeader("Access-Control-Allow-Credentials"));
    }
    @Test void nativeClientsNeedNoOrigin() throws Exception {
        var r = new MockHttpServletResponse();filter.doFilter(new MockHttpServletRequest("GET","/api/products"),r,(a,b)->((jakarta.servlet.http.HttpServletResponse)b).setStatus(401));
        assertEquals(401,r.getStatus());assertNull(r.getHeader("Access-Control-Allow-Origin"));
    }
    @Test void rejectsWildcard() {assertThrows(IllegalArgumentException.class,()->new CorsDeduplicatingFilter("*"));}
}
