package com.alumvid.usuarios;
import java.util.*;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
class AuthorizationPolicyTest {
 @Test void onlyPrincipalManagesUsers() {
   assertFalse(AuthorizationPolicy.effective(Set.of(Users.Role.ADMINISTRADOR),Set.of(),false).contains("USERS_MANAGE"));
   assertTrue(AuthorizationPolicy.effective(Set.of(Users.Role.ADMINISTRADOR),Set.of(),true).contains("USERS_MANAGE"));
 }
 @Test void drivingExtraDoesNotGrantAdministrationInventoryOrCosts() {
   var p=AuthorizationPolicy.effective(Set.of(Users.Role.CHOFER),AuthorizationPolicy.GROUPS.get("COORDINACION"),false);
   assertTrue(p.contains("ROUTE_CREATE"));assertTrue(p.contains("ROUTE_EXECUTE"));
   for(var forbidden:List.of("USERS_MANAGE","COST_READ","STOCK_ADJUST","DASHBOARD_READ","INVENTORY_READ"))assertFalse(p.contains(forbidden));
 }
 @Test void sellerWithDrivingStaysSellerAndDefaultSellerCannotDrive() {
   var roles=Set.of(Users.Role.VENDEDOR);
   assertFalse(AuthorizationPolicy.effective(roles,Set.of(),false).contains("ROUTE_EXECUTE"));
   assertTrue(AuthorizationPolicy.effective(roles,AuthorizationPolicy.GROUPS.get("CONDUCCION"),false).contains("ROUTE_EXECUTE"));
   assertEquals(Users.Role.VENDEDOR,AuthorizationPolicy.primary(roles));
 }
 @Test void arbitrarySensitiveGrantsAndMultiplePrimaryRolesAreRejected() {
   assertThrows(ApiError.class,()->AuthorizationPolicy.validate(Collections.singleton(null)));
   for(var grant:List.of("COST_READ","USERS_MANAGE","ADMINISTRADOR","UNKNOWN"))assertThrows(ApiError.class,()->AuthorizationPolicy.validate(Set.of(grant)));
   assertThrows(ApiError.class,()->AuthorizationPolicy.primary(Set.of(Users.Role.VENDEDOR,Users.Role.CHOFER)));
 }
 @Test void monitoringAndCoordinationAreIndependent() {
   var p=AuthorizationPolicy.effective(Set.of(Users.Role.BODEGUERO),Set.of("GPS_READ_ALL"),false);
   assertTrue(p.contains("GPS_READ_ALL"));assertFalse(p.contains("ROUTE_CREATE"));assertFalse(p.contains("COST_READ"));
 }
}
