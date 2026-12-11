package com.alumvid.flota;
import java.util.*;import org.junit.jupiter.api.*;import org.springframework.boot.test.context.*;import org.springframework.context.annotation.*;import org.springframework.beans.factory.annotation.Autowired;import org.springframework.test.context.*;import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.transaction.annotation.Transactional;import org.testcontainers.containers.PostgreSQLContainer;import static org.junit.jupiter.api.Assertions.*;
@SpringBootTest @Import(FleetIntegrationTest.Fakes.class) @Transactional
class FleetIntegrationTest {
 static final PostgreSQLContainer<?> PG=new PostgreSQLContainer<>("postgres:16-alpine");static final UUID DRIVER=UUID.randomUUID();
 @DynamicPropertySource static void database(DynamicPropertyRegistry r){PG.start();r.add("spring.datasource.url",PG::getJdbcUrl);r.add("spring.datasource.username",PG::getUsername);r.add("spring.datasource.password",PG::getPassword);}
 static class FakeRoutes extends RoutesPeer{String state="PENDIENTE";FakeRoutes(){super("http://127.0.0.1:1");}@Override Map<String,Object> get(UUID id,String b){return Map.of("id",id,"choferId",DRIVER,"estado",state);}}
 @TestConfiguration static class Fakes{@Bean @Primary FakeRoutes routes(){return new FakeRoutes();}}
 @Autowired FleetApi api;@Autowired FakeRoutes routes;@Autowired JdbcTemplate db;
 ApiSupport.Identity admin(){return new ApiSupport.Identity(UUID.randomUUID(),"Admin",Set.of("ADMINISTRADOR"),Set.of("DASHBOARD_READ","ROUTE_ASSIGN","ROUTE_READ_ALL","ROUTE_RETURN"),true,false);}
 UUID vehicle(){return (UUID)((Map<?,?>)api.create(new FleetApi.Vehicle("PAB1234","Camion QA",true,"DISPONIBLE"),admin())).get("id");}
 @BeforeEach void reset(){routes.state="PENDIENTE";}
 @Test void cannotAssignVehicleTwiceOrDeactivateAssigned(){UUID id=vehicle(),route=UUID.randomUUID(),request=UUID.randomUUID();api.assign(id,new FleetApi.Assignment(request,route),"Bearer qa",admin());api.assign(id,new FleetApi.Assignment(request,route),"Bearer qa",admin());assertThrows(org.springframework.dao.DataIntegrityViolationException.class,()->api.assign(id,new FleetApi.Assignment(UUID.randomUUID(),UUID.randomUUID()),"Bearer qa",admin()));}
 @Test void cannotReleaseAnActiveRoute(){UUID id=vehicle();api.assign(id,new FleetApi.Assignment(UUID.randomUUID(),UUID.randomUUID()),"Bearer qa",admin());routes.state="EN_CURSO";assertThrows(ApiSupport.Failure.class,()->api.release(id,new FleetApi.Release("Retorno"),"Bearer qa",admin()));routes.state="COMPLETADA";api.release(id,new FleetApi.Release("Vehiculo recibido en bodega"),"Bearer qa",admin());assertEquals(0,db.queryForObject("SELECT count(*) FROM flota.assignment WHERE released_at IS NULL",Integer.class));}
 @Test void driverCannotManageVehicles(){var driver=new ApiSupport.Identity(DRIVER,"Chofer",Set.of("CHOFER"),Set.of("ROUTE_OWN_READ","ROUTE_RETURN"),true,false);assertThrows(ApiSupport.Failure.class,()->api.create(new FleetApi.Vehicle("PAB1234","Modelo",true,"DISPONIBLE"),driver));}
}
