package com.alumvid.notificaciones;
import java.io.IOException;
import java.time.Duration;
import java.util.*;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.*;
import jakarta.servlet.http.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.*;
import org.springframework.http.*;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;
import org.springframework.stereotype.Component;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.client.*;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.cors.*;
@Component
class ApiSupport {
 @JsonIgnoreProperties(ignoreUnknown=true)
 record Identity(UUID id,String fullName,Set<String> roles,Set<String> permissions,boolean active,boolean mustChangePassword){
  Identity{roles=roles==null?Set.of():Set.copyOf(roles);permissions=permissions==null?Set.of():Set.copyOf(permissions);}
  boolean can(String p){return permissions.contains(p);}
 }
 static class Failure extends RuntimeException {final int status;Failure(int status,String message){super(message);this.status=status;}}
 static void require(Identity actor,String...permissions){if(actor==null||Arrays.stream(permissions).noneMatch(actor::can))throw new Failure(403,"No tienes permiso para esta operacion");}
 static void page(int page,int size){if(page<0||size<1||size>100)throw new Failure(400,"Pagina mayor o igual a cero y tamano entre 1 y 100");}
 static String text(String value){return value==null?"":value.trim();}
 private final RestClient auth;
 ApiSupport(@Value("${app.auth-url}")String url){auth=client(url);}
 static RestClient client(String url){var factory=new JdkClientHttpRequestFactory(java.net.http.HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build());factory.setReadTimeout(Duration.ofSeconds(8));return RestClient.builder().baseUrl(url).requestFactory(factory).messageConverters(cs->{cs.removeIf(c->c instanceof org.springframework.http.converter.json.MappingJackson2HttpMessageConverter);cs.add(new org.springframework.http.converter.json.MappingJackson2HttpMessageConverter(new ObjectMapper().findAndRegisterModules().enable(com.fasterxml.jackson.databind.DeserializationFeature.USE_BIG_DECIMAL_FOR_FLOATS)));}).build();}
 Identity identity(String bearer){
  try{var who=auth.get().uri("/api/auth/me").header("Authorization",bearer).retrieve().body(Identity.class);if(who==null||!who.active())throw new Failure(401,"Sesion invalida");return who;}
  catch(RestClientResponseException e){throw new Failure(e.getStatusCode().value()==401?401:503,"No se pudo verificar la sesion");}
  catch(RestClientException e){throw new Failure(503,"Usuarios no esta disponible");}
 }
}
@Configuration
class Security {
 @Bean SecurityFilterChain chain(HttpSecurity http,ApiSupport support,ObjectMapper json,@Value("${app.cors-origins}")String origins)throws Exception{
  var filter=new OncePerRequestFilter(){
   protected boolean shouldNotFilter(HttpServletRequest q){return !q.getRequestURI().startsWith("/api/")||"OPTIONS".equals(q.getMethod());}
   protected void doFilterInternal(HttpServletRequest q,HttpServletResponse r,FilterChain chain)throws IOException,ServletException{
    try{var token=q.getHeader("Authorization");if(token==null||!token.startsWith("Bearer "))throw new ApiSupport.Failure(401,"Debes iniciar sesion");var who=support.identity(token);if(who.mustChangePassword())throw new ApiSupport.Failure(403,"Debes cambiar la clave temporal");SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(who,null,who.permissions().stream().map(SimpleGrantedAuthority::new).toList()));}
    catch(ApiSupport.Failure e){r.setStatus(e.status);r.setContentType("application/json;charset=UTF-8");json.writeValue(r.getWriter(),Map.of("message",e.getMessage()));return;}
    chain.doFilter(q,r);
   }
  };
  var cors=new CorsConfiguration();cors.setAllowedOrigins(Arrays.stream(origins.split(",")).map(String::trim).filter(s->!s.isBlank()).toList());cors.setAllowedMethods(List.of("GET","POST","PUT","PATCH","DELETE","OPTIONS"));cors.setAllowedHeaders(List.of("Authorization","Content-Type","X-Request-ID"));cors.setExposedHeaders(List.of("Content-Disposition"));var source=new UrlBasedCorsConfigurationSource();source.registerCorsConfiguration("/**",cors);
  return http.csrf(c->c.disable()).cors(c->c.configurationSource(source)).sessionManagement(s->s.sessionCreationPolicy(SessionCreationPolicy.STATELESS)).authorizeHttpRequests(a->a.requestMatchers("/actuator/health","/actuator/health/**").permitAll().requestMatchers("/api/**").authenticated().anyRequest().denyAll()).exceptionHandling(e->e.authenticationEntryPoint((q,r,x)->r.sendError(401)).accessDeniedHandler((q,r,x)->r.sendError(403))).addFilterBefore(filter,UsernamePasswordAuthenticationFilter.class).build();
 }
}
@RestControllerAdvice
class Errors {
 @ExceptionHandler(ApiSupport.Failure.class) ResponseEntity<?> business(ApiSupport.Failure e){return ResponseEntity.status(e.status).body(Map.of("message",e.getMessage()));}
 @ExceptionHandler(org.springframework.web.bind.MethodArgumentNotValidException.class) ResponseEntity<?> validation(org.springframework.web.bind.MethodArgumentNotValidException e){var fields=new LinkedHashMap<String,String>();for(var f:e.getBindingResult().getFieldErrors())fields.putIfAbsent(f.getField(),Objects.toString(f.getDefaultMessage(),"Valor invalido"));return ResponseEntity.badRequest().body(Map.of("message","Revisa los campos indicados","fields",fields));}
 @ExceptionHandler({org.springframework.http.converter.HttpMessageNotReadableException.class,org.springframework.web.method.annotation.MethodArgumentTypeMismatchException.class}) ResponseEntity<?> malformed(Exception e){return ResponseEntity.badRequest().body(Map.of("message","Formato de datos invalido"));}
 @ExceptionHandler(org.springframework.dao.DataIntegrityViolationException.class) ResponseEntity<?> conflict(Exception e){return ResponseEntity.status(409).body(Map.of("message","El registro esta duplicado, en uso o sus valores no son validos"));}
}
