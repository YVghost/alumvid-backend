package com.alumvid.logistica.websocket;

import com.alumvid.logistica.dto.TelemetriaGpsPayload;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Controller;

/**
 * Controlador WebSocket STOMP para recepcion y retransmision en tiempo real
 * de coordenadas GPS desde la app movil del chofer hacia el panel administrativo.
 */
@Controller
@RequiredArgsConstructor
@Slf4j
public class TelemetriaWebSocketController {

    private final SimpMessagingTemplate messagingTemplate;
    private final com.alumvid.logistica.security.AuthClient authorization;
    private final com.alumvid.logistica.repository.DespachoRepository dispatches;

    @org.springframework.transaction.annotation.Transactional(readOnly=true)
    @MessageMapping("/telemetria/enviar")
    public void recibirYRetransmitirTelemetria(@Payload TelemetriaGpsPayload payload, java.security.Principal principal) {
        if (payload == null || payload.getDespachoId() == null) {
            return;
        }

        if (!(principal instanceof org.springframework.security.core.Authentication authentication)
                || !(authentication.getCredentials() instanceof String token)) return;
        var actor=authorization.identity(token);
        var dispatch=dispatches.findById(payload.getDespachoId()).orElseThrow(()->new org.springframework.security.access.AccessDeniedException("Despacho no encontrado"));
        com.alumvid.logistica.security.TelemetryRules.validate(dispatch,actor,payload.getLatitud(),payload.getLongitud(),payload.getTimestamp());
        payload.setChoferId(dispatch.getChofer().getId());payload.setChoferNombre(dispatch.getChofer().getNombre());

        // 1. Difusion especifica para el despacho particular que el admin esta monitoreando
        String canalDespacho = "/topic/despachos/" + payload.getDespachoId() + "/ubicacion";
        messagingTemplate.convertAndSend(canalDespacho, payload);

        // 2. Difusion general para el mapa de flota global
        messagingTemplate.convertAndSend("/topic/choferes-activos", payload);
    }
}
