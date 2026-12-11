package com.alumvid.gateway.config;
import jakarta.servlet.*;
import jakarta.servlet.http.*;
import java.io.IOException;
import java.util.*;
import java.net.http.HttpClient;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.annotation.Order;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.*;
import org.springframework.web.filter.OncePerRequestFilter;

/** Gateway verifies domain access; each service additionally checks operation and resource. */
@Component @Order(20)
public class GatewayPermissionFilter extends OncePerRequestFilter {
    record Identity(Set<String> permissions,boolean active,boolean mustChangePassword) {}
    private final RestClient users;
    public GatewayPermissionFilter(@Value("${AUTH_SERVICE_URL:http://localhost:8081}") String origin) {
        var factory=new JdkClientHttpRequestFactory(HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build());
        factory.setReadTimeout(Duration.ofSeconds(3));
        users=RestClient.builder().baseUrl(origin).requestFactory(factory).build();
    }
    @Override protected boolean shouldNotFilter(HttpServletRequest q) {
        String path=q.getRequestURI();
        return path.equals("/api/v1/logistica/health") || path.equals("/api/logistica/health") || !path.startsWith("/api/") || "OPTIONS".equals(q.getMethod()) ||
            path.startsWith("/api/auth/") || path.startsWith("/api/v1/auth/");
    }
    @Override protected void doFilterInternal(HttpServletRequest q,HttpServletResponse r,FilterChain chain) throws IOException,ServletException {
        String bearer=q.getHeader("Authorization");
        if(bearer==null||!bearer.startsWith("Bearer ")){fail(r,401);return;}
        try {
            var actor=users.get().uri("/api/auth/me").header("Authorization",bearer).retrieve().body(Identity.class);
            if(actor==null||!actor.active()){fail(r,401);return;}
            if(actor.mustChangePassword()||!allowed(q.getRequestURI(),actor.permissions())){fail(r,403);return;}
        } catch(RestClientResponseException e) {fail(r,e.getStatusCode().value()==401?401:503);return;}
        catch(RestClientException e) {fail(r,503);return;}
        chain.doFilter(q,r);
    }
    public static boolean allowed(String path,Set<String> grants) {
        if(grants==null)return false;
        if(path.startsWith("/api/admin/")||path.startsWith("/api/v1/admin/"))return grants.contains(path.endsWith("/audit")?"AUDIT_READ":"USERS_MANAGE");
        if(path.startsWith("/api/choferes"))return grants.contains("ROUTE_READ_ALL")||grants.contains("ROUTE_OWN_READ");
        if(path.startsWith("/api/proveedores"))return grants.contains("SUPPLIERS_MANAGE")||(path.equals("/api/proveedores/directory")&&(grants.contains("STOCK_RECEIVE")||grants.contains("PURCHASES_CREATE")));
        if(path.startsWith("/api/ajustes"))return grants.contains("STOCK_ADJUST")||grants.contains("STOCK_ADJUST_REQUEST");
        if(path.startsWith("/api/notificaciones"))return true;
        if(path.startsWith("/api/reportes"))return grants.contains("DASHBOARD_READ");
        if(path.startsWith("/api/compras"))return grants.contains("PURCHASES_CREATE")||grants.contains("STOCK_RECEIVE");
        if(path.startsWith("/api/flota"))return grants.stream().anyMatch(p->p.startsWith("ROUTE_"));
        if(path.startsWith("/api/products")||path.startsWith("/api/inventario"))return grants.contains("INVENTORY_READ");
        if(path.startsWith("/api/retazos"))return grants.contains("REMNANTS_READ");
        if(path.startsWith("/api/ubicaciones"))return grants.contains("INVENTORY_READ");
        if(path.startsWith("/api/pedidos/dashboards"))return grants.contains("DASHBOARD_READ");
        if(path.startsWith("/api/pedidos"))return grants.contains("ORDERS_READ")||grants.contains("ROUTE_OWN_READ")||grants.contains("ROUTE_READ_ALL");
        if(path.startsWith("/api/logistica/")||path.startsWith("/api/v1/logistica/"))return grants.stream().anyMatch(p->p.startsWith("ROUTE_")||p.equals("GPS_READ_ALL")||p.equals("USERS_MANAGE"));
        return false;
    }
    private static void fail(HttpServletResponse r,int status) throws IOException {
        r.setStatus(status);r.setContentType("application/json;charset=UTF-8");
        r.getWriter().write("{\"message\":\""+(status==401?"Debes iniciar sesion":status==403?"No tienes permiso para este modulo":"No se pudo verificar la autorizacion")+"\"}");
    }
}
