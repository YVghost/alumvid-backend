package com.alumvid.logistica.websocket;
import com.alumvid.logistica.security.AuthClient;
import com.alumvid.logistica.repository.DespachoRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.*;
import org.springframework.messaging.*;
import org.springframework.messaging.simp.stomp.*;
import org.springframework.messaging.support.*;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.stereotype.Component;

/** Authenticate STOMP CONNECT and authorize every destination; no bearer tokens in URLs. */
@Component
public class StompAuthorization implements ChannelInterceptor {
    private final java.util.concurrent.ConcurrentMap<String,String> sessions = new java.util.concurrent.ConcurrentHashMap<>();
    private final AuthClient auth;
    private final DespachoRepository despachos;
    private final ObjectMapper json;
    public StompAuthorization(AuthClient auth, DespachoRepository despachos, ObjectMapper json) {this.auth=auth;this.despachos=despachos;this.json=json;}
    @org.springframework.transaction.annotation.Transactional(readOnly=true)
    @Override public Message<?> preSend(Message<?> message, MessageChannel channel) {
        var h=org.springframework.messaging.support.MessageHeaderAccessor.getAccessor(message,StompHeaderAccessor.class);
        if(h==null || h.getCommand()==null)return message;
        if(h.getCommand()==StompCommand.DISCONNECT){if(h.getSessionId()!=null)sessions.remove(h.getSessionId());return message;}
        if(h.getCommand()==StompCommand.CONNECT || h.getCommand()==StompCommand.STOMP) {
            var token=h.getFirstNativeHeader("Authorization");
            if(token==null || !token.startsWith("Bearer "))throw new AccessDeniedException("Authentication required");
            var actor=auth.identity(token);
            if(actor.mustChangePassword())throw new AccessDeniedException("Change temporary password first");
            h.setUser(new UsernamePasswordAuthenticationToken(actor,token,List.of()));
            if(h.getSessionId()!=null)sessions.put(h.getSessionId(),token);
            return message;
        }
        if(!(h.getUser() instanceof UsernamePasswordAuthenticationToken principal) || !(principal.getCredentials() instanceof String token))throw new AccessDeniedException("Authentication required");
        var actor=auth.identity(token);
        if(actor.mustChangePassword())throw new AccessDeniedException("Change temporary password first");
        String destination=h.getDestination();
        if(h.getCommand()==StompCommand.SUBSCRIBE) {
            boolean own=("/topic/choferes/"+actor.id()+"/sesion-revocada").equals(destination);
            boolean common="/topic/sesiones-revocadas".equals(destination);
            boolean monitoring=actor.can("GPS_READ_ALL") && (Set.of("/topic/choferes-activos","/topic/tablero-actualizado").contains(destination) || (destination!=null&&destination.matches("/topic/despachos/[0-9a-fA-F-]{36}/ubicacion")));
            if(!own&&!common&&!monitoring)throw new AccessDeniedException("Subscription not allowed");
        } else if(h.getCommand()==StompCommand.SEND) {
            if(!"/app/telemetria/enviar".equals(destination)||!actor.can("ROUTE_EXECUTE"))throw new AccessDeniedException("Send not allowed");
            try {
                var data=json.readTree((byte[])message.getPayload());
                var despacho=despachos.findById(UUID.fromString(data.path("despachoId").asText())).orElseThrow();
                if(!actor.admin()&&(despacho.getChofer()==null||!actor.id().equals(despacho.getChofer().getId())))throw new AccessDeniedException("Not your shipment");
                double lat=data.path("latitud").asDouble(Double.NaN),lon=data.path("longitud").asDouble(Double.NaN);
                com.alumvid.logistica.security.TelemetryRules.validate(despacho,actor,lat,lon,data.has("timestamp")?data.path("timestamp").asLong():null);
                if(!Double.isFinite(lat)||!Double.isFinite(lon)||Math.abs(lat)>90||Math.abs(lon)>180)throw new AccessDeniedException("Invalid coordinates");
            }catch(AccessDeniedException e){throw e;}catch(Exception e){throw new AccessDeniedException("Invalid telemetry");}
        } else if(h.getCommand()!=StompCommand.UNSUBSCRIBE)throw new AccessDeniedException("Command not allowed");
        return message;
    }
    @org.springframework.context.event.EventListener
    public void disconnected(org.springframework.web.socket.messaging.SessionDisconnectEvent event) {sessions.remove(event.getSessionId());}
    /** Revalidate outbound delivery too: an old subscription cannot retain revoked GPS access. */
    public Message<?> authorizeDelivery(Message<?> message) {
        var h=StompHeaderAccessor.wrap(message);
        String destination=h.getDestination();
        if(destination==null || !destination.startsWith("/topic/"))return message;
        String token=h.getSessionId()==null?null:sessions.get(h.getSessionId());
        if(token==null)return null;
        try {
            var actor=auth.identity(token);
            if(actor.mustChangePassword())return null;
            if(destination.equals("/topic/choferes/"+actor.id()+"/sesion-revocada") || destination.equals("/topic/sesiones-revocadas"))return message;
            return actor.can("GPS_READ_ALL")?message:null;
        } catch(RuntimeException denied) {return null;}
    }

}
