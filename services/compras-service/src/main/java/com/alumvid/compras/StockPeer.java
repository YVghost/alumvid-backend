package com.alumvid.compras;
import java.util.*;
import org.springframework.stereotype.Component;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.client.*;
@Component
class StockPeer {
 private final RestClient inventory,retazos;
 StockPeer(@Value("${app.inventory-url}")String i,@Value("${app.retazos-url}")String r){inventory=ApiSupport.client(i);retazos=ApiSupport.client(r);}
 @SuppressWarnings("unchecked") Map<String,Object> get(String path,boolean pieces,String bearer,boolean optional){try{var body=(pieces?retazos:inventory).get().uri(path).header("Authorization",bearer).retrieve().body(Map.class);if(body==null)throw new ApiSupport.Failure(503,"Respuesta vacia del servicio de stock");return body;}catch(RestClientResponseException e){if(optional&&e.getStatusCode().value()==404)return null;throw new ApiSupport.Failure(e.getStatusCode().value()>=500?503:e.getStatusCode().value(),"No se pudo consultar el material");}catch(RestClientException e){throw new ApiSupport.Failure(503,"El servicio de stock no esta disponible");}}
 @SuppressWarnings("unchecked") Map<String,Object> post(String path,boolean pieces,Object body,String bearer){try{var response=(pieces?retazos:inventory).post().uri(path).header("Authorization",bearer).body(body).retrieve().body(Map.class);if(response==null)throw new ApiSupport.Failure(503,"No se recibio confirmacion del stock");return response;}catch(RestClientResponseException e){throw new ApiSupport.Failure(e.getStatusCode().value()>=500?503:e.getStatusCode().value(),"El propietario del stock rechazo la operacion; revisa reservas, conteo y medidas");}catch(RestClientException e){throw new ApiSupport.Failure(503,"No se confirmo la aplicacion; se puede reintentar sin duplicar stock");}}
}
