package com.alumvid.proveedores;
import java.util.*;
import org.junit.jupiter.api.*;
import org.springframework.boot.test.context.*;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.annotation.*;
import org.springframework.test.context.*;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.testcontainers.containers.PostgreSQLContainer;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import static org.junit.jupiter.api.Assertions.*;
@SpringBootTest @AutoConfigureMockMvc @Import(SuppliersIntegrationTest.Fakes.class) @Transactional
class SuppliersIntegrationTest {
 static final PostgreSQLContainer<?> PG=new PostgreSQLContainer<>("postgres:16-alpine");
 @DynamicPropertySource static void database(DynamicPropertyRegistry r){PG.start();r.add("spring.datasource.url",PG::getJdbcUrl);r.add("spring.datasource.username",PG::getUsername);r.add("spring.datasource.password",PG::getPassword);}
 @TestConfiguration static class Fakes {
  @Bean @Primary ApiSupport auth(){return new ApiSupport("http://127.0.0.1:1"){@Override Identity identity(String token){return new Identity(UUID.fromString("00000000-0000-4000-8000-000000000001"),"Operador QA",Set.of("ADMINISTRADOR"),token.equals("Bearer warehouse")?Set.of("STOCK_RECEIVE"):token.equals("Bearer driver")?Set.of("ROUTE_OWN_READ"):Set.of("SUPPLIERS_MANAGE"),true,false);}};}
  @Bean @Primary ProductLookup products(){return new ProductLookup("http://127.0.0.1:1"){@Override Map<String,Object> get(UUID id,String bearer){return Map.of("id",id,"code","QA-P","name","Producto QA","active",true);}};}
 }
 @Autowired MockMvc mvc;@Autowired JdbcTemplate db;
 String body(String ruc,boolean active){return "{\"name\":\"Proveedor QA\",\"ruc\":\""+ruc+"\",\"phone\":\"022345678\",\"email\":\"qa@example.test\",\"contact\":\"Contacto\",\"active\":"+active+"}";}
 UUID create()throws Exception{mvc.perform(post("/api/proveedores/suppliers").header("Authorization","Bearer seller").contentType("application/json").content(body("1710034065001",true))).andExpect(status().isCreated());return db.queryForObject("SELECT id FROM proveedores.supplier WHERE ruc='1710034065001'",UUID.class);}
 @Test void catalogPreservesFixedPhoneAndHistory()throws Exception{UUID id=create();mvc.perform(put("/api/proveedores/suppliers/"+id).header("Authorization","Bearer seller").contentType("application/json").content(body("1710034065001",false))).andExpect(status().isOk());mvc.perform(get("/api/proveedores/suppliers").header("Authorization","Bearer seller")).andExpect(jsonPath("$.total").value(0));mvc.perform(get("/api/proveedores/suppliers").param("includeInactive","true").header("Authorization","Bearer seller")).andExpect(jsonPath("$.items[0].phone").value("022345678"));assertEquals(2,db.queryForObject("SELECT count(*) FROM proveedores.event WHERE supplier_id=?",Integer.class,id));}
 @Test void rejectsDuplicateAndInvalidRuc()throws Exception{create();mvc.perform(post("/api/proveedores/suppliers").header("Authorization","Bearer seller").contentType("application/json").content(body("1710034065001",true))).andExpect(status().isConflict());mvc.perform(post("/api/proveedores/suppliers").header("Authorization","Bearer seller").contentType("application/json").content(body("9999999999999",true))).andExpect(status().isBadRequest());}
 @Test void warehouseOnlyGetsMinimalDirectory()throws Exception{create();mvc.perform(get("/api/proveedores/directory").header("Authorization","Bearer warehouse")).andExpect(status().isOk()).andExpect(jsonPath("$[0].name").exists()).andExpect(jsonPath("$[0].ruc").doesNotExist());mvc.perform(get("/api/proveedores/suppliers").header("Authorization","Bearer warehouse")).andExpect(status().isForbidden());mvc.perform(get("/api/proveedores/directory").header("Authorization","Bearer driver")).andExpect(status().isForbidden());mvc.perform(get("/api/proveedores/suppliers")).andExpect(status().isUnauthorized());}
 @Test void linksProductWithoutDuplicatingAndStopsLinksWhenInactive()throws Exception{UUID id=create(),product=UUID.randomUUID();String input="{\"productId\":\""+product+"\",\"externalCode\":\"REF-QA\",\"active\":true}";for(int i=0;i<2;i++)mvc.perform(post("/api/proveedores/suppliers/"+id+"/products").header("Authorization","Bearer seller").contentType("application/json").content(input)).andExpect(status().isOk());assertEquals(1,db.queryForObject("SELECT count(*) FROM proveedores.supplier_product",Integer.class));mvc.perform(put("/api/proveedores/suppliers/"+id).header("Authorization","Bearer seller").contentType("application/json").content(body("1710034065001",false))).andExpect(status().isOk());mvc.perform(post("/api/proveedores/suppliers/"+id+"/products").header("Authorization","Bearer seller").contentType("application/json").content(input)).andExpect(status().isConflict());}
 @Test void validationNamesTheMissingFields()throws Exception{mvc.perform(post("/api/proveedores/suppliers").header("Authorization","Bearer seller").contentType("application/json").content("{}")).andExpect(status().isBadRequest()).andExpect(jsonPath("$.fields.name").exists()).andExpect(jsonPath("$.fields.ruc").exists());}
}
