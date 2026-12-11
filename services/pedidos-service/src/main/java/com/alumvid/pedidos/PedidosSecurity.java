package com.alumvid.pedidos;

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
import org.springframework.http.HttpMethod;

@Configuration
class PedidosSecurity {
    @Bean SecurityFilterChain pedidosChain(HttpSecurity http,AuthClient auth) throws Exception {
        var filter=new OncePerRequestFilter() {
            protected boolean shouldNotFilter(HttpServletRequest r) {return !r.getRequestURI().startsWith("/api/");}
            protected void doFilterInternal(HttpServletRequest q,HttpServletResponse r,FilterChain chain) throws IOException,ServletException {
                String token=q.getHeader("Authorization");
                if(token==null||!token.startsWith("Bearer ")) {fail(r,401,"Debes iniciar sesion");return;}
                try {
                    var actor=auth.identity(token);
                    if(actor.mustChangePassword()) {fail(r,403,"Debes cambiar la clave temporal");return;}
                    SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(actor,null,actor.permissions().stream().map(SimpleGrantedAuthority::new).toList()));
                } catch(PedidosError e) {fail(r,e.status,e.getMessage());return;}
                chain.doFilter(q,r);
            }
        };
        return http.csrf(c->c.disable()).sessionManagement(s->s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .authorizeHttpRequests(a->a.requestMatchers("/actuator/health", "/actuator/health/**").permitAll()
                .requestMatchers("/api/pedidos/dashboards", "/api/pedidos/dashboards/**").hasAuthority("DASHBOARD_READ")
                .requestMatchers(org.springframework.http.HttpMethod.GET,"/api/pedidos/orders/*","/api/pedidos/shipments/*/items").hasAnyAuthority("ORDERS_READ","ROUTE_OWN_READ","ROUTE_READ_ALL")
                .requestMatchers(org.springframework.http.HttpMethod.GET,"/api/pedidos/deliveries/pending").hasAnyAuthority("ORDERS_READ","ROUTE_READ_ALL")
                .requestMatchers(org.springframework.http.HttpMethod.GET,"/api/**").hasAuthority("ORDERS_READ")
                .requestMatchers("/api/pedidos/availability").hasAuthority("INVENTORY_READ")
                .requestMatchers("/api/pedidos/clients","/api/pedidos/clients/*").hasAuthority("CLIENTS_MANAGE")
                .requestMatchers("/api/pedidos/orders/*/schedule-pickup").hasAuthority("ORDERS_CREATE")
                .requestMatchers("/api/pedidos/orders","/api/pedidos/orders/*/confirm","/api/pedidos/orders/*/retry").hasAuthority("ORDERS_CREATE")
                .requestMatchers("/api/pedidos/orders/*/cancel").hasAuthority("ORDERS_CANCEL")
                .requestMatchers("/api/pedidos/orders/*/start-preparation","/api/pedidos/orders/*/prepare","/api/pedidos/orders/*/preparation-preview").hasAuthority("ORDERS_PREPARE")
                .requestMatchers("/api/pedidos/orders/*/dispatch").hasAuthority("ORDERS_DISPATCH")
                .requestMatchers("/api/pedidos/orders/*/deliver").hasAuthority("ORDERS_PICKUP")
                .requestMatchers("/api/pedidos/orders/*/receive-return","/api/pedidos/shipments/*/receive-return").hasAuthority("RETURNS_RECEIVE")
                .requestMatchers("/api/pedidos/orders/*/shipments","/api/pedidos/shipments/*/release").hasAnyAuthority("ORDERS_DISPATCH","ROUTE_CREATE")
                .requestMatchers(org.springframework.http.HttpMethod.PUT,"/api/pedidos/shipments/driver").hasAuthority("ROUTE_ASSIGN")
                .requestMatchers("/api/pedidos/orders/*/delay","/api/pedidos/orders/*/resume").hasAnyAuthority("ORDERS_CREATE","ORDERS_PREPARE")
                .anyRequest().denyAll())
            .exceptionHandling(e->e.authenticationEntryPoint((q,r,x)->fail(r,401,"Debes iniciar sesion")).accessDeniedHandler((q,r,x)->fail(r,403,"Sin permisos")))
            .addFilterBefore(filter,UsernamePasswordAuthenticationFilter.class).build();
    }
    static void fail(HttpServletResponse r,int status,String message) throws IOException {r.setStatus(status);r.setContentType("application/json;charset=UTF-8");r.getWriter().write("{\"message\":\""+message+"\"}");}
}
