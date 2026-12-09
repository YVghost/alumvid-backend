package com.alumvid.logistica.websocket;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import java.util.*;
import com.alumvid.logistica.security.AuthClient;
import com.alumvid.logistica.repository.DespachoRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.messaging.simp.stomp.*;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
class StompAuthorizationTest {
    final AuthClient auth=mock(AuthClient.class);
    final StompAuthorization interceptor=new StompAuthorization(auth,mock(DespachoRepository.class),new ObjectMapper());
    final AuthClient.Identity driver=new AuthClient.Identity(UUID.randomUUID(),"test","Driver",Set.of("CHOFER"),false,true,false);
    @Test void anonymousCannotConnect() {var h=StompHeaderAccessor.create(StompCommand.CONNECT);assertThrows(AccessDeniedException.class,()->interceptor.preSend(MessageBuilder.createMessage(new byte[0],h.getMessageHeaders()),null));}
    @Test void driverCannotMonitorFleetOrPublishBrokerMessages() {
        when(auth.identity("Bearer valid")).thenReturn(driver);
        for(var command:List.of(StompCommand.SUBSCRIBE,StompCommand.SEND)) {
            var h=StompHeaderAccessor.create(command);h.setDestination("/topic/choferes-activos");h.setUser(new UsernamePasswordAuthenticationToken(driver,"Bearer valid",List.of()));
            assertThrows(AccessDeniedException.class,()->interceptor.preSend(MessageBuilder.createMessage(new byte[0],h.getMessageHeaders()),null));
        }
    }
    @Test void driverCanSubscribeToOwnRevocation() {
        when(auth.identity("Bearer valid")).thenReturn(driver);
        var h=StompHeaderAccessor.create(StompCommand.SUBSCRIBE);h.setDestination("/topic/choferes/"+driver.id()+"/sesion-revocada");h.setUser(new UsernamePasswordAuthenticationToken(driver,"Bearer valid",List.of()));
        assertNotNull(interceptor.preSend(MessageBuilder.createMessage(new byte[0],h.getMessageHeaders()),null));
    }
    @Test void revokingGpsPermissionBlocksExistingSubscriptionDelivery() {
        var allowed=new AuthClient.Identity(driver.id(),"test","Warehouse",Set.of("BODEGUERO"),false,true,false,Set.of("GPS_READ_ALL"));
        var revoked=new AuthClient.Identity(driver.id(),"test","Warehouse",Set.of("BODEGUERO"),false,true,false,Set.of());
        when(auth.identity("Bearer valid")).thenReturn(allowed);
        var connect=StompHeaderAccessor.create(StompCommand.CONNECT);
        connect.setSessionId("qa-session");connect.setNativeHeader("Authorization","Bearer valid");connect.setLeaveMutable(true);
        interceptor.preSend(MessageBuilder.createMessage(new byte[0],connect.getMessageHeaders()),null);
        var delivery=StompHeaderAccessor.create(StompCommand.MESSAGE);
        delivery.setSessionId("qa-session");delivery.setDestination("/topic/choferes-activos");
        var message=MessageBuilder.createMessage(new byte[0],delivery.getMessageHeaders());
        assertNotNull(interceptor.authorizeDelivery(message));
        when(auth.identity("Bearer valid")).thenReturn(revoked);
        assertNull(interceptor.authorizeDelivery(message));
    }

}
