package com.alumvid.proveedores;
import java.util.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.client.*;
import com.fasterxml.jackson.databind.ObjectMapper;

@Component
class ProductLookup {
 private final RestClient client;
 ProductLookup(@Value("${app.inventory-url}")String url){client=ApiSupport.client(url);}
 @SuppressWarnings("unchecked") Map<String,Object> get(UUID id,String bearer){
  try{Map<String,Object> p=client.get().uri("/api/products/{id}",id).header("Authorization",bearer).retrieve().body(Map.class);if(p==null)throw new ApiSupport.Failure(503,"Inventario no devolvio el producto");return p;}
  catch(RestClientResponseException e){throw new ApiSupport.Failure(e.getStatusCode().value()==404?404:503,"No se pudo verificar el producto en inventario");}
  catch(RestClientException e){throw new ApiSupport.Failure(503,"Inventario no esta disponible");}
 }
}
@RestController @RequestMapping("/api/proveedores")
class SuppliersApi {
 record Input(@NotBlank(message="Indica el nombre") @Size(max=150)String name,@NotBlank(message="Indica el RUC") @Pattern(regexp="\\d{13}",message="RUC de 13 digitos")String ruc,@Size(max=40)String phone,@Email(message="Correo invalido") @Size(max=150)String email,@Size(max=150)String contact,@Size(max=500)String address,@NotNull(message="Indica el estado")Boolean active){}
 record ProductInput(@NotNull(message="Selecciona el producto") UUID productId,@Size(max=100)String externalCode,@NotNull(message="Indica el estado") Boolean active){}
 private final JdbcTemplate db;private final ObjectMapper json;private final ProductLookup products;
 SuppliersApi(JdbcTemplate db,ObjectMapper json,ProductLookup products){this.db=db;this.json=json;this.products=products;}
 @GetMapping("/directory") Object directory(@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE","STOCK_RECEIVE","PURCHASES_CREATE");return db.queryForList("SELECT id,name,active FROM proveedores.supplier WHERE active ORDER BY name,id");}
 @GetMapping("/suppliers") Object list(@RequestParam(defaultValue="")String q,@RequestParam(defaultValue="false")boolean includeInactive,@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="25")int size,@AuthenticationPrincipal ApiSupport.Identity actor){
  ApiSupport.require(actor,"SUPPLIERS_MANAGE");ApiSupport.page(page,size);if(q.length()>150)throw new ApiSupport.Failure(400,"Busqueda demasiado larga");String where=" WHERE (? OR active) AND position(? IN lower(name||' '||ruc))>0";String search=q.trim().toLowerCase(Locale.ROOT);
  return Map.of("items",db.queryForList("SELECT * FROM proveedores.supplier"+where+" ORDER BY name,id LIMIT ? OFFSET ?",includeInactive,search,size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM proveedores.supplier"+where,Long.class,includeInactive,search),"page",page,"size",size);
 }
 @GetMapping("/suppliers/{id}") Object get(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE");return supplier(id,false);}
 Map<String,Object> supplier(UUID id,boolean lock){return db.queryForList("SELECT * FROM proveedores.supplier WHERE id=?"+(lock?" FOR UPDATE":""),id).stream().findFirst().orElseThrow(()->new ApiSupport.Failure(404,"Proveedor no encontrado"));}
 @PostMapping("/suppliers") @ResponseStatus(org.springframework.http.HttpStatus.CREATED) @Transactional Object create(@Valid @RequestBody Input r,@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE");return save(UUID.randomUUID(),r,actor,true);}
 @PutMapping("/suppliers/{id}") @Transactional Object update(@PathVariable UUID id,@Valid @RequestBody Input r,@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE");supplier(id,true);return save(id,r,actor,false);}
 private Object save(UUID id,Input r,ApiSupport.Identity actor,boolean create){
  var check=IdentificacionEcuador.analizar(r.ruc());if(!check.valida()||check.tipo()==IdentificacionEcuador.Tipo.CONSUMIDOR_FINAL)throw new ApiSupport.Failure(400,"RUC de proveedor invalido");
  String phone;try{phone=IdentificacionEcuador.telefono(r.phone());}catch(IllegalArgumentException e){throw new ApiSupport.Failure(400,e.getMessage());}
  if(create)db.update("INSERT INTO proveedores.supplier(id,name,ruc,phone,email,contact,address,active) VALUES (?,?,?,?,?,?,?,?)",id,r.name().trim(),r.ruc(),phone,ApiSupport.text(r.email()),ApiSupport.text(r.contact()),ApiSupport.text(r.address()),r.active());
  else db.update("UPDATE proveedores.supplier SET name=?,ruc=?,phone=?,email=?,contact=?,address=?,active=?,updated_at=CURRENT_TIMESTAMP WHERE id=?",r.name().trim(),r.ruc(),phone,ApiSupport.text(r.email()),ApiSupport.text(r.contact()),ApiSupport.text(r.address()),r.active(),id);
  event(id,actor,create?"CREADO":"ACTUALIZADO",Map.of("active",r.active()));return supplier(id,false);
 }
 @GetMapping("/suppliers/{id}/products") Object products(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE");supplier(id,false);return db.queryForList("SELECT * FROM proveedores.supplier_product WHERE supplier_id=? ORDER BY product_name,product_id",id);}
 @PostMapping("/suppliers/{id}/products") @Transactional Object link(@PathVariable UUID id,@Valid @RequestBody ProductInput r,@RequestHeader("Authorization")String bearer,@AuthenticationPrincipal ApiSupport.Identity actor){
  ApiSupport.require(actor,"SUPPLIERS_MANAGE");var supplier=supplier(id,true);if(!Boolean.TRUE.equals(supplier.get("active")))throw new ApiSupport.Failure(409,"El proveedor esta inactivo");var product=products.get(r.productId(),bearer);if(!Boolean.TRUE.equals(product.get("active")))throw new ApiSupport.Failure(409,"El producto esta inactivo");
  db.update("INSERT INTO proveedores.supplier_product(supplier_id,product_id,product_code,product_name,external_code,active) VALUES (?,?,?,?,?,?) ON CONFLICT(supplier_id,product_id) DO UPDATE SET product_code=EXCLUDED.product_code,product_name=EXCLUDED.product_name,external_code=EXCLUDED.external_code,active=EXCLUDED.active",id,r.productId(),product.get("code"),product.get("name"),ApiSupport.text(r.externalCode()),r.active());
  event(id,actor,"PRODUCTO_VINCULADO",Map.of("productId",r.productId(),"active",r.active()));return db.queryForMap("SELECT * FROM proveedores.supplier_product WHERE supplier_id=? AND product_id=?",id,r.productId());
 }
 @GetMapping("/suppliers/{id}/history") Object history(@PathVariable UUID id,@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="25")int size,@AuthenticationPrincipal ApiSupport.Identity actor){ApiSupport.require(actor,"SUPPLIERS_MANAGE");ApiSupport.page(page,size);supplier(id,false);return Map.of("items",db.queryForList("SELECT action,actor_name,detail,created_at FROM proveedores.event WHERE supplier_id=? ORDER BY created_at DESC,id LIMIT ? OFFSET ?",id,size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM proveedores.event WHERE supplier_id=?",Long.class,id),"page",page,"size",size);}
 private void event(UUID id,ApiSupport.Identity actor,String action,Object detail){try{db.update("INSERT INTO proveedores.event(id,supplier_id,actor_id,actor_name,action,detail) VALUES (?,?,?,?,?,?::jsonb)",UUID.randomUUID(),id,actor.id(),actor.fullName(),action,json.writeValueAsString(detail));}catch(com.fasterxml.jackson.core.JsonProcessingException e){throw new IllegalStateException(e);}}
}
