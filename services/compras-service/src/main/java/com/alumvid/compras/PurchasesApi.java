package com.alumvid.compras;
import java.util.*;import java.math.BigDecimal;import java.nio.charset.StandardCharsets;import java.security.MessageDigest;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.validation.Valid;import jakarta.validation.constraints.*;
import org.springframework.web.bind.annotation.*;import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Service;import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.transaction.annotation.Transactional;import org.springframework.transaction.support.TransactionTemplate;import org.springframework.transaction.PlatformTransactionManager;

@RestController @RequestMapping("/api/compras")
class PurchasesApi {
 record Line(@NotNull UUID productId,@Min(1) @Max(100000) int quantity,@DecimalMin("0") @Digits(integer=17,fraction=2) BigDecimal unitCost){}
 record Create(@NotNull UUID requestId,@NotNull UUID supplierId,@Size(max=150)String reference,@Size(max=1000)String notes,@NotEmpty @Size(max=100) List<@Valid Line> lines){}
 record Received(@NotNull UUID lineId,@Min(1) @Max(200)int quantity,@DecimalMin("0.0001")BigDecimal lengthM,@DecimalMin("0.0001")BigDecimal widthCm,@DecimalMin("0.0001")BigDecimal heightCm,@NotBlank @Size(max=100)String location){}
 record Receipt(@NotNull UUID requestId,@NotEmpty @Size(max=100)List<@Valid Received> lines){}
 private final Purchases service;PurchasesApi(Purchases s){service=s;}
 @GetMapping Object list(@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="25")int size,@AuthenticationPrincipal ApiSupport.Identity a){return service.list(page,size,a);}
 @PostMapping @ResponseStatus(org.springframework.http.HttpStatus.CREATED) Object create(@Valid @RequestBody Create c,@RequestHeader("Authorization")String b,@AuthenticationPrincipal ApiSupport.Identity a){return service.create(c,b,a);}
 @GetMapping("/{id}") Object get(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity a){return service.get(id,a);}
 @PostMapping("/{id}/receipts") Object receive(@PathVariable UUID id,@Valid @RequestBody Receipt r,@RequestHeader("Authorization")String b,@AuthenticationPrincipal ApiSupport.Identity a){return service.receive(id,r,b,a);}
 @PostMapping("/receipts/{id}/apply") Object apply(@PathVariable UUID id,@RequestHeader("Authorization")String b,@AuthenticationPrincipal ApiSupport.Identity a){return service.apply(id,b,a);}
}
@Service
class Purchases {
 private final JdbcTemplate db;private final StockPeer stock;private final org.springframework.web.client.RestClient suppliers;private final ObjectMapper json;private final TransactionTemplate tx;
 Purchases(JdbcTemplate d,StockPeer s,ObjectMapper j,PlatformTransactionManager tm,@Value("${app.suppliers-url}")String url){db=d;stock=s;json=j;suppliers=ApiSupport.client(url);tx=new TransactionTemplate(tm);}
 String hash(Object value){try{return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(json.writeValueAsBytes(value)));}catch(Exception e){throw new IllegalStateException(e);}}
 void read(ApiSupport.Identity a){ApiSupport.require(a,"PURCHASES_CREATE","STOCK_RECEIVE");}
 Map<String,Object> purchase(UUID id,boolean lock){var rows=db.queryForList("SELECT * FROM compras.purchase WHERE id=?"+(lock?" FOR UPDATE":""),id);if(rows.isEmpty())throw new ApiSupport.Failure(404,"Compra no encontrada");return rows.getFirst();}
 Object list(int page,int size,ApiSupport.Identity a){read(a);ApiSupport.page(page,size);return Map.of("items",db.queryForList("SELECT id,number,supplier_name,reference,state,created_at FROM compras.purchase ORDER BY created_at DESC LIMIT ? OFFSET ?",size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM compras.purchase",Long.class));}
 Object get(UUID id,ApiSupport.Identity a){read(a);var p=purchase(id,false);String cols="id,product_id,product_code,product_name,quantity,received,pieces_managed"+(a.can("COST_READ")?",unit_cost":"");p.put("lines",db.queryForList("SELECT "+cols+" FROM compras.line WHERE purchase_id=? ORDER BY product_code,id",id));p.put("receipts",db.queryForList("SELECT id,state,created_at FROM compras.receipt WHERE purchase_id=? ORDER BY created_at DESC",id));return p;}
 @Transactional public Object create(PurchasesApi.Create r,String b,ApiSupport.Identity a){ApiSupport.require(a,"PURCHASES_CREATE");String fp=hash(List.of(r,a.id()));var previous=db.queryForList("SELECT fingerprint FROM compras.purchase WHERE id=?",r.requestId());if(!previous.isEmpty()){if(!fp.equals(previous.getFirst().get("fingerprint")))throw new ApiSupport.Failure(409,"Identificador utilizado por otra compra");return get(r.requestId(),a);}
  if(r.lines().stream().map(PurchasesApi.Line::productId).distinct().count()!=r.lines().size())throw new ApiSupport.Failure(400,"No repitas productos en la compra");
  List<?> directory;try{directory=suppliers.get().uri("/api/proveedores/directory").header("Authorization",b).retrieve().body(List.class);}catch(org.springframework.web.client.RestClientException ex){throw new ApiSupport.Failure(503,"No se pudo verificar el proveedor");}
  Map<?,?> supplier=directory==null?null:directory.stream().map(x->(Map<?,?>)x).filter(x->r.supplierId().toString().equals(x.get("id").toString())&&Boolean.TRUE.equals(x.get("active"))).findFirst().orElse(null);if(supplier==null)throw new ApiSupport.Failure(409,"Selecciona un proveedor activo");
  db.update("INSERT INTO compras.purchase(id,supplier_id,supplier_name,reference,notes,fingerprint,created_by) VALUES (?,?,?,?,?,?,?)",r.requestId(),r.supplierId(),supplier.get("name"),ApiSupport.text(r.reference()),ApiSupport.text(r.notes()),fp,a.id());
  for(var line:r.lines()){var p=stock.get("/api/products/"+line.productId(),false,b,false);if(!Boolean.TRUE.equals(p.get("active")))throw new ApiSupport.Failure(409,"Producto inactivo");if(line.unitCost()!=null&&!a.can("COST_READ"))throw new ApiSupport.Failure(403,"No tienes permiso para costos");db.update("INSERT INTO compras.line(id,purchase_id,product_id,product_code,product_name,quantity,unit_cost,pieces_managed) VALUES (?,?,?,?,?,?,?,?)",UUID.randomUUID(),r.requestId(),line.productId(),p.get("code"),p.get("name"),line.quantity(),line.unitCost(),Boolean.TRUE.equals(p.get("piecesManaged")));}return get(r.requestId(),a);
 }
 @Transactional public Object receive(UUID id,PurchasesApi.Receipt r,String b,ApiSupport.Identity a){ApiSupport.require(a,"STOCK_RECEIVE");purchase(id,true);String fp=hash(List.of(id,r,a.id()));var previous=db.queryForList("SELECT fingerprint,purchase_id FROM compras.receipt WHERE id=?",r.requestId());if(!previous.isEmpty()){if(!fp.equals(previous.getFirst().get("fingerprint")))throw new ApiSupport.Failure(409,"Recepcion ya usada con otros datos");return Map.of("id",r.requestId());}
  if(r.lines().stream().map(PurchasesApi.Received::lineId).distinct().count()!=r.lines().size())throw new ApiSupport.Failure(400,"Linea repetida");
  for(var item:r.lines()){var rows=db.queryForList("SELECT * FROM compras.line WHERE id=? AND purchase_id=? FOR UPDATE",item.lineId(),id);if(rows.isEmpty())throw new ApiSupport.Failure(404,"Linea no encontrada en la compra");var line=rows.getFirst();int pending=db.queryForObject("SELECT coalesce(sum(quantity),0) FROM compras.receipt_line WHERE line_id=? AND state<>'APLICADO'",Integer.class,item.lineId());if(item.quantity()+pending+((Number)line.get("received")).intValue()>((Number)line.get("quantity")).intValue())throw new ApiSupport.Failure(409,"La cantidad supera el saldo pendiente o ya tiene una recepcion en proceso");
   boolean pieces=Boolean.TRUE.equals(line.get("pieces_managed"));if(pieces){var format=stock.get("/api/retazos/products/"+line.get("product_id")+"/summary",true,b,false);boolean alu="ALUMINIO".equals(format.get("kind"));if(alu){if(item.lengthM()==null||item.widthCm()!=null||item.heightCm()!=null||item.lengthM().compareTo(new BigDecimal(format.get("fullLengthM").toString()))>0)throw new ApiSupport.Failure(400,"Medidas de perfil invalidas");}else if(item.widthCm()==null||item.heightCm()==null||item.lengthM()!=null||item.widthCm().compareTo(new BigDecimal(format.get("fullWidthCm").toString()))>0||item.heightCm().compareTo(new BigDecimal(format.get("fullHeightCm").toString()))!=0)throw new ApiSupport.Failure(400,"Medidas de vidrio incompatibles con su formato");}
   else if(item.lengthM()!=null||item.widthCm()!=null||item.heightCm()!=null)throw new ApiSupport.Failure(400,"El producto general no requiere medidas");
  }
  db.update("INSERT INTO compras.receipt(id,purchase_id,fingerprint,created_by) VALUES (?,?,?,?)",r.requestId(),id,fp,a.id());
  for(var item:r.lines()){UUID command=UUID.nameUUIDFromBytes((r.requestId()+":"+item.lineId()).getBytes(StandardCharsets.UTF_8));db.update("INSERT INTO compras.receipt_line(id,receipt_id,line_id,quantity,length_m,width_cm,height_cm,location) VALUES (?,?,?,?,?,?,?,?)",command,r.requestId(),item.lineId(),item.quantity(),item.lengthM(),item.widthCm(),item.heightCm(),item.location().trim());}return Map.of("id",r.requestId(),"state","PENDIENTE");
 }
 public Object apply(UUID id,String b,ApiSupport.Identity a){ApiSupport.require(a,"STOCK_RECEIVE");return tx.execute(status->{var headers=db.queryForList("SELECT * FROM compras.receipt WHERE id=? FOR UPDATE",id);if(headers.isEmpty())throw new ApiSupport.Failure(404,"Recepcion no encontrada");UUID purchase=(UUID)headers.getFirst().get("purchase_id");purchase(purchase,true);
  for(var r:db.queryForList("SELECT rl.*,l.product_id,l.pieces_managed FROM compras.receipt_line rl JOIN compras.line l ON l.id=rl.line_id WHERE receipt_id=? ORDER BY rl.id",id)){
   if("APLICADO".equals(r.get("state")))continue;boolean pieces=Boolean.TRUE.equals(r.get("pieces_managed"));UUID command=(UUID)r.get("id");String product=r.get("product_id").toString(),reason="COMPRA:"+purchase+" RECEPCION:"+id;
   try{var prior=stock.get(pieces?"/api/retazos/products/"+product+"/operations/request/"+command:"/api/products/"+product+"/movements/request/"+command,pieces,b,true);
    if(prior!=null){
      if(!reason.equals(prior.get("reason")))throw new ApiSupport.Failure(409,"Identificador de stock en uso");
      if(!pieces&&(!"INGRESO".equals(prior.get("type"))||new BigDecimal(prior.get("quantity").toString()).compareTo(new BigDecimal(r.get("quantity").toString()))!=0||!r.get("location").equals(prior.get("receivingLocation"))))throw new ApiSupport.Failure(409,"La recepcion no coincide con el movimiento registrado");
      if(pieces){var result=(Map<?,?>)prior.get("result");var detail=result==null?null:(Map<?,?>)result.get("detail");if(!"REGISTRO_NUEVO".equals(prior.get("action"))||detail==null||new BigDecimal(detail.get("quantity").toString()).compareTo(new BigDecimal(r.get("quantity").toString()))!=0)throw new ApiSupport.Failure(409,"La recepcion no coincide con el registro de piezas");}
    }
    if(prior==null){Map<String,Object> body=new LinkedHashMap<>();body.put("requestId",command);body.put("quantity",r.get("quantity"));body.put("reason",reason);if(pieces){body.put("mode","NUEVO");body.put("lengthM",r.get("length_m"));body.put("widthCm",r.get("width_cm"));body.put("heightCm",r.get("height_cm"));body.put("location",r.get("location"));}else{body.put("type","INGRESO");body.put("reference","COMPRA:"+purchase);body.put("location",r.get("location"));}stock.post(pieces?"/api/retazos/products/"+product+"/pieces":"/api/products/"+product+"/movements",pieces,body,b);}
    db.update("UPDATE compras.receipt_line SET state='APLICADO',last_error=NULL WHERE id=?",command);db.update("UPDATE compras.line SET received=received+? WHERE id=?",r.get("quantity"),r.get("line_id"));
   }catch(ApiSupport.Failure ex){db.update("UPDATE compras.receipt_line SET last_error=? WHERE id=?",ex.getMessage(),command);}
  }
  long pending=db.queryForObject("SELECT count(*) FROM compras.receipt_line WHERE receipt_id=? AND state<>'APLICADO'",Long.class,id);String state=pending==0?"APLICADO":"PENDIENTE";db.update("UPDATE compras.receipt SET state=? WHERE id=?",state,id);db.update("UPDATE compras.purchase SET state=CASE WHEN NOT EXISTS(SELECT 1 FROM compras.line WHERE purchase_id=? AND received<quantity) THEN 'RECIBIDA' WHEN EXISTS(SELECT 1 FROM compras.line WHERE purchase_id=? AND received>0) THEN 'PARCIAL' ELSE 'PENDIENTE' END WHERE id=?",purchase,purchase,purchase);
  return Map.of("id",id,"state",state,"lines",db.queryForList("SELECT id,line_id,quantity,state,last_error FROM compras.receipt_line WHERE receipt_id=? ORDER BY id",id));});
 }
}
