package com.alumvid.inventario;

import java.math.BigDecimal;
import java.util.*;
import java.util.concurrent.*;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.*;
import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class InventoryIntegrationTest {
    @Autowired InventoryRepository products;
    @Autowired MasterCatalogApi masters;
    @Autowired InventoryService service;
    @Autowired MockMvc mvc;
    @Autowired JdbcTemplate db;
    @MockitoBean AuthClient auth;
    final AuthClient.Identity admin=identity("ADMINISTRADOR");
    final AuthClient.Identity warehouse=identity("BODEGUERO");
    final AuthClient.Identity seller=identity("VENDEDOR");
    static AuthClient.Identity identity(String role) { return new AuthClient.Identity(UUID.randomUUID(),"TEST-ID","Operador de prueba",Set.of(role),false,true,false,switch(role){case "ADMINISTRADOR"->Set.of("INVENTORY_READ","CATALOG_CREATE","CATALOG_UPDATE","VARIANTS_MANAGE","PRODUCT_PHOTO_WRITE","PRODUCT_DEACTIVATE","STOCK_RECEIVE","STOCK_ADJUST","LOCATIONS_MANAGE","MATERIAL_MOVE","REMNANTS_READ","REMNANTS_WRITE","ORDERS_READ","ORDERS_CREATE","ORDERS_CANCEL","ORDERS_PREPARE","ORDERS_DISPATCH","ORDERS_PICKUP","RETURNS_RECEIVE","CLIENTS_MANAGE","PURCHASES_CREATE","SUPPLIERS_MANAGE","COST_READ","DASHBOARD_READ","AUDIT_READ","ROUTE_OWN_READ","ROUTE_START","ROUTE_EXECUTE","DELIVERY_CONFIRM","DELIVERY_EVIDENCE","INCIDENT_WRITE","DELIVERY_FAIL","ROUTE_RETURN","ROUTE_FINISH","ROUTE_READ_ALL","ROUTE_CREATE","ROUTE_PLAN","ROUTE_ASSIGN","ROUTE_UPDATE","ROUTE_RESCHEDULE","GPS_READ_ALL");case "VENDEDOR"->Set.of("INVENTORY_READ","REMNANTS_READ","ORDERS_READ","ORDERS_CREATE","ORDERS_CANCEL","ORDERS_PICKUP","CLIENTS_MANAGE","PURCHASES_CREATE","SUPPLIERS_MANAGE","COST_READ");case "BODEGUERO"->Set.of("INVENTORY_READ","CATALOG_CREATE","CATALOG_UPDATE","VARIANTS_MANAGE","PRODUCT_PHOTO_WRITE","STOCK_RECEIVE","LOCATIONS_MANAGE","MATERIAL_MOVE","REMNANTS_READ","REMNANTS_WRITE","ORDERS_READ","ORDERS_PREPARE","ORDERS_DISPATCH","ORDERS_PICKUP","RETURNS_RECEIVE","STOCK_ADJUST_REQUEST");case "CHOFER"->Set.of("ROUTE_OWN_READ","ROUTE_START","ROUTE_EXECUTE","DELIVERY_CONFIRM","DELIVERY_EVIDENCE","INCIDENT_WRITE","DELIVERY_FAIL","ROUTE_RETURN","ROUTE_FINISH");default->Set.of();}); }
    @BeforeEach void auth() {
        when(auth.identity("Bearer admin")).thenReturn(admin);
        when(auth.identity("Bearer warehouse")).thenReturn(warehouse);
        when(auth.identity("Bearer seller")).thenReturn(seller);
    }
    InventoryApi.ProductInput input(String code,InventoryRepository.Unit unit,boolean active) {
        return new InventoryApi.ProductInput(code,"Producto de prueba","VIDRIO",unit,"Descripción","Proveedor","EXT-1","BM",new BigDecimal("2"),active);
    }
    InventoryRepository.Product product() { return service.create(input("TST-"+UUID.randomUUID(),InventoryRepository.Unit.UNIDAD,true),admin); }
    InventoryApi.MovementInput move(InventoryRepository.MovementType type,String quantity) {
        return new InventoryApi.MovementInput(UUID.randomUUID(),type,new BigDecimal(quantity),"Motivo de prueba","REF-1");
    }
    @Test void rolesRestrictWritesButAllowConsultation() throws Exception {
        var p=product();
        mvc.perform(get("/api/products")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/products").header("Authorization","Bearer seller")).andExpect(status().isOk());
        mvc.perform(get("/api/products/"+p.id()).header("Authorization","Bearer seller")).andExpect(jsonPath("$.stock").value("0.000000000000"));
        mvc.perform(post("/api/products").header("Authorization","Bearer warehouse").contentType("application/json").content("{}"))
            .andExpect(status().isBadRequest());
        String body="{\"requestId\":\""+UUID.randomUUID()+"\",\"type\":\"INGRESO\",\"quantity\":5,\"reason\":\"Recepción\"}";
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer seller").contentType("application/json").content(body)).andExpect(status().isForbidden());
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer warehouse").contentType("application/json").content(body)).andExpect(status().isOk());
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer warehouse").contentType("application/json").content(body.replace("INGRESO","AJUSTE"))).andExpect(status().isForbidden());
    }
    @Test void pieceManagedProductsRejectGenericMovements() throws Exception {
        var p=product();
        db.update("UPDATE inventario.product SET pieces_managed=TRUE WHERE id=?",p.id());
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer admin").contentType("application/json")
            .content("{\"requestId\":\""+UUID.randomUUID()+"\",\"type\":\"INGRESO\",\"quantity\":1,\"reason\":\"Ingreso manual\"}"))
            .andExpect(status().isConflict());
        assertEquals(0,new BigDecimal("0").compareTo(products.get(p.id(),false).stock()));
        assertThrows(InventoryError.class,()->service.update(p.id(),input(p.code(),InventoryRepository.Unit.METRO,true),admin));
    }
    @Test void preservesDecimalStockAndLedger() {
        var p=product();
        db.update("UPDATE inventario.product SET stock=61.83 WHERE id=?",p.id());
        service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"1"),warehouse);
        var out=service.move(p.id(),move(InventoryRepository.MovementType.AJUSTE,"62.50"),admin);
        assertEquals(0,new BigDecimal("62.50").compareTo(products.get(p.id(),false).stock()));
        assertEquals(0,new BigDecimal("62.83").compareTo(out.stockBefore()));
        assertEquals(admin.id(),out.actorId());assertEquals("Motivo de prueba",out.reason());
        assertEquals(2,products.movements(p.id(),0,20).total());
    }
    @Test void duplicateRequestsDoNotDoubleStockAndChangedPayloadIsRejected() {
        var p=product();var request=move(InventoryRepository.MovementType.INGRESO,"10");
        var first=service.move(p.id(),request,admin);var second=service.move(p.id(),request,admin);
        assertEquals(first.id(),second.id());assertEquals(1,products.movements(p.id(),0,20).total());
        var changed=new InventoryApi.MovementInput(request.requestId(),request.type(),new BigDecimal("11"),request.reason(),request.reference());
        assertEquals(409,assertThrows(InventoryError.class,()->service.move(p.id(),changed,admin)).status);
    }
    @Test void manualOutflowsAreRejectedBecauseOrdersMoveStock() {
        var p=product();service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"3"),admin);
        assertEquals(409,assertThrows(InventoryError.class,()->service.move(p.id(),move(InventoryRepository.MovementType.SALIDA,"1"),warehouse)).status);
        assertEquals(409,assertThrows(InventoryError.class,()->service.move(p.id(),move(InventoryRepository.MovementType.SALIDA,"1"),admin)).status);
        assertEquals(0,new BigDecimal("3").compareTo(products.get(p.id(),false).stock()));
        assertEquals(1,products.movements(p.id(),0,20).total());
    }
    @Test void adjustmentUsesPhysicalTotalAndDeactivationPreservesHistory() {
        var p=product();service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"10"),admin);
        var adjust=service.move(p.id(),move(InventoryRepository.MovementType.AJUSTE,"4"),admin);
        assertEquals(0,new BigDecimal("-6").compareTo(adjust.delta()));
        assertEquals(409,assertThrows(InventoryError.class,()->service.update(p.id(),input(p.code(),p.unit(),false),admin)).status);
        service.move(p.id(),move(InventoryRepository.MovementType.AJUSTE,"0"),admin);
        service.update(p.id(),input(p.code(),p.unit(),false),admin);
        assertFalse(products.get(p.id(),false).active());assertEquals(3,products.movements(p.id(),0,20).total());
        assertTrue(products.history(p.id()).size()>=2);
        assertThrows(InventoryError.class,()->service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"1"),admin));
    }
    @Test void cannotChangeUnitAfterMovementAndValidatesScaleAndReason() throws Exception {
        var p=product();service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"1"),admin);
        assertEquals(409,assertThrows(InventoryError.class,()->service.update(p.id(),input(p.code(),InventoryRepository.Unit.METRO,true),admin)).status);
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer admin").contentType("application/json")
            .content("{\"requestId\":\""+UUID.randomUUID()+"\",\"type\":\"INGRESO\",\"quantity\":0.00001,\"reason\":\" \"}"))
            .andExpect(status().isBadRequest());
        mvc.perform(get("/api/products?size=101").header("Authorization","Bearer admin")).andExpect(status().isBadRequest());
    }
    @Test void authOutageReturns503AndHealthRemainsAvailable() throws Exception {
        when(auth.identity("Bearer unavailable")).thenThrow(new InventoryError(503,"El servicio de usuarios no está disponible"));
        mvc.perform(get("/api/products").header("Authorization","Bearer unavailable")).andExpect(status().isServiceUnavailable());
        mvc.perform(get("/actuator/health")).andExpect(status().isOk());
        var realClient=new AuthClient("http://127.0.0.1:1");
        assertEquals(503,assertThrows(InventoryError.class,()->realClient.identity("Bearer test")).status);
    }
    @Test @Transactional(propagation=Propagation.NOT_SUPPORTED)
    void simultaneousReceiptsDoNotLoseUpdates() throws Exception {
        var p=product();var executor=Executors.newFixedThreadPool(2);var start=new CountDownLatch(1);
        try {
            service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"10"),admin);
            Callable<Boolean> receipt=()->{start.await();service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"7"),warehouse);return true;};
            var a=executor.submit(receipt);var b=executor.submit(receipt);start.countDown();
            assertTrue(a.get(10,TimeUnit.SECONDS));assertTrue(b.get(10,TimeUnit.SECONDS));
            assertEquals(0,new BigDecimal("24").compareTo(products.get(p.id(),false).stock()));
            assertEquals(3,products.movements(p.id(),0,20).total());
        } finally {
            executor.shutdownNow();executor.awaitTermination(5,TimeUnit.SECONDS);
            db.update("DELETE FROM inventario.movement WHERE product_id=?",p.id());
            db.update("DELETE FROM inventario.catalog_event WHERE product_id=?",p.id());
            if (Boolean.TRUE.equals(db.queryForObject("SELECT to_regclass('ubicaciones.placement') IS NOT NULL", Boolean.class))) {
                db.update("DELETE FROM ubicaciones.placement WHERE product_id=?",p.id());
                db.update("DELETE FROM ubicaciones.event WHERE product_id=?",p.id());
            }
            db.update("DELETE FROM inventario.product WHERE id=?",p.id());
        }
    }
    @Test void withdrawalsAndAdjustmentsCannotConsumeReservedStock() throws Exception {
        var p=product();
        db.update("UPDATE inventario.product SET stock=5 WHERE id=?",p.id());
        db.update("INSERT INTO inventario.stock_reservation(id,order_id,product_id,quantity) VALUES (?,?,?,4)",UUID.randomUUID(),UUID.randomUUID(),p.id());
        for(String type:List.of("SALIDA","AJUSTE"))mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer admin").contentType("application/json")
            .content("{\"requestId\":\""+UUID.randomUUID()+"\",\"type\":\""+type+"\",\"quantity\":2,\"reason\":\"Verificacion de reservas\"}"))
            .andExpect(status().isConflict());
        assertEquals(0,new BigDecimal("5").compareTo(products.get(p.id(),false).stock()));
    }

    @Test void driverCannotReadOrModifyInventory() throws Exception {
        when(auth.identity("Bearer driver")).thenReturn(identity("CHOFER"));var p=product();
        mvc.perform(get("/api/products/"+p.id()).header("Authorization","Bearer driver")).andExpect(status().isForbidden());
        mvc.perform(get("/api/products/"+p.id()+"/movements").header("Authorization","Bearer driver")).andExpect(status().isForbidden());
        mvc.perform(post("/api/products/"+p.id()+"/movements").header("Authorization","Bearer driver").contentType("application/json").content("{}")).andExpect(status().isForbidden());
        mvc.perform(post("/api/products").header("Authorization","Bearer driver").contentType("application/json").content("{}")).andExpect(status().isForbidden());
    }

    @Test void catalogExtraDoesNotGrantDeactivationOrStockAdjustment() {
        var editor=new AuthClient.Identity(UUID.randomUUID(),"QA","Editor",Set.of("VENDEDOR"),false,true,false,Set.of("CATALOG_CREATE","CATALOG_UPDATE","INVENTORY_READ"));
        var p=service.create(input("EXTRA-"+UUID.randomUUID().toString().substring(0,8),InventoryRepository.Unit.UNIDAD,true),editor);
        assertNotNull(p.id());
        assertEquals(403,assertThrows(InventoryError.class,()->service.update(p.id(),input(p.code(),InventoryRepository.Unit.UNIDAD,false),editor)).status);
        assertEquals(403,assertThrows(InventoryError.class,()->service.move(p.id(),move(InventoryRepository.MovementType.AJUSTE,"1"),editor)).status);
    }

    @Test void mastersPreserveVariantIdsAndStockWhenRegrouped(){var p=product();var created=(Map<?,?>)masters.create(new MasterCatalogApi.Master("MASTER-"+UUID.randomUUID().toString().substring(0,8),"Familia QA",p.category()),admin);UUID master=(UUID)created.get("id");masters.link(master,new MasterCatalogApi.Link(p.id()),warehouse);assertEquals(master,db.queryForObject("SELECT master_id FROM inventario.product WHERE id=?",UUID.class,p.id()));assertEquals(p.stock(),products.get(p.id(),false).stock());assertEquals(p.id(),products.get(p.id(),false).id());assertThrows(InventoryError.class,()->masters.link(master,new MasterCatalogApi.Link(p.id()),seller));}
    @Test void photosAreValidatedAndReadRequiresAuthentication()throws Exception{var p=product();var image=new java.awt.image.BufferedImage(3,3,java.awt.image.BufferedImage.TYPE_INT_RGB);var out=new java.io.ByteArrayOutputStream();javax.imageio.ImageIO.write(image,"png",out);masters.upload(p.id(),new org.springframework.mock.web.MockMultipartFile("file","foto.png","image/png",out.toByteArray()),warehouse);assertEquals("image/png",masters.photo(p.id(),false).getHeaders().getContentType().toString());assertThrows(InventoryError.class,()->masters.upload(p.id(),new org.springframework.mock.web.MockMultipartFile("file","fake.png","image/png","not an image".getBytes()),warehouse));mvc.perform(get("/api/inventario/masters/"+p.id()+"/photo")).andExpect(status().isUnauthorized());assertThrows(InventoryError.class,()->masters.deletePhoto(p.id(),seller));}
    @Test void physicalReceiptsRequireIntegersAndNewProductsHaveNoFreeUnit(){var p=product();assertEquals(400,assertThrows(InventoryError.class,()->service.move(p.id(),move(InventoryRepository.MovementType.INGRESO,"0.5"),admin)).status);assertEquals(400,assertThrows(InventoryError.class,()->service.create(input("M-"+UUID.randomUUID().toString().substring(0,8),InventoryRepository.Unit.METRO,true),admin)).status);}
}
