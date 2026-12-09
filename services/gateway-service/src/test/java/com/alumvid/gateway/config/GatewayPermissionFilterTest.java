package com.alumvid.gateway.config;
import java.util.Set;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
class GatewayPermissionFilterTest {
 @Test void driverHasNoInventoryOrUserAdministrationAccess() {
   var driving=Set.of("ROUTE_EXECUTE","ROUTE_OWN_READ");
   assertTrue(GatewayPermissionFilter.allowed("/api/v1/logistica/rutas",driving));
   assertFalse(GatewayPermissionFilter.allowed("/api/products",driving));
   assertFalse(GatewayPermissionFilter.allowed("/api/admin/users",driving));
   assertFalse(GatewayPermissionFilter.allowed("/api/pedidos/orders",Set.of()));
 }
 @Test void administratorAuditDoesNotImplyUserManagement() {
   assertTrue(GatewayPermissionFilter.allowed("/api/admin/audit",Set.of("AUDIT_READ")));
   assertFalse(GatewayPermissionFilter.allowed("/api/admin/users",Set.of("AUDIT_READ")));
 }
 @Test void businessReportsRequireTheirOwnPermission() {
   assertFalse(GatewayPermissionFilter.allowed("/api/pedidos/dashboards",Set.of("ORDERS_READ")));
   assertFalse(GatewayPermissionFilter.allowed("/api/pedidos/dashboards/export/pdf",Set.of("COST_READ","ORDERS_READ")));
   assertTrue(GatewayPermissionFilter.allowed("/api/pedidos/dashboards",Set.of("DASHBOARD_READ")));
 }
}
