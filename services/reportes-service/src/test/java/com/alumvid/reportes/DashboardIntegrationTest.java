package com.alumvid.reportes;
import java.util.*;
import java.nio.file.*;
import java.time.*;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.*;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.context.annotation.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.*;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.utility.DockerImageName;
import org.flywaydb.core.Flyway;
import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest(properties={"app.expiry-enabled=false","DASHBOARD_LOGISTICS_ZONE=UTC"}) @AutoConfigureMockMvc
@Import(DashboardIntegrationTest.Authentication.class) @Transactional
class DashboardIntegrationTest {
    static final PostgreSQLContainer<?> PG=new PostgreSQLContainer<>(DockerImageName.parse("postgis/postgis:16-3.4").asCompatibleSubstituteFor("postgres"));
    @TestConfiguration static class Authentication {
        @Bean @Primary ApiSupport fakeAuth(){return new ApiSupport("http://127.0.0.1:1"){@Override Identity identity(String token){String role=token.equals("Bearer admin")?"ADMINISTRADOR":"VENDEDOR";return new Identity(UUID.randomUUID(),"QA",Set.of(role),role.equals("ADMINISTRADOR")?Set.of("DASHBOARD_READ","ORDERS_READ"):Set.of("ORDERS_READ"),true,false);}};}
    }
    @DynamicPropertySource static void database(DynamicPropertyRegistry r){
        PG.start();for(String module:List.of("inventario","retazos","ubicaciones","logistica","pedidos","proveedores","compras","flota","ajustes"))Flyway.configure().dataSource(PG.getJdbcUrl(),PG.getUsername(),PG.getPassword()).schemas(module).defaultSchema(module).locations("filesystem:"+Path.of("../"+module+"-service/src/main/resources/db/migration").toAbsolutePath().normalize().toString().replace('\\','/')).load().migrate();
        r.add("spring.datasource.url",PG::getJdbcUrl);r.add("spring.datasource.username",PG::getUsername);r.add("spring.datasource.password",PG::getPassword);
    }
    @Autowired DashboardService dashboard;@Autowired JdbcTemplate db;@Autowired MockMvc mvc;
    DashboardService.Filters filters(String category,String space){return new DashboardService.Filters(LocalDate.now(DashboardService.ECUADOR).minusDays(7),null,category,"","",space,"","","");}
    UUID product;
    @BeforeEach void seed(){
        product=UUID.randomUUID();db.update("INSERT INTO inventario.product(id,code,name,category,unit,min_stock,stock,pieces_managed,location) VALUES (?,?,?,'ALUMINIO','UNIDAD',2,1.5,true,'A1')",product,"QA-ALU","Perfil QA");
        db.update("INSERT INTO retazos.material_format(product_id,kind,full_length_m,created_by) VALUES (?,'ALUMINIO',6.4,?)",product,UUID.randomUUID());
        db.update("INSERT INTO retazos.piece(id,product_id,length_m,location) VALUES (?,?,6.4,'A1'),(?,?,3.2,'RA1')",UUID.randomUUID(),product,UUID.randomUUID(),product);
        db.update("INSERT INTO inventario.product(id,code,name,category,unit,min_stock,stock) VALUES (?,'QA-OTRO','Metro QA','ACCESORIOS','METRO',0,3)",UUID.randomUUID());
    }
    @SuppressWarnings("unchecked") Map<String,Object> section(Map<String,Object> d,String key){return (Map<String,Object>)((Map<String,Object>)d.get("sections")).get(key);}
    @SuppressWarnings("unchecked") List<Map<String,Object>> panel(Map<String,Object> d,String section,String title){return ((List<Map<String,Object>>)section(d,section).get("panels")).stream().filter(p->p.get("title").equals(title)).map(p->(List<Map<String,Object>>)p.get("rows")).findFirst().orElseThrow();}
    @SuppressWarnings("unchecked") Object value(Map<String,Object> d,String section,String key){return ((List<Map<String,Object>>)section(d,section).get("metrics")).stream().filter(x->x.get("key").equals(key)).findFirst().orElseThrow().get("value");}
    @SuppressWarnings("unchecked") @Test void countsOnlyRemnantsAndKeepsUnitsSeparate(){var d=dashboard.load(filters("",""));assertEquals(1,((Number)value(d,"resumen","remnants")).intValue());assertNull(value(d,"logistica","evidence"));assertNull(value(d,"resumen","completion"));assertEquals(2,((Number)value(d,"inventario","products")).intValue());assertEquals(List.of("resumen","inventario","pedidos","logistica","proveedores"),List.copyOf(((Map<String,Object>)d.get("sections")).keySet()));var alerts=(List<Map<String,Object>>)section(d,"resumen").get("alerts");assertEquals(1,((Number)alerts.stream().filter(a->a.get("key").equals("low-stock")).findFirst().orElseThrow().get("count")).intValue());assertEquals(0,((Number)alerts.stream().filter(a->a.get("key").equals("adjustments-pending")).findFirst().orElseThrow().get("count")).intValue());assertEquals(0L,((Number)dashboard.records(filters("",""),"adjustments-pending",0).get("total")).longValue());assertEquals(0L,((Number)dashboard.records(filters("",""),"pickup-overdue",0).get("total")).longValue());assertEquals(0L,((Number)dashboard.records(filters("",""),"gps-alerts",0).get("total")).longValue());assertEquals(0L,((Number)dashboard.records(filters("",""),"purchases-pending",0).get("total")).longValue());assertEquals(1L,((Number)dashboard.records(filters("",""),"low-stock",0).get("total")).longValue());}
    @Test void categoryAndSpaceFiltersKeepPhysicalUnitsSeparate(){var d=dashboard.load(filters("ALUMINIO","RA1"));var rows=panel(d,"inventario","Material fisico disponible");assertEquals(1,rows.size());assertEquals("Aluminio",rows.getFirst().get("material"));assertEquals(0,((Number)rows.getFirst().get("completas")).intValue());assertEquals(1,((Number)rows.getFirst().get("retazos")).intValue());assertEquals(0,new java.math.BigDecimal("3.2").compareTo((java.math.BigDecimal)rows.getFirst().get("cantidad")));assertEquals("m",rows.getFirst().get("unidad"));assertEquals(1,((Number)dashboard.records(filters("ALUMINIO","RA1"),"remnants",0).get("total")).intValue());}
    @Test void rejectsInvalidDatesAndPagination(){assertThrows(ApiSupport.Failure.class,()->new DashboardService.Filters(LocalDate.of(2026,12,10),LocalDate.of(2026,12,1),null,null,null,null,null,null,null));assertThrows(ApiSupport.Failure.class,()->new DashboardService.Filters(LocalDate.of(2020,1,1),LocalDate.of(2026,1,1),null,null,null,null,null,null,null));assertThrows(ApiSupport.Failure.class,()->dashboard.records(filters("",""),"products",-1));}
    @Test void protectsReportsAndExports()throws Exception{
        mvc.perform(get("/api/pedidos/dashboards")).andExpect(status().isUnauthorized());
        for(String path:List.of("/api/pedidos/dashboards","/api/pedidos/dashboards/export/xlsx","/api/pedidos/dashboards/export/pdf","/api/pedidos/dashboards/records/products"))mvc.perform(get(path).header("Authorization","Bearer seller")).andExpect(status().isForbidden());
        mvc.perform(get("/api/pedidos/dashboards").header("Authorization","Bearer admin")).andExpect(status().isOk()).andExpect(jsonPath("$.timezone").value("America/Guayaquil"));
    }
    @Test void exportsRealDataAndDefinitions()throws Exception{
        var data=dashboard.load(filters("ALUMINIO",""));var dir=Path.of("target/dashboard-exports");Files.createDirectories(dir);
        for(String format:List.of("xlsx","pdf")){
            var response=mvc.perform(get("/api/pedidos/dashboards/export/"+format).param("section","inventario").param("category","ALUMINIO").header("Authorization","Bearer admin")).andExpect(status().isOk()).andReturn().getResponse();assertTrue(response.getContentAsByteArray().length>500);Files.write(dir.resolve("inventario."+format),response.getContentAsByteArray());
        }
        assertThrows(ApiSupport.Failure.class,()->DashboardExport.render(data,"invalid","xlsx"));
        byte[] escaped=DashboardExport.xlsx(List.of(List.of("=HYPERLINK(\"https://invalid\")","<texto>&")));assertTrue(escaped.length>100);
    }
    @SuppressWarnings("unchecked") @Test void groupsHistoricalEventsByEcuadorDateNotUtc(){
        for(String timestamp:List.of("2026-12-01T04:59:59Z","2026-12-01T05:00:00Z"))db.update("INSERT INTO pedidos.sale_order(id,client_name,delivery_mode,state,total,created_by,created_at) VALUES (?,'Cliente QA','RETIRO','POR_PREPARAR',0,?,?::timestamptz)",UUID.randomUUID(),UUID.randomUUID(),timestamp);
        var f=new DashboardService.Filters(LocalDate.of(2026,12,1),LocalDate.of(2026,12,1),"","","","","","","");
        var rows=panel(dashboard.load(f),"resumen","Pedidos creados por dia");assertEquals(1,rows.size());assertEquals("2026-12-01",rows.getFirst().get("label"));assertEquals(1,((Number)rows.getFirst().get("value")).intValue());
    }
    @SuppressWarnings("unchecked") @Test void treatsLegacyLogisticsDatesInTheirSourceZone(){
        for(String timestamp:List.of("2026-12-01 04:59:59","2026-12-01 05:00:00"))db.update("INSERT INTO logistica.rutas(id,codigo_ruta,estado,fecha_creacion) VALUES (?,?,'PENDIENTE',?::timestamp)",UUID.randomUUID(),UUID.randomUUID().toString(),timestamp);
        var f=new DashboardService.Filters(LocalDate.of(2026,12,1),LocalDate.of(2026,12,1),"","","","","","","");
        var rows=panel(dashboard.load(f),"logistica","Rutas del periodo por estado");assertEquals(1,rows.size());assertEquals("Pendientes",rows.getFirst().get("label"));assertEquals(1,((Number)rows.getFirst().get("value")).intValue());
    }
    @SuppressWarnings("unchecked") @Test void spaceDoesNotIncludeReservationFromAnotherRack(){
        for(var row:db.queryForList("SELECT id,length_m FROM retazos.piece WHERE product_id=?",product))db.update("INSERT INTO inventario.stock_reservation(id,order_id,product_id,piece_id,quantity) VALUES (?,?,?,?,?)",UUID.randomUUID(),UUID.randomUUID(),product,row.get("id"),((java.math.BigDecimal)row.get("length_m")).divide(new java.math.BigDecimal("6.4")));
        assertEquals(1,((Number)dashboard.records(filters("ALUMINIO","RA1"),"remnants",0).get("total")).intValue());assertEquals(0,((Number)dashboard.records(filters("ALUMINIO","RA1"),"unreserved",0).get("total")).intValue());
    }
    @SuppressWarnings("unchecked") @Test void dashboardsUseIndependentSupplierPurchaseAndFleetSources(){UUID supplier=UUID.randomUUID();db.update("INSERT INTO proveedores.supplier(id,ruc,name,active) VALUES (?,'1710034065001','Proveedor de prueba',true)",supplier);db.update("INSERT INTO compras.purchase(id,supplier_id,supplier_name,fingerprint,created_by) VALUES (?,?,?,'qa',?)",UUID.randomUUID(),supplier,"Proveedor de prueba",UUID.randomUUID());db.update("INSERT INTO flota.vehicle(id,plate,model,active,state) VALUES (?,'PAB1234','Modelo QA',true,'DISPONIBLE')",UUID.randomUUID());var data=dashboard.load(filters("",""));var suppliers=(List<Map<String,Object>>)section(data,"proveedores").get("metrics");assertEquals(1,((Number)suppliers.stream().filter(m->m.get("key").equals("purchases")).findFirst().orElseThrow().get("value")).intValue());var logistics=(List<Map<String,Object>>)section(data,"logistica").get("metrics");assertEquals(1,((Number)logistics.stream().filter(m->m.get("key").equals("vehicles")).findFirst().orElseThrow().get("value")).intValue());}
}
