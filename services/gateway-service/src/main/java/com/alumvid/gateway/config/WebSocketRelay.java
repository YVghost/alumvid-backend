package com.alumvid.gateway.config;
import java.net.URI;
import java.util.Arrays;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.socket.*;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.config.annotation.*;
import org.springframework.web.socket.handler.*;

@Configuration
@EnableWebSocket
public class WebSocketRelay implements WebSocketConfigurer {
    private final String upstream;
    private final String[] origins;
    public WebSocketRelay(@Value("${LOGISTICA_SERVICE_URL:http://localhost:8083}") String upstream,
            @Value("${app.cors.allowed-origins:${CORS_ALLOWED_ORIGINS:http://localhost:8090,http://localhost:7357}}") String origins) {
        this.upstream=upstream.replaceFirst("^http", "ws").replaceAll("/$", "");
        this.origins=Arrays.stream(origins.split(",")).map(String::trim).toArray(String[]::new);
    }
    @Override public void registerWebSocketHandlers(WebSocketHandlerRegistry registry) {
        registry.addHandler(new RelayHandler(), "/ws-logistica", "/ws-logistica/websocket").setAllowedOrigins(origins);
    }
    @org.springframework.context.annotation.Bean
    static org.springframework.beans.factory.config.BeanPostProcessor websocketMappingOrder() {
        return new org.springframework.beans.factory.config.BeanPostProcessor() {
            @Override public Object postProcessAfterInitialization(Object bean, String name) {
                if (bean instanceof org.springframework.web.socket.server.support.WebSocketHandlerMapping mapping) mapping.setOrder(-2);
                return bean;
            }
        };
    }
    class RelayHandler extends AbstractWebSocketHandler {
        final ConcurrentHashMap<String,WebSocketSession> peers=new ConcurrentHashMap<>();
        final StandardWebSocketClient client=new StandardWebSocketClient();
        @Override public void afterConnectionEstablished(WebSocketSession session) throws Exception {
            var outbound=new ConcurrentWebSocketSessionDecorator(session,10000,1048576);
            try {
                var peer=client.execute(new AbstractWebSocketHandler() {
                    @Override protected void handleTextMessage(WebSocketSession s,TextMessage m) throws Exception {outbound.sendMessage(m);}
                    @Override protected void handleBinaryMessage(WebSocketSession s,BinaryMessage m) throws Exception {outbound.sendMessage(m);}
                    @Override public void afterConnectionClosed(WebSocketSession s,CloseStatus status) throws Exception {peers.remove(session.getId()); if(session.isOpen())session.close(status);}
                },new WebSocketHttpHeaders(),URI.create(upstream+session.getUri().getPath())).get(5,TimeUnit.SECONDS);
                peers.put(session.getId(),new ConcurrentWebSocketSessionDecorator(peer,10000,1048576));
            } catch(Exception e) {session.close(CloseStatus.SERVER_ERROR);}
        }
        @Override protected void handleTextMessage(WebSocketSession s,TextMessage m) throws Exception {var p=peers.get(s.getId());if(p!=null&&p.isOpen())p.sendMessage(m);}
        @Override protected void handleBinaryMessage(WebSocketSession s,BinaryMessage m) throws Exception {var p=peers.get(s.getId());if(p!=null&&p.isOpen())p.sendMessage(m);}
        @Override public void afterConnectionClosed(WebSocketSession s,CloseStatus status) throws Exception {var p=peers.remove(s.getId());if(p!=null&&p.isOpen())p.close(status);}
    }
}
