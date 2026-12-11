package com.alumvid.inventario;

import java.io.IOException;
import java.util.Set;
import jakarta.servlet.*;
import jakarta.servlet.http.*;
import org.springframework.context.annotation.*;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.web.filter.OncePerRequestFilter;

@Configuration
class InventorySecurity {
    @Bean SecurityFilterChain inventoryFilterChain(HttpSecurity http,AuthClient auth) throws Exception {
        var filter=new OncePerRequestFilter() {
            @Override protected boolean shouldNotFilter(HttpServletRequest r) {
                return !r.getRequestURI().startsWith("/api/");
            }
            @Override protected void doFilterInternal(HttpServletRequest q,HttpServletResponse r,FilterChain chain) throws ServletException,IOException {
                String token=q.getHeader("Authorization");
                if(token==null || !token.startsWith("Bearer ")) { fail(r,401,"Debes iniciar sesión"); return; }
                try {
                    var identity=auth.identity(token);
                    if(identity.mustChangePassword() ) {
                        fail(r,403,"Debes cambiar tu contraseña temporal");return;
                    }
                    var roles=identity.permissions().stream().map(SimpleGrantedAuthority::new).toList();
                    SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(identity,null,roles));
                } catch(InventoryError e) { fail(r,e.status,e.getMessage()); return; }
                chain.doFilter(q,r);
            }
        };
        return http.csrf(c->c.disable()).sessionManagement(s->s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(a->a.requestMatchers("/actuator/health", "/actuator/health/**").permitAll()
                .requestMatchers(org.springframework.http.HttpMethod.GET,"/api/inventario/catalog-events").hasAuthority("AUDIT_READ")
                .requestMatchers(org.springframework.http.HttpMethod.GET,"/api/**").hasAuthority("INVENTORY_READ")
                .requestMatchers(org.springframework.http.HttpMethod.POST,"/api/products/*/movements").hasAnyAuthority("STOCK_RECEIVE","STOCK_ADJUST")
                .requestMatchers(org.springframework.http.HttpMethod.POST,"/api/products").hasAuthority("CATALOG_CREATE")
                .requestMatchers(org.springframework.http.HttpMethod.PUT,"/api/products/*").hasAuthority("CATALOG_UPDATE")
                .requestMatchers(org.springframework.http.HttpMethod.POST,"/api/inventario/masters/*/photo").hasAuthority("PRODUCT_PHOTO_WRITE")
                .requestMatchers(org.springframework.http.HttpMethod.DELETE,"/api/inventario/masters/*/photo").hasAuthority("PRODUCT_PHOTO_WRITE")
                .requestMatchers(org.springframework.http.HttpMethod.POST,"/api/inventario/masters/*/variants").hasAuthority("VARIANTS_MANAGE")
                .requestMatchers(org.springframework.http.HttpMethod.POST,"/api/inventario/masters").hasAuthority("CATALOG_CREATE")
                .requestMatchers(org.springframework.http.HttpMethod.PUT,"/api/inventario/masters/*").hasAuthority("CATALOG_UPDATE")
                .requestMatchers("/api/**").denyAll().anyRequest().denyAll())
            .exceptionHandling(e->e.authenticationEntryPoint((q,r,x)->fail(r,401,"Debes iniciar sesión"))
                .accessDeniedHandler((q,r,x)->fail(r,403,"No tienes permisos para esta operación")))
            .addFilterBefore(filter,UsernamePasswordAuthenticationFilter.class).build();
    }
    static void fail(HttpServletResponse response,int status,String message) throws IOException {
        response.setStatus(status);response.setContentType("application/json;charset=UTF-8");
        response.getWriter().write("{\"message\":\""+message+"\"}");
    }
}
