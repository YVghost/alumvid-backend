package com.alumvid.logistica.spatial;

import com.alumvid.logistica.LogisticaServiceApplication;
import com.alumvid.logistica.model.*;
import com.alumvid.logistica.repository.*;
import com.alumvid.logistica.util.GeometryUtil;
import com.github.dockerjava.api.model.PortBinding;
import com.github.dockerjava.api.model.Ports;
import com.github.dockerjava.api.model.ExposedPort;
import java.nio.file.*;
import java.sql.*;
import java.time.LocalDateTime;
import java.util.*;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.*;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.*;
import org.testcontainers.utility.DockerImageName;
import static org.junit.jupiter.api.Assertions.*;

/** No production credentials, named volumes or database drops. Real PG16/PostGIS3.4 only. */
@Testcontainers
class PostgisSchemaIntegrationTest {
    @Container static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>(
        DockerImageName.parse("postgis/postgis:16-3.4").asCompatibleSubstituteFor("postgres"))
        .withDatabaseName("spatial_harness").withUsername("spatial_test").withPassword("test-only-spatial-password")
        .withTmpFs(Map.of("/var/lib/postgresql/data","rw"))
        .withCreateContainerCmdModifier(cmd -> cmd.getHostConfig().withPortBindings(
            new PortBinding(Ports.Binding.bindIpAndPort("127.0.0.1",0),new ExposedPort(5432))));
    String url(String db) {return "jdbc:postgresql://127.0.0.1:"+POSTGRES.getMappedPort(5432)+"/"+db;}
    Connection connect(String db) throws SQLException {return DriverManager.getConnection(url(db),POSTGRES.getUsername(),POSTGRES.getPassword());}
    String database() throws SQLException {
        String db="spatial_"+UUID.randomUUID().toString().replace("-","");
        try(var c=DriverManager.getConnection(POSTGRES.getJdbcUrl(),POSTGRES.getUsername(),POSTGRES.getPassword());var s=c.createStatement()) {s.execute("CREATE DATABASE "+db+" TEMPLATE template0");}
        return db;
    }
    void execute(String db,String sql) throws SQLException {try(var c=connect(db);var s=c.createStatement()){s.execute(sql);}}
    String scalar(String db,String sql) throws SQLException {try(var c=connect(db);var s=c.createStatement();var rs=s.executeQuery(sql)){assertTrue(rs.next());return rs.getMetaData().getColumnType(1)==Types.BOOLEAN || rs.getMetaData().getColumnType(1)==Types.BIT ? Boolean.toString(rs.getBoolean(1)) : rs.getString(1);}}
    ConfigurableApplicationContext application(String db,String schema,boolean migrate) {
        return new SpringApplicationBuilder(LogisticaServiceApplication.class).profiles("prod").run(
            "--server.address=127.0.0.1","--server.port=0","--spring.main.banner-mode=off","--logging.level.root=ERROR",
            "--DB_HOST=127.0.0.1","--DB_PORT="+POSTGRES.getMappedPort(5432),"--DB_NAME="+db,
            "--DB_USER="+POSTGRES.getUsername(),"--DB_PASSWORD="+POSTGRES.getPassword(),
            "--JWT_SECRET=test-only-spatial-jwt-key-longer-than-thirty-two-characters",
            "--GOOGLE_MAPS_API_KEY=test-only-unused","--CORS_ALLOWED_ORIGINS=https://app.mateovghost.com",
            (schema==null ? "--alumvid.spatial-test=true" : "--spring.datasource.hikari.data-source-properties.currentSchema="+schema),
            "--spring.jpa.hibernate.ddl-auto=validate","--spring.flyway.enabled="+migrate);
    }
    @Test void freshDatabaseInstallsPublicAndSupportsSpatialJpa() throws Exception {
        String db=database();
        try(var context=application(db,null,true)) {
            assertEquals("public",extensionSchema(db));assertEquals("4",version(db));
            exerciseSpatialIo(context,db,"public");
        }
    }
    @Test void legacySchemaReproducesFailureThenUpgradesWithoutMovingObjects() throws Exception {
        String db=database();
        // Historical V1 itself installs PostGIS in Flyway defaultSchema=logistica.
        // No root init.sql and no new callback are executed during this reproduction.
        Path historical=Files.createTempDirectory("alumvid-historical-migrations");
        for(String name:List.of("V1__baseline_logistica.sql","V2__commercial_manifest.sql")) {
            try(var stream=getClass().getResourceAsStream("/db/migration/"+name)){Files.copy(Objects.requireNonNull(stream),historical.resolve(name));}
        }
        Flyway.configure().dataSource(url(db),POSTGRES.getUsername(),POSTGRES.getPassword()).schemas("logistica")
            .defaultSchema("logistica").baselineOnMigrate(true).baselineVersion("0").target("2")
            .locations("filesystem:"+historical.toString().replace('\\','/')).load().migrate();
        assertEquals("logistica",extensionSchema(db));
        assertEquals("false",scalar(db,"SELECT extrelocatable FROM pg_extension WHERE extname='postgis'"));
        try(var c=connect(db);var columns=c.getMetaData().getColumns(null,"logistica","despachos","coordenada_entrega")) {
            assertTrue(columns.next());assertEquals(Types.OTHER,columns.getInt("DATA_TYPE"));assertTrue(columns.getString("TYPE_NAME").contains("logistica"));
        }
        Exception old=assertThrows(Exception.class,()->{try(var ignored=application(db,"public",false)) {fail("Old search_path must fail schema validation");}});
        String causes="";for(Throwable e=old;e!=null;e=e.getCause())causes+=e.getMessage()+"\n";
        assertTrue(causes.contains("wrong column type")&&causes.contains("coordenada_entrega"),causes);
        UUID pedido=UUID.randomUUID(),despacho=UUID.randomUUID();
        execute(db,"INSERT INTO logistica.pedidos(id,cliente,direccion_texto,coordenada_destino,estado) VALUES ('"+pedido+"','QA legacy','QA address',logistica.ST_GeomFromEWKT('SRID=4326;POINT(-78.5 -0.2)'),'PENDIENTE');"+
            "INSERT INTO logistica.despachos(id,pedido_id,fecha_asignacion,estado,coordenada_entrega) VALUES ('"+despacho+"','"+pedido+"',CURRENT_TIMESTAMP,'PENDIENTE',logistica.ST_GeomFromEWKT('SRID=4326;POINT(-78.5001 -0.2001)')); ");
        String functionsBefore=scalar(db,"SELECT md5(string_agg(p.oid::text,',' ORDER BY p.oid)) FROM pg_proc p JOIN pg_depend d ON d.classid='pg_proc'::regclass AND d.objid=p.oid WHERE d.deptype='e' AND d.refobjid=(SELECT oid FROM pg_extension WHERE extname='postgis')");
        String extensionOid=scalar(db,"SELECT oid FROM pg_extension WHERE extname='postgis'");
        String indexOids=scalar(db,"SELECT string_agg(indexrelid::text,',' ORDER BY indexrelid) FROM pg_index WHERE indrelid IN ('logistica.pedidos'::regclass,'logistica.despachos'::regclass)");
        String constraints=scalar(db,"SELECT string_agg(oid::text,',' ORDER BY oid) FROM pg_constraint WHERE conrelid IN ('logistica.pedidos'::regclass,'logistica.despachos'::regclass)");
        String before=scalar(db,"SELECT encode(logistica.ST_AsEWKB(coordenada_entrega),'hex') FROM logistica.despachos WHERE id='"+despacho+"'");
        try(var context=application(db,null,true)) {
            assertEquals("logistica",extensionSchema(db));assertEquals("4",version(db));
            assertEquals(functionsBefore,scalar(db,"SELECT md5(string_agg(p.oid::text,',' ORDER BY p.oid)) FROM pg_proc p JOIN pg_depend d ON d.classid='pg_proc'::regclass AND d.objid=p.oid WHERE d.deptype='e' AND d.refobjid=(SELECT oid FROM pg_extension WHERE extname='postgis')"));
            assertEquals(extensionOid,scalar(db,"SELECT oid FROM pg_extension WHERE extname='postgis'"));
            assertEquals(indexOids,scalar(db,"SELECT string_agg(indexrelid::text,',' ORDER BY indexrelid) FROM pg_index WHERE indrelid IN ('logistica.pedidos'::regclass,'logistica.despachos'::regclass)"));
            assertEquals(constraints,scalar(db,"SELECT string_agg(oid::text,',' ORDER BY oid) FROM pg_constraint WHERE conrelid IN ('logistica.pedidos'::regclass,'logistica.despachos'::regclass)"));
            assertEquals(before,scalar(db,"SELECT encode(logistica.ST_AsEWKB(coordenada_entrega),'hex') FROM logistica.despachos WHERE id='"+despacho+"'"));
            var existing=context.getBean(DespachoRepository.class).findById(despacho).orElseThrow();
            assertEquals(4326,existing.getCoordenadaEntrega().getSRID());assertEquals(pedido,existing.getPedido().getId());
            exerciseSpatialIo(context,db,"logistica");
        }
        // Clean only temporary copies of immutable migration resources, not database objects.
        try(var files=Files.list(historical)) {for(Path p:files.toList())Files.delete(p);}
        Files.delete(historical);
    }
    String extensionSchema(String db) throws SQLException {return scalar(db,"SELECT n.nspname FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='postgis'");}
    String version(String db) throws SQLException {return scalar(db,"SELECT version FROM logistica.flyway_schema_history WHERE success AND type='SQL' ORDER BY installed_rank DESC LIMIT 1");}
    void exerciseSpatialIo(ConfigurableApplicationContext context,String db,String schema) throws Exception {
        var pedidos=context.getBean(PedidoRepository.class);var despachos=context.getBean(DespachoRepository.class);
        var pedido=pedidos.saveAndFlush(Pedido.builder().cliente("QA spatial").direccionTexto("QA address").coordenadaDestino(GeometryUtil.crearPunto(-0.2,-78.5)).build());
        var despacho=despachos.saveAndFlush(Despacho.builder().pedido(pedido).fechaAsignacion(LocalDateTime.now()).coordenadaEntrega(GeometryUtil.crearPunto(-0.2001,-78.5001)).build());
        var loaded=despachos.findById(despacho.getId()).orElseThrow();assertEquals(4326,loaded.getCoordenadaEntrega().getSRID());assertEquals(-78.5001,loaded.getCoordenadaEntrega().getX(),1e-9);
        Double meters=despachos.calcularDistanciaEntregaPostGIS(despacho.getId());assertNotNull(meters);assertTrue(meters>0&&meters<100);
        String prefix=schema+".";
        assertEquals("4326",scalar(db,"SELECT "+prefix+"ST_SRID("+prefix+"ST_SetSRID("+prefix+"ST_MakePoint(-78.5,-0.2),4326))"));
        assertEquals("true",scalar(db,"SELECT "+prefix+"ST_DWithin(coordenada_entrega::"+prefix+"geography,(SELECT coordenada_destino::"+prefix+"geography FROM logistica.pedidos WHERE id='"+pedido.getId()+"'),100) FROM logistica.despachos WHERE id='"+despacho.getId()+"'"));
        assertTrue(scalar(db,"SELECT indexdef FROM pg_indexes WHERE schemaname='logistica' AND indexname='idx_despachos_coordenada_entrega'").contains("gist"));
        assertEquals("1",scalar(db,"SELECT count(*) FROM logistica.despachos WHERE id='"+despacho.getId()+"' AND pedido_id='"+pedido.getId()+"'"));
    }
}
