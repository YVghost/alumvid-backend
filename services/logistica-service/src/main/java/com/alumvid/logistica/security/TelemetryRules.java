package com.alumvid.logistica.security;
import com.alumvid.logistica.model.*;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

/** No position may be published outside an active assigned work route. */
public final class TelemetryRules {
 private TelemetryRules() {}
 public static void validate(Despacho dispatch,AuthClient.Identity actor,Double lat,Double lon,Long capturedAt) {
   if(!actor.can("ROUTE_EXECUTE"))throw new ResponseStatusException(HttpStatus.FORBIDDEN,"Sin permiso de conduccion");
   if(dispatch==null || dispatch.getChofer()==null || (!actor.admin()&&!dispatch.getChofer().getId().equals(actor.id())))
     throw new ResponseStatusException(HttpStatus.FORBIDDEN,"El despacho no esta asignado a tu cuenta");
   if(dispatch.getRuta()==null || dispatch.getRuta().getEstado()!=EstadoRuta.EN_CURSO)
     throw new ResponseStatusException(HttpStatus.CONFLICT,"No se transmite GPS fuera de una ruta activa");
   if(lat==null||lon==null||!Double.isFinite(lat)||!Double.isFinite(lon)||Math.abs(lat)>90||Math.abs(lon)>180)
     throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"Coordenadas GPS invalidas");
   long now=System.currentTimeMillis();
   if(capturedAt==null||capturedAt<now-60000||capturedAt>now+5000)
     throw new ResponseStatusException(HttpStatus.BAD_REQUEST,"La captura GPS debe ser reciente; conserva su fecha original");
 }
}
