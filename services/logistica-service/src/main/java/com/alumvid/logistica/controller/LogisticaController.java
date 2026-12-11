package com.alumvid.logistica.controller;

import com.alumvid.logistica.dto.*;
import com.alumvid.logistica.security.Sesion;
import com.alumvid.logistica.service.LogisticaService;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Rutas de reparto, paradas, choferes en ruta, GPS y prueba de entrega.
 * La seguridad por rol está en LogisticaSecurity; aquí se valida la propiedad
 * (un chofer solo opera sus rutas).
 */
@RestController
@RequestMapping("/api/v1/logistica")
@RequiredArgsConstructor

public class LogisticaController {

    private final LogisticaService logisticaService;
    private final org.springframework.jdbc.core.JdbcTemplate receiverJdbc;
    private final SimpMessagingTemplate messagingTemplate;
    private final com.alumvid.logistica.repository.DespachoRepository telemetryDispatches;
    private final Map<String, TelemetriaGpsPayload> ultimasUbicaciones = new ConcurrentHashMap<>();

    @GetMapping("/health")
    public ResponseEntity<Map<String, String>> healthCheck() {
        return ResponseEntity.ok(Map.of("status", "UP", "service", "logistica-service"));
    }

    // ---------------------------------------------------------------- choferes

    @GetMapping("/choferes")
    public List<ChoferResponse> listarChoferes() {
        var all=logisticaService.listarChoferes();
        return Sesion.planificaBodega()?all:all.stream().filter(c->c.getId().equals(Sesion.actor().id())).toList();
    }

    @GetMapping("/choferes/{idChofer}/rutas")
    public List<RutaResponse> listarRutasPorChofer(@PathVariable UUID idChofer) {
        Sesion.exigirConsulta(idChofer);
        return logisticaService.listarRutasPorChofer(idChofer);
    }

    @GetMapping("/choferes/{idChofer}/despachos-hoy")
    public List<DespachoResponse> listarDespachosHoyChofer(@PathVariable UUID idChofer) {
        Sesion.exigirConsulta(idChofer);
        return logisticaService.listarDespachosHoyChofer(idChofer);
    }

    // ---------------------------------------------------------------- rutas (planificación)

    @GetMapping("/rutas")
    public List<RutaResponse> listarRutas() {
        return Sesion.planificaBodega()?logisticaService.listarRutas():logisticaService.listarRutasPorChofer(Sesion.actor().id());
    }

    @GetMapping("/rutas/{id}")
    public RutaResponse obtenerRutaPorId(@PathVariable UUID id) {
        Sesion.exigirConsulta(logisticaService.choferDeRuta(id));
        return logisticaService.obtenerRutaPorId(id);
    }

    /** Crea una ruta con un chofer disponible y, opcionalmente, sus primeros pedidos. */
    @PostMapping("/rutas")
    public ResponseEntity<RutaResponse> crearRuta(@Valid @RequestBody CrearRutaSimpleRequest request) {
        Sesion.exigirPlanificacion(request.getChoferId());
        return ResponseEntity.status(HttpStatus.CREATED).body(logisticaService.crearRuta(request));
    }

    @PostMapping("/rutas/{id}/pedidos")
    public RutaResponse agregarPedidos(@PathVariable UUID id, @Valid @RequestBody AgregarPedidosRequest request) {
        return logisticaService.agregarPedidos(id, request);
    }

    @PutMapping("/rutas/{rutaId}/destinos/{despachoId}/carga")
    public RutaResponse modificarCarga(@PathVariable UUID rutaId, @PathVariable UUID despachoId,
                                       @Valid @RequestBody ModificarCargaRequest request) {
        return logisticaService.modificarCarga(rutaId, despachoId, request);
    }

    @DeleteMapping("/rutas/{rutaId}/destinos/{despachoId}")
    public RutaResponse eliminarDestinoRuta(@PathVariable UUID rutaId, @PathVariable UUID despachoId) {
        return logisticaService.eliminarDestinoRuta(rutaId, despachoId);
    }

    @PutMapping("/rutas/{id}/chofer")
    public RutaResponse asignarChoferRuta(@PathVariable UUID id, @Valid @RequestBody AsignarChoferRutaRequest request) {
        return logisticaService.asignarChoferRuta(id, request.getChoferId());
    }

    @PostMapping("/rutas/{id}/iniciar")
    public RutaResponse iniciarRuta(@PathVariable UUID id) {
        Sesion.exigirPropietario(logisticaService.choferDeRuta(id));
        return logisticaService.aceptarEIniciarRutaConsolidada(id);
    }

    @PostMapping("/rutas/{id}/cancelar")
    public RutaResponse cancelarRutaConsolidada(@PathVariable UUID id, @RequestBody(required = false) Map<String, String> payload) {
        return logisticaService.cancelarRutaConsolidada(id, payload != null ? payload.get("motivo") : null);
    }

    @PostMapping("/rutas/{id}/completar")
    public RutaResponse completarRutaConsolidada(@PathVariable UUID id) {
        Sesion.exigirPropietario(logisticaService.choferDeRuta(id));
        return logisticaService.completarRutaConsolidada(id);
    }

    @DeleteMapping("/rutas/{id}")
    public Map<String, String> eliminarRuta(@PathVariable UUID id) {
        logisticaService.eliminarRuta(id);
        return Map.of("mensaje", "Ruta eliminada");
    }

    @PostMapping("/rutas/{id}/optimizar-chofer")
    public RutaResponse optimizarRutaChofer(@PathVariable UUID id,
                                            @RequestParam(required = false) Double latitud,
                                            @RequestParam(required = false) Double longitud) {
        Sesion.exigirPropietario(logisticaService.choferDeRuta(id));
        return logisticaService.optimizarRutaPorChofer(id, latitud, longitud);
    }

    // ---------------------------------------------------------------- paradas (chofer en ruta)

    @GetMapping("/despachos")
    public List<DespachoResponse> listarDespachos() {
        return logisticaService.listarDespachos();
    }

    @PostMapping("/despachos/{id}/aceptar-inicio")
    public DespachoResponse aceptarEIniciarRuta(@PathVariable UUID id) {
        Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return logisticaService.aceptarEIniciarRuta(id);
    }

    @PostMapping("/despachos/{id}/cancelar")
    public DespachoResponse cancelarParada(@PathVariable UUID id, @RequestBody(required = false) Map<String, String> payload) {
        Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return logisticaService.cancelarRuta(id, payload != null ? payload.get("motivo") : null);
    }

    @PostMapping("/despachos/{id}/reintentar")
    public DespachoResponse reintentarParada(@PathVariable UUID id) {
        Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return logisticaService.reintentarParada(id);
    }

    @PostMapping("/despachos/{id}/cerrar-entrega")
    public DespachoResponse cerrarEntrega(@PathVariable UUID id, @Valid @RequestBody CerrarEntregaRequest request) {
        Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return logisticaService.cerrarEntrega(id, request);
    }

    @GetMapping("/despachos/{id}/receptor")
    public Object receptorReal(@PathVariable UUID id){
        if(!Sesion.actor().can("ORDERS_READ")&&!Sesion.actor().can("ROUTE_READ_ALL"))Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return receiverJdbc.queryForList("SELECT name,phone,identification,recorded_at FROM logistica.delivery_receiver WHERE dispatch_id=?",id);
    }
    @GetMapping("/despachos/{id}/evidencia")
    public EvidenciaPodResponse obtenerEvidenciaPod(@PathVariable UUID id) {
        if(!Sesion.actor().can("ORDERS_READ") && !Sesion.actor().can("ROUTE_READ_ALL"))Sesion.exigirPropietario(logisticaService.choferDeDespacho(id));
        return logisticaService.obtenerEvidenciaPod(id);
    }

    // ---------------------------------------------------------------- telemetría

    @org.springframework.transaction.annotation.Transactional(readOnly=true)
    @PostMapping("/telemetria")
    public Map<String, Object> recibirTelemetriaHttp(@RequestBody TelemetriaGpsPayload payload) {
        var actor = Sesion.actor();
        if (payload == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Ubicación vacía");
        if (payload == null || payload.getDespachoId() == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Selecciona un despacho asignado");
        var dispatch=telemetryDispatches.findById(payload.getDespachoId()).orElseThrow(()->new ResponseStatusException(HttpStatus.NOT_FOUND,"Despacho no encontrado"));
        com.alumvid.logistica.security.TelemetryRules.validate(dispatch,actor,payload.getLatitud(),payload.getLongitud(),payload.getTimestamp());
        payload.setChoferId(dispatch.getChofer().getId());
        payload.setChoferNombre(dispatch.getChofer().getNombre());
        if (payload.getChoferId() != null) ultimasUbicaciones.put(payload.getChoferId().toString(), payload);
        if (payload.getDespachoId() != null) {
            messagingTemplate.convertAndSend("/topic/despachos/" + payload.getDespachoId() + "/ubicacion", payload);
        }
        messagingTemplate.convertAndSend("/topic/choferes-activos", payload);
        return Map.of("status", "RECEIVED", "timestamp", System.currentTimeMillis());
    }

    @GetMapping("/telemetria/activa")
    public Collection<TelemetriaGpsPayload> obtenerTelemetriaActiva() {
        var recent=receiverJdbc.query("SELECT DISTINCT ON(g.driver_id) g.driver_id,g.dispatch_id,c.nombre,g.latitude,g.longitude,g.speed_kmh,g.heading,g.observed_at FROM logistica.gps_observation g JOIN logistica.choferes c ON c.id=g.driver_id JOIN logistica.rutas r ON r.id=g.route_id WHERE (r.estado='EN_CURSO' OR r.return_pending) AND g.observed_at>=CURRENT_TIMESTAMP-interval '60 seconds' AND g.observed_at<=CURRENT_TIMESTAMP+interval '5 seconds' ORDER BY g.driver_id,g.observed_at DESC",(rs,n)->TelemetriaGpsPayload.builder().choferId(rs.getObject("driver_id",UUID.class)).despachoId(rs.getObject("dispatch_id",UUID.class)).choferNombre(rs.getString("nombre")).latitud(rs.getDouble("latitude")).longitud(rs.getDouble("longitude")).velocidadKmh(rs.getDouble("speed_kmh")).rumbo(rs.getDouble("heading")).timestamp(rs.getTimestamp("observed_at").getTime()).build());
        var merged=new java.util.LinkedHashMap<UUID,TelemetriaGpsPayload>();
        long now=System.currentTimeMillis();
        ultimasUbicaciones.values().removeIf(p->p.getTimestamp()==null||p.getTimestamp()<now-60000||p.getTimestamp()>now+5000);
        for(var p:ultimasUbicaciones.values())if(Boolean.TRUE.equals(receiverJdbc.queryForObject("SELECT EXISTS(SELECT 1 FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id WHERE d.id=? AND (r.estado='EN_CURSO' OR r.return_pending))",Boolean.class,p.getDespachoId())))merged.put(p.getChoferId(),p);
        for(var p:recent){var old=merged.get(p.getChoferId());if(old==null||old.getTimestamp()<p.getTimestamp())merged.put(p.getChoferId(),p);}
        return merged.values();
    }

    @PostMapping("/notificaciones/sesion-revocada")
    public Map<String, Object> notificarSesionRevocada(@RequestBody(required = false) Map<String, String> body) {
        String userId = body != null ? body.get("userId") : null;
        if (userId != null && !userId.isBlank()) {
            messagingTemplate.convertAndSend("/topic/choferes/" + userId + "/sesion-revocada",
                    Map.of("tipo", "SESION_REVOCADA", "userId", userId, "mensaje", "Sesion revocada por el administrador"));
        }
        messagingTemplate.convertAndSend("/topic/sesiones-revocadas",
                Map.of("tipo", "SESION_REVOCADA", "userId", userId != null ? userId : ""));
        return Map.of("success", true);
    }
}
