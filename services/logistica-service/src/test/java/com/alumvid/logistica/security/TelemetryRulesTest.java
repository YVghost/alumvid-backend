package com.alumvid.logistica.security;
import java.util.*;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import com.alumvid.logistica.model.*;
import org.springframework.web.server.ResponseStatusException;
class TelemetryRulesTest {
 private final UUID id=UUID.randomUUID();
 private final AuthClient.Identity driver=new AuthClient.Identity(id,"QA","Seller",Set.of("VENDEDOR"),false,true,false,Set.of("ROUTE_EXECUTE"));
 private Despacho dispatch(UUID owner,EstadoRuta state) {
   return Despacho.builder().chofer(Chofer.builder().id(owner).build()).ruta(Ruta.builder().estado(state).build()).build();
 }
 @Test void delegatedDriverCanTransmitOnlyOwnActiveRoute() {
   assertDoesNotThrow(()->TelemetryRules.validate(dispatch(id,EstadoRuta.EN_CURSO),driver,-2.9,-79.0,System.currentTimeMillis()));
   assertThrows(ResponseStatusException.class,()->TelemetryRules.validate(dispatch(UUID.randomUUID(),EstadoRuta.EN_CURSO),driver,-2.9,-79.0,System.currentTimeMillis()));
   assertThrows(ResponseStatusException.class,()->TelemetryRules.validate(dispatch(id,EstadoRuta.COMPLETADA),driver,-2.9,-79.0,System.currentTimeMillis()));
 }
 @Test void missingOldFutureAndNonfiniteSamplesAreRejected() {
   for(Long time:new Long[]{null,System.currentTimeMillis()-61000,System.currentTimeMillis()+10000})
     assertThrows(ResponseStatusException.class,()->TelemetryRules.validate(dispatch(id,EstadoRuta.EN_CURSO),driver,-2.9,-79.0,time));
   assertThrows(ResponseStatusException.class,()->TelemetryRules.validate(dispatch(id,EstadoRuta.EN_CURSO),driver,Double.NaN,-79.0,System.currentTimeMillis()));
 }
}
