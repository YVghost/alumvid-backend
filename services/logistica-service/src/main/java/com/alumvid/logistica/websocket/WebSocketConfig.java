package com.alumvid.logistica.websocket;

import org.springframework.context.annotation.Configuration;
import org.springframework.messaging.simp.config.MessageBrokerRegistry;
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer;

/**
 * Configuracion del broker de mensajes WebSocket con protocolo STOMP
 * para streaming bidireccional de telemetria GPS en tiempo real.
 */
@Configuration
@EnableWebSocketMessageBroker
public class WebSocketConfig implements WebSocketMessageBrokerConfigurer {
    private final StompAuthorization authorization;
    private final String[] origins;
    public WebSocketConfig(StompAuthorization authorization, @org.springframework.beans.factory.annotation.Value("${app.cors.allowed-origins:${CORS_ALLOWED_ORIGINS:http://localhost:8090,http://localhost:7357}}") String origins) {
        this.authorization=authorization;
        this.origins=java.util.Arrays.stream(origins.split(",")).map(String::trim).toArray(String[]::new);
    }
    @Override public void configureClientOutboundChannel(org.springframework.messaging.simp.config.ChannelRegistration registration) {
        registration.interceptors(new org.springframework.messaging.support.ChannelInterceptor() {
            @Override public org.springframework.messaging.Message<?> preSend(org.springframework.messaging.Message<?> message,org.springframework.messaging.MessageChannel channel) {
                return authorization.authorizeDelivery(message);
            }
        });
    }
    @Override public void configureClientInboundChannel(org.springframework.messaging.simp.config.ChannelRegistration registration) {registration.interceptors(authorization);}


    @Override
    public void configureMessageBroker(MessageBrokerRegistry config) {
        // Prefijo para suscripciones de clientes (ej. /topic/despachos/{id}/ubicacion)
        config.enableSimpleBroker("/topic");
        // Prefijo para mensajes enviados desde clientes hacia el servidor (ej. /app/telemetria/enviar)
        config.setApplicationDestinationPrefixes("/app");
    }

    @Override
    public void registerStompEndpoints(StompEndpointRegistry registry) {
        // Endpoint WebSocket principal con soporte SockJS para navegadores y conexion pura para apps moviles
        registry.addEndpoint("/ws-logistica")
                .setAllowedOrigins(origins)
                .withSockJS();

        registry.addEndpoint("/ws-logistica")
                .setAllowedOrigins(origins);
    }
}
