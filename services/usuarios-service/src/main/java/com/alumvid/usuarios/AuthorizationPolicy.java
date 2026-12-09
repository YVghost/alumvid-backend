package com.alumvid.usuarios;
import java.util.*;

/** Single source of truth. Extra functions never imply a role or financial access. */
public final class AuthorizationPolicy {
    private AuthorizationPolicy() {}
    private static Set<String> codes(String value) {return Set.of(value.split(" "));}
    public static final Map<String,Set<String>> GROUPS = Map.of(
        "CONDUCCION", codes("ROUTE_OWN_READ ROUTE_START ROUTE_EXECUTE DELIVERY_CONFIRM DELIVERY_EVIDENCE INCIDENT_WRITE DELIVERY_FAIL ROUTE_RETURN ROUTE_FINISH"),
        "COORDINACION", codes("ROUTE_READ_ALL ROUTE_CREATE ROUTE_PLAN ROUTE_ASSIGN ROUTE_UPDATE ROUTE_RESCHEDULE"),
        "MONITOREO", codes("GPS_READ_ALL"),
        "CATALOGO", codes("CATALOG_CREATE CATALOG_UPDATE VARIANTS_MANAGE PRODUCT_PHOTO_WRITE"));
    private static final Map<Users.Role,Set<String>> BASE = Map.of(
        Users.Role.ADMINISTRADOR, codes("INVENTORY_READ CATALOG_CREATE CATALOG_UPDATE VARIANTS_MANAGE PRODUCT_PHOTO_WRITE PRODUCT_DEACTIVATE STOCK_RECEIVE STOCK_ADJUST LOCATIONS_MANAGE MATERIAL_MOVE REMNANTS_READ REMNANTS_WRITE ORDERS_READ ORDERS_CREATE ORDERS_CANCEL ORDERS_PREPARE ORDERS_DISPATCH ORDERS_PICKUP RETURNS_RECEIVE CLIENTS_MANAGE PURCHASES_CREATE SUPPLIERS_MANAGE COST_READ DASHBOARD_READ AUDIT_READ ROUTE_OWN_READ ROUTE_START ROUTE_EXECUTE DELIVERY_CONFIRM DELIVERY_EVIDENCE INCIDENT_WRITE DELIVERY_FAIL ROUTE_RETURN ROUTE_FINISH ROUTE_READ_ALL ROUTE_CREATE ROUTE_PLAN ROUTE_ASSIGN ROUTE_UPDATE ROUTE_RESCHEDULE GPS_READ_ALL"),
        Users.Role.VENDEDOR, codes("INVENTORY_READ REMNANTS_READ ORDERS_READ ORDERS_CREATE ORDERS_CANCEL ORDERS_PICKUP CLIENTS_MANAGE PURCHASES_CREATE SUPPLIERS_MANAGE COST_READ"),
        Users.Role.BODEGUERO, codes("INVENTORY_READ CATALOG_CREATE CATALOG_UPDATE VARIANTS_MANAGE PRODUCT_PHOTO_WRITE STOCK_RECEIVE LOCATIONS_MANAGE MATERIAL_MOVE REMNANTS_READ REMNANTS_WRITE ORDERS_READ ORDERS_PREPARE ORDERS_DISPATCH ORDERS_PICKUP RETURNS_RECEIVE STOCK_ADJUST_REQUEST"),
        Users.Role.CHOFER, codes("ROUTE_OWN_READ ROUTE_START ROUTE_EXECUTE DELIVERY_CONFIRM DELIVERY_EVIDENCE INCIDENT_WRITE DELIVERY_FAIL ROUTE_RETURN ROUTE_FINISH"));
    public static Set<String> validate(Set<String> extra) {
        if(extra!=null && extra.stream().anyMatch(Objects::isNull))throw new ApiError(400,"Los permisos adicionales no pueden contener valores nulos");
        Set<String> result=extra==null?Set.of():Set.copyOf(extra);
        var assignable=new HashSet<String>();GROUPS.values().forEach(assignable::addAll);
        if(!assignable.containsAll(result))throw new ApiError(400,"Permiso adicional no permitido; selecciona funciones autorizadas");
        return result;
    }
    public static Set<String> validateForRole(Set<Users.Role> roles,Set<String> extra) {
        var result=validate(extra);
        if(primary(roles)==Users.Role.CHOFER && result.stream().anyMatch(GROUPS.get("CATALOGO")::contains))
            throw new ApiError(400,"El rol chofer no admite funciones de catalogo; revisa el rol principal");
        return result;
    }
    public static Users.Role primary(Set<Users.Role> roles) {
        if(roles==null || roles.size()!=1)throw new ApiError(400,"Selecciona exactamente un rol principal");
        return roles.iterator().next();
    }
    public static Set<String> effective(Set<Users.Role> roles,Set<String> extra,boolean master) {
        var result=new TreeSet<>(BASE.get(primary(roles)));
        result.addAll(validateForRole(roles,extra));
        if(master)result.add("USERS_MANAGE");
        return Collections.unmodifiableSet(result);
    }
}
