package com.alumvid.ajustes;
import java.util.*;
import java.math.BigDecimal;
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
@SpringBootTest @AutoConfigureMockMvc @Import(AdjustmentsIntegrationTest.Fakes.class) @Transactional
class AdjustmentsIntegrationTest {
 static final PostgreSQLContainer<?> PG=new PostgreSQLContainer<>("postgres:16-alpine");
 static final ApiSupport.Identity ADMIN=new ApiSupport.Identity(UUID.fromString("00000000-0000-4000-8000-000000000001"),"Admin QA",Set.of("ADMINISTRADOR"),Set.of("STOCK_ADJUST"),true,false),WAREHOUSE=new ApiSupport.Identity(UUID.fromString("00000000-0000-4000-8000-000000000002"),"Bodega QA",Set.of("BODEGUERO"),Set.of("STOCK_ADJUST_REQUEST"),true,false);
 @DynamicPropertySource static void database(DynamicPropertyRegistry r){PG.start();r.add("spring.datasource.url",PG::getJdbcUrl);r.add("spring.datasource.username",PG::getUsername);r.add("spring.datasource.password",PG::getPassword);}
 @TestConfiguration static class Fakes {
  @Bean @Primary ApiSupport auth(){return new ApiSupport("http://127.0.0.1:1"){@Override Identity identity(String token){return token.equals("Bearer admin")?ADMIN:WAREHOUSE;}};}
  @Bean @Primary FakeStock peer(){return new FakeStock();}
 }
 static class FakeStock extends StockPeer {
  final Map<String,Map<String,Object>> applied=new HashMap<>();BigDecimal stock=new BigDecimal("2");int effects;boolean loseResponse;
  FakeStock(){super("http://127.0.0.1:1","http://127.0.0.1:1");}
  @Override Map<String,Object> get(String path,boolean pieces,String bearer,boolean optional){if(path.contains("/request/"))return applied.get(path.substring(path.lastIndexOf('/')+1));return Map.of("id",path.substring(path.lastIndexOf('/')+1),"code","QA-P","name","Producto QA","stock",stock,"active",true,"piecesManaged",false);}
  @Override Map<String,Object> post(String path,boolean pieces,Object raw,String bearer){var body=(Map<String,Object>)raw;if(new BigDecimal(body.get("expectedStock").toString()).compareTo(stock)!=0)throw new ApiSupport.Failure(409,"Conteo obsoleto");stock=new BigDecimal(body.get("quantity").toString());effects++;var result=new HashMap<String,Object>(body);applied.put(body.get("requestId").toString(),result);if(loseResponse){loseResponse=false;throw new ApiSupport.Failure(503,"Respuesta perdida");}return result;}
 }
 @Autowired Adjustments service;@Autowired FakeStock peer;@Autowired MockMvc mvc;@Autowired JdbcTemplate db;
 @BeforeEach void reset(){peer.applied.clear();peer.stock=new BigDecimal("2");peer.effects=0;peer.loseResponse=false;}
 AdjustmentsApi.Input input(UUID id){return new AdjustmentsApi.Input(id,UUID.randomUUID(),AdjustmentsApi.Kind.CONTEO_GENERAL,new BigDecimal("5"),null,null,null,null,null,"","Conteo fisico verificado");}
 @Test void approvalAloneDoesNotWriteStockAndApplicationIsIdempotent(){UUID id=UUID.randomUUID();var input=input(id);service.create(input,"Bearer warehouse",WAREHOUSE);service.create(input,"Bearer warehouse",WAREHOUSE);assertEquals(1,db.queryForObject("SELECT count(*) FROM ajustes.request WHERE id=?",Integer.class,id));assertEquals(0,peer.effects);service.decide(id,new AdjustmentsApi.Decision("Conteo aprobado"),ADMIN,true);assertEquals(0,peer.effects);service.apply(id,"Bearer admin",ADMIN);service.apply(id,"Bearer admin",ADMIN);assertEquals(1,peer.effects);assertEquals("APLICADO",db.queryForObject("SELECT state FROM ajustes.request WHERE id=?",String.class,id));}
 @Test void lostResponseCanBeRecoveredByAnotherAdminWithoutDoubleAdjustment(){UUID id=UUID.randomUUID();service.create(input(id),"Bearer warehouse",WAREHOUSE);service.decide(id,new AdjustmentsApi.Decision("Aprobado"),ADMIN,true);peer.loseResponse=true;service.apply(id,"Bearer admin",ADMIN);assertEquals("APROBADO",db.queryForObject("SELECT state FROM ajustes.request WHERE id=?",String.class,id));service.apply(id,"Bearer admin",ADMIN);assertEquals(1,peer.effects);assertEquals("APLICADO",db.queryForObject("SELECT state FROM ajustes.request WHERE id=?",String.class,id));}
 @Test void staleCountCannotOverwriteNewStock(){UUID id=UUID.randomUUID();service.create(input(id),"Bearer warehouse",WAREHOUSE);service.decide(id,new AdjustmentsApi.Decision("Aprobado"),ADMIN,true);peer.stock=new BigDecimal("3");service.apply(id,"Bearer admin",ADMIN);assertEquals(0,peer.effects);assertEquals("APROBADO",db.queryForObject("SELECT state FROM ajustes.request WHERE id=?",String.class,id));assertEquals(0,peer.stock.compareTo(new BigDecimal("3")));}
 @Test void warehouseCannotApproveOrApplyAndRejectionIsTerminal()throws Exception{UUID id=UUID.randomUUID();service.create(input(id),"Bearer warehouse",WAREHOUSE);for(String action:List.of("approve","reject"))mvc.perform(post("/api/ajustes/requests/"+id+"/"+action).header("Authorization","Bearer warehouse").contentType("application/json").content("{\"reason\":\"No autorizado\"}")).andExpect(status().isForbidden());mvc.perform(post("/api/ajustes/requests/"+id+"/apply").header("Authorization","Bearer warehouse")).andExpect(status().isForbidden());service.decide(id,new AdjustmentsApi.Decision("Conteo incompleto"),ADMIN,false);assertThrows(ApiSupport.Failure.class,()->service.apply(id,"Bearer admin",ADMIN));assertEquals(0,peer.effects);}
 @Test void requestIsImmutableOnReplayWithOtherData(){UUID id=UUID.randomUUID();service.create(input(id),"Bearer warehouse",WAREHOUSE);assertThrows(ApiSupport.Failure.class,()->service.create(input(id),"Bearer warehouse",WAREHOUSE));}
}
