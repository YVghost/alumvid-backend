package com.alumvid.ubicaciones;

import java.net.http.HttpClient;
import java.time.Duration;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.*;

@Component
class AuthClient {
    record Identity(UUID id,String identification,String fullName,Set<String> roles,boolean master,boolean active,boolean mustChangePassword,Set<String> permissions) {
        Identity { permissions=permissions==null?Set.of():Set.copyOf(permissions); }
        Identity(UUID id,String identification,String fullName,Set<String> roles,boolean master,boolean active,boolean mustChangePassword) {
            this(id,identification,fullName,roles,master,active,mustChangePassword,Set.of());
        }
        boolean can(String permission) {return permissions.contains(permission);}

        boolean has(String role) { return roles.contains(role); }
    }
    private final RestClient client;
    AuthClient(@Value("${app.auth-url}") String url) {
        var factory=new JdkClientHttpRequestFactory(HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build());
        factory.setReadTimeout(Duration.ofSeconds(3));
        client=RestClient.builder().baseUrl(url).requestFactory(factory).build();
    }
    Identity identity(String authorization) {
        try {
            var identity=client.get().uri("/api/auth/me").header("Authorization",authorization).retrieve().body(Identity.class);
            if(identity==null || !identity.active()) throw new UbicacionesError(401,"Sesión inválida");
            return identity;
        } catch(RestClientResponseException e) {
            if(e.getStatusCode().value()==401 || e.getStatusCode().value()==403) throw new UbicacionesError(401,"Sesión inválida o vencida");
            throw new UbicacionesError(503,"El servicio de usuarios no está disponible");
        } catch(RestClientException e) { throw new UbicacionesError(503,"El servicio de usuarios no está disponible"); }
    }
}
