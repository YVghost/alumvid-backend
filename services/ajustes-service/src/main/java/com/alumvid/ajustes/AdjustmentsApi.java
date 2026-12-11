package com.alumvid.ajustes;
import java.math.BigDecimal;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@RestController @RequestMapping("/api/ajustes")
class AdjustmentsApi {
 enum Kind { CONTEO_GENERAL,PIEZA_ENCONTRADA,DESCARTE_PIEZA }
 record Input(@NotNull UUID requestId,@NotNull UUID productId,@NotNull Kind kind,
    @DecimalMin("0") @Digits(integer=15,fraction=12) BigDecimal targetQuantity,UUID pieceId,
    @Min(1) @Max(200) Integer quantity,@DecimalMin(value="0",inclusive=false) @Digits(integer=10,fraction=4) BigDecimal lengthM,
    @DecimalMin(value="0",inclusive=false) @Digits(integer=10,fraction=4) BigDecimal widthCm,@DecimalMin(value="0",inclusive=false) @Digits(integer=10,fraction=4) BigDecimal heightCm,
    @Size(max=100)String location,@NotBlank(message="Justifica la solicitud") @Size(max=500)String reason){}
 record Decision(@NotBlank(message="Indica el motivo de la decision") @Size(max=500)String reason){}
 final Adjustments service;AdjustmentsApi(Adjustments service){this.service=service;}
 @GetMapping("/requests") Object list(@RequestParam(defaultValue="")String state,@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="25")int size,@AuthenticationPrincipal ApiSupport.Identity actor){return service.list(state,page,size,actor);}
 @GetMapping("/requests/{id}") Object get(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity actor){return service.view(id,actor);}
 @PostMapping("/requests") @ResponseStatus(org.springframework.http.HttpStatus.CREATED) Object create(@Valid @RequestBody Input r,@RequestHeader("Authorization")String bearer,@AuthenticationPrincipal ApiSupport.Identity actor){return service.create(r,bearer,actor);}
 @PostMapping("/requests/{id}/approve") Object approve(@PathVariable UUID id,@Valid @RequestBody Decision r,@AuthenticationPrincipal ApiSupport.Identity actor){return service.decide(id,r,actor,true);}
 @PostMapping("/requests/{id}/reject") Object reject(@PathVariable UUID id,@Valid @RequestBody Decision r,@AuthenticationPrincipal ApiSupport.Identity actor){return service.decide(id,r,actor,false);}
 @PostMapping("/requests/{id}/apply") Object apply(@PathVariable UUID id,@RequestHeader("Authorization")String bearer,@AuthenticationPrincipal ApiSupport.Identity actor){return service.apply(id,bearer,actor);}
}
@Service
class Adjustments {
 final JdbcTemplate db;final ObjectMapper json;final StockPeer peer;
 Adjustments(JdbcTemplate db,ObjectMapper json,StockPeer peer){this.db=db;this.json=json;this.peer=peer;}
 private BigDecimal decimal(Object n){return new BigDecimal(n.toString());}
 private String fingerprint(Object input,ApiSupport.Identity actor){try{return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest((actor.id()+":"+json.writeValueAsString(input)).getBytes(StandardCharsets.UTF_8)));}catch(Exception e){throw new IllegalStateException(e);}}
 private Map<String,Object> row(UUID id,boolean lock){return db.queryForList("SELECT * FROM ajustes.request WHERE id=?"+(lock?" FOR UPDATE":""),id).stream().findFirst().orElseThrow(()->new ApiSupport.Failure(404,"Solicitud no encontrada"));}
 private void reader(ApiSupport.Identity actor){ApiSupport.require(actor,"STOCK_ADJUST","STOCK_ADJUST_REQUEST");}
 Object list(String state,int page,int size,ApiSupport.Identity actor){reader(actor);ApiSupport.page(page,size);if(!Set.of("","PENDIENTE","APROBADO","RECHAZADO","APLICADO").contains(state))throw new ApiSupport.Failure(400,"Estado invalido");String where=" WHERE (?='' OR state=?) AND (? OR requester_id=?)";return Map.of("items",db.queryForList("SELECT * FROM ajustes.request"+where+" ORDER BY created_at DESC,id LIMIT ? OFFSET ?",state,state,actor.can("STOCK_ADJUST"),actor.id(),size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM ajustes.request"+where,Long.class,state,state,actor.can("STOCK_ADJUST"),actor.id()),"page",page,"size",size);}
 Object view(UUID id,ApiSupport.Identity actor){reader(actor);var r=row(id,false);if(!actor.can("STOCK_ADJUST")&&!actor.id().equals(r.get("requester_id")))throw new ApiSupport.Failure(403,"Solo puedes ver tus solicitudes");return Map.of("request",r,"events",db.queryForList("SELECT action,actor_name,detail,created_at FROM ajustes.event WHERE request_id=? ORDER BY created_at,id",id));}
 @Transactional public Object create(AdjustmentsApi.Input r,String bearer,ApiSupport.Identity actor){
  reader(actor);db.queryForObject("SELECT pg_advisory_xact_lock(hashtextextended(?::text,0)) IS NULL",Boolean.class,r.requestId().toString());String key=fingerprint(r,actor);var old=db.queryForList("SELECT * FROM ajustes.request WHERE id=?",r.requestId());if(!old.isEmpty()){if(!key.equals(old.getFirst().get("fingerprint")))throw new ApiSupport.Failure(409,"requestId ya usado con otros datos");return old.getFirst();}
  var p=peer.get("/api/products/"+r.productId(),false,bearer,false);if(!Boolean.TRUE.equals(p.get("active")))throw new ApiSupport.Failure(409,"El producto esta inactivo");boolean pieces=Boolean.TRUE.equals(p.get("piecesManaged"));
  switch(r.kind()){
   case CONTEO_GENERAL->{if(pieces||r.targetQuantity()==null)throw new ApiSupport.Failure(400,"El conteo general requiere un producto sin manejo por piezas y una cantidad");if(r.targetQuantity().compareTo(decimal(p.get("stock")))==0)throw new ApiSupport.Failure(400,"El conteo no cambia las existencias");if(r.targetQuantity().stripTrailingZeros().scale()>0)throw new ApiSupport.Failure(400,"El conteo debe indicar articulos enteros");}
   case PIEZA_ENCONTRADA->{if(!pieces||r.quantity()==null||r.quantity()<1||r.quantity()>200)throw new ApiSupport.Failure(400,"Indica el numero entero de piezas encontradas");boolean aluminum=r.lengthM()!=null,glass=r.widthCm()!=null&&r.heightCm()!=null;if(aluminum==glass||(aluminum&&(r.widthCm()!=null||r.heightCm()!=null)))throw new ApiSupport.Failure(400,"Indica largo en m o ancho y alto en cm, segun el material");var format=peer.get("/api/retazos/products/"+r.productId()+"/summary",true,bearer,false);if("ALUMINIO".equals(format.get("kind"))){if(!aluminum||r.lengthM().compareTo(decimal(format.get("fullLengthM")))>0)throw new ApiSupport.Failure(400,"La longitud supera el formato o no corresponde al aluminio");}else{if(!glass||r.widthCm().compareTo(decimal(format.get("fullWidthCm")))>0||r.heightCm().compareTo(decimal(format.get("fullHeightCm")))!=0)throw new ApiSupport.Failure(400,"El vidrio debe conservar la altura del formato; para otra medida crea su variante");}}
   case DESCARTE_PIEZA->{if(!pieces||r.pieceId()==null)throw new ApiSupport.Failure(400,"Selecciona la pieza fisica");var piece=peer.get("/api/retazos/pieces/"+r.pieceId(),true,bearer,false);var product=(Map<?,?>)piece.get("product");if(product==null||!r.productId().toString().equals(product.get("id").toString()))throw new ApiSupport.Failure(409,"La pieza no pertenece al producto");}
  }
  db.update("INSERT INTO ajustes.request(id,product_id,product_code,product_name,kind,target_quantity,snapshot_stock,piece_id,quantity,length_m,width_cm,height_cm,location,reason,fingerprint,requester_id,requester_name) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",r.requestId(),r.productId(),p.get("code"),p.get("name"),r.kind().name(),r.targetQuantity(),decimal(p.get("stock")),r.pieceId(),r.quantity(),r.lengthM(),r.widthCm(),r.heightCm(),ApiSupport.text(r.location()),r.reason().trim(),key,actor.id(),actor.fullName());
  event(r.requestId(),actor,"SOLICITADO",r.reason().trim());return row(r.requestId(),false);
 }
 @Transactional public Object decide(UUID id,AdjustmentsApi.Decision request,ApiSupport.Identity actor,boolean approve){ApiSupport.require(actor,"STOCK_ADJUST");var r=row(id,true);String target=approve?"APROBADO":"RECHAZADO";if(target.equals(r.get("state"))&&actor.id().equals(r.get("decided_by"))&&request.reason().trim().equals(r.get("decision_reason")))return r;if(!"PENDIENTE".equals(r.get("state")))throw new ApiSupport.Failure(409,"La solicitud ya tiene una decision");db.update("UPDATE ajustes.request SET state=?,decided_by=?,decided_by_name=?,decision_reason=?,decided_at=CURRENT_TIMESTAMP WHERE id=?",target,actor.id(),actor.fullName(),request.reason().trim(),id);event(id,actor,target,request.reason().trim());return row(id,false);}
 @Transactional public Object apply(UUID id,String bearer,ApiSupport.Identity actor){
  ApiSupport.require(actor,"STOCK_ADJUST");var r=row(id,true);if("APLICADO".equals(r.get("state")))return r;if(!"APROBADO".equals(r.get("state")))throw new ApiSupport.Failure(409,"La solicitud debe estar aprobada antes de aplicarla");
  boolean pieces=!"CONTEO_GENERAL".equals(r.get("kind"));String product=r.get("product_id").toString();String mark="AJUSTE:"+id;String reason=mark+" "+r.get("reason");if(reason.length()>500)reason=reason.substring(0,500);
  try{
   var existing=peer.get(pieces?"/api/retazos/products/"+product+"/operations/request/"+id:"/api/products/"+product+"/movements/request/"+id,pieces,bearer,true);
   if(existing!=null){if(!reason.equals(existing.get("reason"))||(!pieces&&(!mark.equals(existing.get("reference"))||!"AJUSTE".equals(existing.get("type"))||decimal(existing.get("quantity")).compareTo(decimal(r.get("target_quantity")))!=0)))throw new ApiSupport.Failure(409,"La solicitud coincide con otro comando de stock");}
   else if(!pieces){var body=Map.of("requestId",id,"type","AJUSTE","quantity",r.get("target_quantity"),"expectedStock",r.get("snapshot_stock"),"reason",reason,"reference",mark);peer.post("/api/products/"+product+"/movements",false,body,bearer);}
   else if("DESCARTE_PIEZA".equals(r.get("kind"))){peer.post("/api/retazos/products/"+product+"/pieces/"+r.get("piece_id")+"/discard",true,Map.of("requestId",id,"reason",reason),bearer);}
   else{var body=new LinkedHashMap<String,Object>();body.put("requestId",id);body.put("mode","NUEVO");body.put("quantity",r.get("quantity"));body.put("lengthM",r.get("length_m"));body.put("widthCm",r.get("width_cm"));body.put("heightCm",r.get("height_cm"));body.put("location",r.get("location"));body.put("reason",reason);peer.post("/api/retazos/products/"+product+"/pieces",true,body,bearer);}
   db.update("UPDATE ajustes.request SET state='APLICADO',applied_at=CURRENT_TIMESTAMP,last_error=NULL WHERE id=?",id);event(id,actor,"APLICADO",mark);
  }catch(ApiSupport.Failure e){db.update("UPDATE ajustes.request SET last_error=? WHERE id=?",e.getMessage(),id);event(id,actor,"APLICACION_PENDIENTE",e.getMessage());}
  return row(id,false);
 }
 private void event(UUID id,ApiSupport.Identity actor,String action,String detail){db.update("INSERT INTO ajustes.event(id,request_id,actor_id,actor_name,action,detail) VALUES (?,?,?,?,?,?)",UUID.randomUUID(),id,actor.id(),actor.fullName(),action,detail);}
}
