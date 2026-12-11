package com.alumvid.logistica.controller;
import java.util.*;import java.time.*;import jakarta.validation.Valid;import jakarta.validation.constraints.*;
import com.alumvid.logistica.security.Sesion;import com.alumvid.logistica.service.LogisticaService;
import org.springframework.web.bind.annotation.*;import org.springframework.http.HttpStatus;import org.springframework.web.server.ResponseStatusException;import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.transaction.annotation.Transactional;
@RestController @RequestMapping("/api/v1/logistica/gps")
public class GpsHistoryController {
 public record Observation(@NotNull UUID id,@NotNull UUID dispatchId,@NotNull Long timestamp,@NotNull @DecimalMin("-90") @DecimalMax("90")Double latitude,@NotNull @DecimalMin("-180") @DecimalMax("180")Double longitude,@NotNull @DecimalMin(value="0",inclusive=false) @DecimalMax("100")Double accuracyM,@NotNull Boolean mocked,@DecimalMin("0") @DecimalMax("250")Double speedKmh,@DecimalMin("0") @DecimalMax("360")Double heading){}
 public record Batch(@NotEmpty @Size(max=200)List<@Valid Observation> observations){}
 private final JdbcTemplate db;private final LogisticaService logistics;
 public GpsHistoryController(JdbcTemplate d,LogisticaService l){db=d;logistics=l;}
 @PostMapping("/batch") @Transactional public Object receive(@Valid @RequestBody Batch b){var actor=Sesion.actor();if(!actor.can("ROUTE_EXECUTE"))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Sin permiso para GPS");Set<UUID> routes=new HashSet<>();var accepted=new ArrayList<UUID>();
  for(var p:b.observations()){
   if(Boolean.TRUE.equals(p.mocked())||!Double.isFinite(p.latitude())||!Double.isFinite(p.longitude())||!Double.isFinite(p.accuracyM()))throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Observacion GPS invalida o simulada");
   Instant observed=Instant.ofEpochMilli(p.timestamp()),now=Instant.now();if(observed.isAfter(now.plusSeconds(5))||observed.isBefore(now.minus(Duration.ofDays(365))))throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Fecha GPS fuera del historial permitido");
   var rows=db.queryForList("SELECT d.chofer_id,d.ruta_id,r.fecha_inicio,r.fecha_fin,r.return_pending,r.return_confirmed_at,r.estado FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id WHERE d.id=?",p.dispatchId());if(rows.isEmpty())throw new ResponseStatusException(HttpStatus.NOT_FOUND,"Despacho no encontrado");var r=rows.getFirst();
   if(!actor.id().equals(r.get("chofer_id")))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"La observacion debe pertenecer a tu ruta");
   if(r.get("fecha_inicio")==null)throw new ResponseStatusException(HttpStatus.CONFLICT,"La ruta no se ha iniciado");
   Instant start=((java.sql.Timestamp)r.get("fecha_inicio")).toLocalDateTime().atZone(ZoneId.systemDefault()).toInstant();
   if(observed.isBefore(start.minusSeconds(5)))throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"GPS anterior al inicio de ruta");
   Object end=r.get("return_confirmed_at")!=null?r.get("return_confirmed_at"):Boolean.TRUE.equals(r.get("return_pending"))?null:r.get("fecha_fin");
   if(end!=null&&observed.isAfter(((java.sql.Timestamp)end).toLocalDateTime().atZone(ZoneId.systemDefault()).toInstant().plusSeconds(5)))throw new ResponseStatusException(HttpStatus.CONFLICT,"GPS posterior al cierre de ruta");
   if(!"EN_CURSO".equals(r.get("estado"))&&!Boolean.TRUE.equals(r.get("return_pending"))&&end==null)throw new ResponseStatusException(HttpStatus.CONFLICT,"No se captura fuera de la ruta");
   var old=db.queryForList("SELECT driver_id,dispatch_id,latitude,longitude,observed_at FROM logistica.gps_observation WHERE id=?",p.id());
   if(!old.isEmpty()){var o=old.getFirst();if(!actor.id().equals(o.get("driver_id"))||!p.dispatchId().equals(o.get("dispatch_id"))||Double.compare(((Number)o.get("latitude")).doubleValue(),p.latitude())!=0||Double.compare(((Number)o.get("longitude")).doubleValue(),p.longitude())!=0||!((java.sql.Timestamp)o.get("observed_at")).toInstant().equals(observed))throw new ResponseStatusException(HttpStatus.CONFLICT,"Identificador GPS ya utilizado");}
   else db.update("INSERT INTO logistica.gps_observation(id,driver_id,route_id,dispatch_id,observed_at,latitude,longitude,accuracy_m,speed_kmh,heading) VALUES (?,?,?,?,?,?,?,?,?,?)",p.id(),actor.id(),r.get("ruta_id"),p.dispatchId(),java.sql.Timestamp.from(observed),p.latitude(),p.longitude(),p.accuracyM(),p.speedKmh()==null?0:p.speedKmh(),p.heading()==null?0:p.heading());
   routes.add((UUID)r.get("ruta_id"));accepted.add(p.id());
  }
  // The location transaction commits first; callers can then confirm physical return.
  return Map.of("accepted",accepted,"routes",routes);
 }
 @GetMapping("/history") public Object history(@RequestParam UUID routeId,@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="200")int size){if(page<0||size<1||size>500)throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Pagina invalida");Sesion.exigirConsulta(logistics.choferDeRuta(routeId));return Map.of("items",db.queryForList("SELECT id,dispatch_id,observed_at,latitude,longitude,accuracy_m,speed_kmh FROM logistica.gps_observation WHERE route_id=? ORDER BY observed_at,id LIMIT ? OFFSET ?",routeId,size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM logistica.gps_observation WHERE route_id=?",Long.class,routeId));}
}
