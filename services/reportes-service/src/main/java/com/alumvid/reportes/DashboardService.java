package com.alumvid.reportes;

import java.time.*;
import java.util.*;
import org.springframework.jdbc.core.namedparam.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.*;

/**
 * Read-only business reporting over the existing shared database. No synthetic KPI values.
 *
 * <p>Five decision-oriented dashboards: resumen, inventario (incluye retazos), pedidos (incluye
 * clientes), logistica (incluye choferes y flota) y proveedores (incluye compras). Each section
 * returns metrics (with optional target), panels (typed charts or tables) and short notes.
 */
@Service
class DashboardService {
    static final ZoneId ECUADOR = ZoneId.of("America/Guayaquil");

    record Filters(LocalDate from, LocalDate to, String category, String q, String supplier, String space, String client, String driver, String state) {
        Filters {
            LocalDate today = LocalDate.now(ECUADOR);
            from = from == null ? today.withDayOfMonth(1) : from;
            to = to == null ? today : to;
            if (to.isBefore(from) || from.plusYears(2).isBefore(to)) throw new ApiSupport.Failure(400, "El rango debe ser valido y no superar dos anos");
            category = clean(category); q = clean(q); supplier = clean(supplier); space = clean(space); client = clean(client); driver = clean(driver); state = clean(state);
        }
        private static String clean(String s) { if (s == null) return ""; if (s.length() > 150) throw new ApiSupport.Failure(400, "Filtro demasiado largo"); return s.trim(); }
        MapSqlParameterSource params() {
            return new MapSqlParameterSource().addValue("from", from.atStartOfDay(ECUADOR).toOffsetDateTime()).addValue("until", to.plusDays(1).atStartOfDay(ECUADOR).toOffsetDateTime())
                .addValue("localFrom", from.atStartOfDay()).addValue("localUntil", to.plusDays(1).atStartOfDay()).addValue("category", category).addValue("q", q.toLowerCase(Locale.ROOT))
                .addValue("supplier", supplier).addValue("space", space).addValue("client", client.toLowerCase(Locale.ROOT)).addValue("driver", driver).addValue("state", state);
        }
    }

    private final NamedParameterJdbcTemplate db;
    private final ZoneId logisticsZone;
    DashboardService(org.springframework.jdbc.core.JdbcTemplate jdbc, @org.springframework.beans.factory.annotation.Value("${DASHBOARD_LOGISTICS_ZONE:}") String zone) {
        db = new NamedParameterJdbcTemplate(jdbc);
        logisticsZone = zone.isBlank() ? ZoneId.systemDefault() : ZoneId.of(zone);
    }
    private MapSqlParameterSource params(Filters f) {
        return f.params().addValue("localFrom", f.from.atStartOfDay(ECUADOR).withZoneSameInstant(logisticsZone).toLocalDateTime())
            .addValue("localUntil", f.to.plusDays(1).atStartOfDay(ECUADOR).withZoneSameInstant(logisticsZone).toLocalDateTime()).addValue("logZone", logisticsZone.getId());
    }

    // ---------------------------------------------------------------- SQL scopes
    static final String PRODUCT = " (:category='' OR p.category=:category) AND (:q='' OR position(:q IN lower(p.code||' '||p.name))>0) AND (:supplier='' OR p.supplier=:supplier) ";
    static final String PRODUCT_SCOPE = PRODUCT + " AND (:space='' OR p.location=:space OR EXISTS(SELECT 1 FROM retazos.piece x WHERE x.product_id=p.id AND x.location=:space) OR EXISTS(SELECT 1 FROM ubicaciones.placement pl JOIN ubicaciones.space sp ON sp.id=pl.space_id WHERE pl.product_id=p.id AND sp.code=:space AND pl.quantity>0)) ";
    static final String ORDERS = " (:client='' OR position(:client IN lower(o.client_name))>0) AND (:state='' OR o.state=:state) AND (:category='' AND :q='' AND :supplier='' AND :space='' OR EXISTS(SELECT 1 FROM pedidos.order_line ol JOIN inventario.product p ON p.id=ol.product_id WHERE ol.order_id=o.id AND " + PRODUCT_SCOPE + ")) ";
    static final String ORDER_PERIOD = " o.created_at>=:from AND o.created_at<:until AND " + ORDERS;
    static final String ROUTES = " (:driver='' OR r.chofer_id::text=:driver) AND (:state='' OR r.estado=:state) AND (:client='' AND :category='' AND :q='' AND :supplier='' AND :space='' OR EXISTS(SELECT 1 FROM logistica.despachos d JOIN pedidos.commercial_shipment sh ON sh.dispatch_id=d.id JOIN pedidos.sale_order o ON o.id=sh.order_id WHERE d.ruta_id=r.id AND " + ORDERS.replace("(:state='' OR o.state=:state) AND ", "") + ")) ";
    static final String PARTIAL = "coalesce(x.length_m,x.width_cm*x.height_cm)<coalesce(f.full_length_m,f.full_width_cm*f.full_height_cm)";
    static final String ACTIVE_ORDER = " o.state NOT IN ('ENTREGADO','CANCELADO','VENCIDO','BORRADOR') ";
    static final String PS = " FROM inventario.product p WHERE " + PRODUCT_SCOPE;
    static final String REM = " FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id JOIN inventario.product p ON p.id=x.product_id WHERE " + PRODUCT + " AND (:space='' OR x.location=:space) AND " + PARTIAL;
    static final String UNLOCATED = " AND p.stock>0 AND (CASE WHEN p.pieces_managed THEN EXISTS(SELECT 1 FROM retazos.piece x WHERE x.product_id=p.id AND x.state='DISPONIBLE' AND trim(x.location)='') OR EXISTS(SELECT 1 FROM retazos.material_format f WHERE f.product_id=p.id AND f.unallocated_measure>0) ELSE p.stock>(SELECT coalesce(sum(pl.quantity),0) FROM ubicaciones.placement pl WHERE pl.product_id=p.id) END)";
    static final String DISPATCH = " FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id WHERE d.fecha_asignacion>=:localFrom AND d.fecha_asignacion<:localUntil AND " + ROUTES;
    static final String CUTS = " FROM (SELECT product_id,created_at,result FROM retazos.operation WHERE action='CORTE' UNION ALL SELECT product_id,created_at,jsonb_build_object('detail',jsonb_build_object('sourcePieceId',source_piece_id,'usedMeasure',used_measure,'wasteMeasure',waste_measure)) FROM pedidos.material_cut) op JOIN inventario.product p ON p.id=op.product_id JOIN retazos.material_format f ON f.product_id=p.id JOIN retazos.piece x ON x.id::text=op.result->'detail'->>'sourcePieceId' WHERE op.created_at>=:from AND op.created_at<:until AND " + PRODUCT + " AND (:space='' OR x.location=:space)";
    static final String UNASSIGNED = " AND o.delivery_mode='ENTREGA' AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO','ENTREGADO') AND EXISTS(SELECT 1 FROM pedidos.fulfillment_item fi WHERE fi.order_id=o.id AND fi.quantity>fi.delivered_quantity+fi.dispatched_quantity+fi.returned_quantity)";
    static final String PICKUP_OVERDUE = " AND o.delivery_mode='RETIRO' AND o.state='LISTO' AND o.pickup_at IS NOT NULL AND o.pickup_at<CURRENT_TIMESTAMP";
    static final String EXPIRING = " AND " + ACTIVE_ORDER + " AND o.expires_at>=CURRENT_TIMESTAMP AND o.expires_at<CURRENT_TIMESTAMP+interval '24 hours'";
    /** Minutes spent on each delivered stop: from the previous delivery of the same route (or the route start) to this delivery. */
    static final String STOP_MINUTES = "CASE WHEN d.estado='ENTREGADO' AND d.fecha_entrega IS NOT NULL THEN extract(epoch FROM (d.fecha_entrega-coalesce(lag(d.fecha_entrega) OVER(PARTITION BY d.ruta_id,(d.estado='ENTREGADO' AND d.fecha_entrega IS NOT NULL) ORDER BY d.fecha_entrega),d.fecha_inicio_ruta,r.fecha_inicio)))/60 END";
    static final String EVIDENCE = "(nullif(trim(d.foto_pod_url),'') IS NOT NULL AND nullif(trim(d.firma_url),'') IS NOT NULL)";
    static final String AGE_BUCKET = "CASE WHEN x.created_at>=CURRENT_TIMESTAMP-interval '30 days' THEN '0-30 dias' WHEN x.created_at>=CURRENT_TIMESTAMP-interval '60 days' THEN '31-60 dias' WHEN x.created_at>=CURRENT_TIMESTAMP-interval '90 days' THEN '61-90 dias' ELSE 'Mas de 90 dias' END";
    static final String ORDER_STAGES = "(VALUES ('PENDIENTE_MATERIAL','Esperando material',1),('POR_PREPARAR','Por preparar',2),('RESERVADO','Por preparar',2),('EN_PREPARACION','En preparacion',3),('PARCIAL','En preparacion',3),('LISTO','Listos',4),('EN_REPARTO','En reparto',5),('RETRASADO','Retrasados',6)) st(code,label,ord)";
    static final Map<String, String> ROUTE_STATES = Map.of("PENDIENTE", "Pendientes", "EN_CURSO", "En curso", "COMPLETADA", "Completadas", "CANCELADA", "Canceladas");
    static final Map<String, String> PURCHASE_STATES = Map.of("PENDIENTE", "Por recibir", "PARCIAL", "Recibidas en parte", "RECIBIDA", "Recibidas");

    // ---------------------------------------------------------------- helpers
    List<Map<String, Object>> rows(String sql, Filters f) { return db.queryForList(sql, params(f)); }
    boolean table(String name) { return Boolean.TRUE.equals(db.queryForObject("SELECT to_regclass(:name) IS NOT NULL", Map.of("name", name), Boolean.class)); }
    Number number(String sql, Filters f) { Number n = db.queryForObject(sql, params(f), Number.class); return n == null ? 0 : n; }
    /** Like number() but keeps SQL NULL (no data) instead of turning it into zero. */
    Number nullable(String sql, Filters f) { return db.queryForObject(sql, params(f), Number.class); }
    static Double percent(Number part, Number whole) { return whole == null || whole.doubleValue() <= 0 ? null : Math.round(1000.0 * part.doubleValue() / whole.doubleValue()) / 10.0; }
    static Double round1(Number n) { return n == null ? null : Math.round(n.doubleValue() * 10.0) / 10.0; }

    /** Builder for one KPI card. format: number, percent, minutes, hours or money. better: high or low. */
    static final class Metric extends LinkedHashMap<String, Object> {
        Metric(String key, String label, Object value, String unit, String definition) { put("key", key); put("label", label); put("value", value); put("unit", unit); put("format", "number"); put("definition", definition); }
        Metric format(String format) { put("format", format); return this; }
        Metric target(double target, String better) { put("target", target); put("better", better); return this; }
        Metric better(String better) { put("better", better); return this; }
        Metric records(String kind) { put("records", kind); return this; }
    }
    static Map<String, Object> column(String key, String label, String format) { var c = new LinkedHashMap<String, Object>(); c.put("key", key); c.put("label", label); c.put("format", format); return c; }
    /** A typed panel: bars, columns (time series), donut or table. Rows always have label/value except tables, which declare columns. */
    static Map<String, Object> panel(String title, String type, String unit, String description, List<Map<String, Object>> rows, List<Map<String, Object>> columns) {
        var p = new LinkedHashMap<String, Object>();
        p.put("title", title); p.put("type", type); p.put("unit", unit); p.put("description", description); p.put("rows", rows);
        if (columns != null) p.put("columns", columns);
        return p;
    }
    static Map<String, Object> panel(String title, String type, String unit, String description, List<Map<String, Object>> rows) { return panel(title, type, unit, description, rows, null); }
    static List<Map<String, Object>> relabel(List<Map<String, Object>> rows, Map<String, String> labels) {
        return rows.stream().map(r -> { var m = new LinkedHashMap<String, Object>(r); m.put("label", labels.getOrDefault(String.valueOf(r.get("label")), String.valueOf(r.get("label")))); return (Map<String, Object>) m; }).toList();
    }
    static Map<String, Object> alert(String key, String label, Number count, String severity, String hint) {
        var a = new LinkedHashMap<String, Object>(); a.put("key", key); a.put("label", label); a.put("count", count); a.put("severity", severity); a.put("hint", hint); a.put("records", key); return a;
    }
    static Map<String, Object> section(String title, String description, List<Map<String, Object>> metrics, List<Map<String, Object>> panels, List<String> notes) {
        var s = new LinkedHashMap<String, Object>(); s.put("title", title); s.put("description", description); s.put("metrics", metrics); s.put("panels", panels); s.put("notes", notes); return s;
    }

    // ---------------------------------------------------------------- record listings
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<String, Object> records(Filters f, String kind, int page) {
        if (page < 0 || page > 100000) throw new ApiSupport.Failure(400, "Pagina invalida");
        String select;
        switch (kind) {
            case "products", "low-stock", "empty", "unlocated" -> {
                select = "SELECT p.code AS codigo,p.name AS producto,p.category AS categoria,p.stock AS existencia,p.min_stock AS minimo,p.unit AS unidad,p.location AS espacio FROM inventario.product p WHERE " + PRODUCT_SCOPE + " AND p.active";
                if (kind.equals("low-stock")) select += " AND p.stock<=p.min_stock";
                if (kind.equals("empty")) select += " AND p.stock=0";
                if (kind.equals("unlocated")) select += UNLOCATED;
            }
            case "remnants", "unreserved", "old-remnants" -> {
                select = "SELECT p.code AS codigo,p.name AS producto,x.location AS espacio,x.length_m AS largo_m,x.width_cm AS ancho_cm,x.height_cm AS alto_cm,(x.created_at AT TIME ZONE 'America/Guayaquil')::date AS registrado" + REM + " AND x.state='DISPONIBLE'";
                if (kind.equals("unreserved")) select += " AND NOT EXISTS(SELECT 1 FROM inventario.stock_reservation sr WHERE sr.piece_id=x.id AND sr.state='ACTIVA')";
                if (kind.equals("old-remnants")) select += " AND x.created_at<CURRENT_TIMESTAMP-interval '90 days'";
            }
            case "active-orders", "expiring", "expired", "unassigned", "pickup-overdue" -> {
                select = "SELECT o.number AS numero,o.client_name AS cliente,o.state AS estado,o.delivery_mode AS modalidad,o.expires_at AS vencimiento,o.pickup_at AS retiro FROM pedidos.sale_order o WHERE " + ORDERS;
                select += switch (kind) {
                    case "expired" -> " AND o.created_at>=:from AND o.created_at<:until AND o.state='VENCIDO'";
                    case "expiring" -> EXPIRING;
                    case "unassigned" -> UNASSIGNED;
                    case "pickup-overdue" -> PICKUP_OVERDUE;
                    default -> " AND " + ACTIVE_ORDER;
                };
            }
            case "active-routes", "return-pending" -> {
                select = "SELECT r.codigo_ruta AS ruta,c.nombre AS chofer,r.estado AS estado,r.fecha_inicio AS inicio FROM logistica.rutas r LEFT JOIN logistica.choferes c ON c.id=r.chofer_id WHERE " + ROUTES;
                select += kind.equals("return-pending") ? " AND r.return_pending" : " AND (r.estado='EN_CURSO' OR r.return_pending)";
            }
            case "gps-alerts" -> select = "SELECT r.codigo_ruta AS ruta,c.nombre AS chofer,d.estado AS estado,d.fecha_asignacion AS asignada FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id LEFT JOIN logistica.choferes c ON c.id=d.chofer_id WHERE d.fecha_asignacion>=:localFrom AND d.fecha_asignacion<:localUntil AND " + ROUTES + " AND d.alerta_desviacion IS TRUE";
            case "adjustments-pending" -> {
                if (!table("ajustes.request")) throw new ApiSupport.Failure(400, "Indicador sin listado disponible");
                select = "SELECT a.product_code AS codigo,a.product_name AS producto,a.kind AS tipo,a.requester_name AS solicitante,a.created_at AS solicitado FROM ajustes.request a WHERE a.state='PENDIENTE'";
            }
            case "purchases-pending" -> {
                if (!table("compras.purchase")) throw new ApiSupport.Failure(400, "Indicador sin listado disponible");
                select = "SELECT c.number AS numero,c.supplier_name AS proveedor,c.state AS estado,c.created_at AS registrada FROM compras.purchase c WHERE c.state IN ('PENDIENTE','PARCIAL') AND (:supplier='' OR c.supplier_name=:supplier)";
            }
            default -> throw new ApiSupport.Failure(400, "Indicador sin listado disponible");
        }
        long total = db.queryForObject("SELECT count(*) FROM (" + select + ") t", params(f), Long.class);
        return Map.of("items", db.queryForList(select + " ORDER BY 1,2 LIMIT 25 OFFSET :offset", params(f).addValue("offset", (long) page * 25)), "total", total, "page", page, "size", 25);
    }

    // ---------------------------------------------------------------- dashboards
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<String, Object> load(Filters f) {
        // Shared figures, computed once.
        Number active = number("SELECT count(*)" + PS + " AND p.active", f);
        Number low = number("SELECT count(*)" + PS + " AND p.active AND p.stock<=p.min_stock", f);
        Number empty = number("SELECT count(*)" + PS + " AND p.active AND p.stock=0", f);
        Number unlocated = number("SELECT count(*)" + PS + UNLOCATED, f);
        Number remnants = number("SELECT count(*)" + REM + " AND x.state='DISPONIBLE'", f);
        Number oldRemnants = number("SELECT count(*)" + REM + " AND x.state='DISPONIBLE' AND x.created_at<CURRENT_TIMESTAMP-interval '90 days'", f);
        Number activeOrders = number("SELECT count(*) FROM pedidos.sale_order o WHERE " + ORDERS + " AND " + ACTIVE_ORDER, f);
        Number expiring = number("SELECT count(*) FROM pedidos.sale_order o WHERE " + ORDERS + EXPIRING, f);
        Number expired = number("SELECT count(*) FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state='VENCIDO'", f);
        Number unassigned = number("SELECT count(*) FROM pedidos.sale_order o WHERE " + ORDERS + UNASSIGNED, f);
        Number pickupOverdue = number("SELECT count(*) FROM pedidos.sale_order o WHERE " + ORDERS + PICKUP_OVERDUE, f);
        Number delivered = number("SELECT count(*)" + DISPATCH + " AND d.estado='ENTREGADO'", f);
        Number cancelledStops = number("SELECT count(*)" + DISPATCH + " AND d.estado='CANCELADA'", f);
        Double deliverySuccess = percent(delivered, delivered.longValue() + cancelledStops.longValue());
        Number activeRoutes = number("SELECT count(*) FROM logistica.rutas r WHERE " + ROUTES + " AND (r.estado='EN_CURSO' OR r.return_pending)", f);
        Number returnPending = number("SELECT count(*) FROM logistica.rutas r WHERE r.return_pending AND " + ROUTES, f);
        Number gpsAlerts = number("SELECT count(*)" + DISPATCH + " AND d.alerta_desviacion IS TRUE", f);
        Number totalCuts = number("SELECT count(*)" + CUTS, f);
        Number cutsFromRemnants = number("SELECT count(*)" + CUTS + " AND " + PARTIAL, f);
        Map<String, Object> closed = db.queryForMap("SELECT count(*) FILTER (WHERE o.state='ENTREGADO') AS delivered,count(*) FILTER (WHERE o.state IN ('ENTREGADO','CANCELADO','VENCIDO')) AS closed,count(*) AS created FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state<>'BORRADOR'", params(f));
        Double completion = percent((Number) closed.get("delivered"), (Number) closed.get("closed"));
        boolean adjustmentsSource = table("ajustes.request"), purchasesSource = table("compras.purchase") && table("proveedores.supplier");
        Number adjustmentsPending = adjustmentsSource ? number("SELECT count(*) FROM ajustes.request a WHERE a.state='PENDIENTE'", f) : null;
        Number purchasesPending = purchasesSource ? number("SELECT count(*) FROM compras.purchase c WHERE c.state IN ('PENDIENTE','PARCIAL') AND (:supplier='' OR c.supplier_name=:supplier)", f) : null;

        var all = new LinkedHashMap<String, Object>();

        // ---------------- Resumen
        var alerts = new ArrayList<Map<String, Object>>();
        alerts.add(alert("empty", "Productos agotados", empty, "critical", "Reponer o desactivar del catalogo."));
        alerts.add(alert("low-stock", "Productos con stock bajo", low, "warning", "Planificar compra antes de agotarse."));
        alerts.add(alert("expiring", "Reservas que vencen en 24 h", expiring, "warning", "Contactar al cliente o completar el pedido."));
        alerts.add(alert("pickup-overdue", "Retiros en local atrasados", pickupOverdue, "warning", "El cliente no vino en la fecha acordada."));
        alerts.add(alert("unassigned", "Pedidos listos sin ruta", unassigned, "warning", "Asignar a una ruta de entrega."));
        alerts.add(alert("return-pending", "Rutas sin regresar a bodega", returnPending, "warning", "Confirmar el retorno del vehiculo y material."));
        alerts.add(alert("gps-alerts", "Desviaciones GPS en el periodo", gpsAlerts, "info", "Revisar con el chofer la ruta tomada."));
        alerts.add(alert("expired", "Pedidos vencidos en el periodo", expired, "info", "Reservas liberadas por falta de retiro o pago."));
        alerts.add(alert("old-remnants", "Retazos con mas de 90 dias", oldRemnants, "info", "Priorizar su uso en los proximos cortes."));
        if (adjustmentsPending != null) alerts.add(alert("adjustments-pending", "Ajustes de inventario por aprobar", adjustmentsPending, "warning", "Aprobar o rechazar en el modulo Ajustes."));
        if (purchasesPending != null) alerts.add(alert("purchases-pending", "Compras por recibir", purchasesPending, "info", "Material pedido al proveedor aun no ingresado."));
        var metrics = new ArrayList<Map<String, Object>>();
        metrics.add(new Metric("active-orders", "Pedidos activos", activeOrders, "pedidos", "Pedidos confirmados que aun no se entregan, cancelan ni vencen. Es una foto del momento, no depende del periodo.").records("active-orders"));
        metrics.add(new Metric("completion", "Pedidos completados", completion, "%", "De los pedidos creados en el periodo que ya se cerraron, porcentaje que termino entregado (el resto se cancelo o vencio).").format("percent").target(95, "high"));
        metrics.add(new Metric("delivery-success", "Entregas exitosas", deliverySuccess, "%", "Paradas entregadas / paradas cerradas (entregadas o canceladas) asignadas en el periodo.").format("percent").target(95, "high"));
        metrics.add(new Metric("low-stock", "Stock bajo", low, "productos", "Productos activos con existencia menor o igual al minimo configurado; incluye agotados.").better("low").records("low-stock"));
        metrics.add(new Metric("remnants", "Retazos disponibles", remnants, "piezas", "Piezas de vidrio y aluminio menores al formato completo, listas para reutilizar.").records("remnants"));
        metrics.add(new Metric("reuse", "Cortes desde retazos", percent(cutsFromRemnants, totalCuts), "%", "Cortes del periodo hechos sobre un retazo en lugar de una pieza completa. Mientras mas alto, menos desperdicio.").format("percent").target(60, "high"));
        var panels = new ArrayList<Map<String, Object>>();
        panels.add(panel("Pedidos creados por dia", "columns", "pedidos", "Tendencia de la demanda en el periodo.", rows("SELECT (o.created_at AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state<>'BORRADOR' GROUP BY 1 ORDER BY 1", f)));
        panels.add(panel("Pedidos activos por etapa", "bars", "pedidos", "Donde se encuentran hoy los pedidos en curso.", rows("SELECT st.label,count(o.id) AS value FROM " + ORDER_STAGES + " LEFT JOIN pedidos.sale_order o ON o.state=st.code AND " + ORDERS + " GROUP BY st.label,st.ord ORDER BY st.ord", f)));
        var resumen = section("Resumen", "Lo mas importante del negocio en una sola vista.", metrics, panels, List.of(
            "Las tarjetas de pedidos activos, stock y retazos muestran la situacion actual; los porcentajes y graficos usan el periodo seleccionado.",
            "Las metas (95 %, 60 %) son referencias de la propuesta inicial; se pueden ajustar cuando haya historico real."));
        resumen.put("alerts", alerts);
        all.put("resumen", resumen);

        // ---------------- Inventario y retazos
        metrics = new ArrayList<>(); panels = new ArrayList<>();
        metrics.add(new Metric("products", "Productos activos", active, "productos", "Referencias activas del catalogo dentro de los filtros.").records("products"));
        metrics.add(new Metric("low-stock", "Stock bajo", low, "productos", "Existencia menor o igual al minimo; incluye agotados.").better("low").records("low-stock"));
        metrics.add(new Metric("empty", "Agotados", empty, "productos", "Productos activos con existencia cero.").better("low").records("empty"));
        metrics.add(new Metric("unlocated", "Sin ubicacion en bodega", unlocated, "productos", "Productos con alguna cantidad o pieza sin espacio asignado. La meta es cero.").target(0, "low").records("unlocated"));
        metrics.add(new Metric("remnants", "Retazos disponibles", remnants, "piezas", "Piezas menores al formato completo en estado disponible, incluidas las reservadas.").records("remnants"));
        metrics.add(new Metric("old-remnants", "Retazos de mas de 90 dias", oldRemnants, "piezas", "Retazos registrados hace mas de 90 dias que siguen sin usarse.").better("low").records("old-remnants"));
        for (String material : List.of("VIDRIO", "ALUMINIO")) {
            String name = material.equals("VIDRIO") ? "vidrio" : "aluminio";
            Map<String, Object> m = db.queryForMap("SELECT coalesce(sum((op.result->'detail'->>'usedMeasure')::numeric),0) AS used,coalesce(sum((op.result->'detail'->>'usedMeasure')::numeric) FILTER (WHERE " + PARTIAL + "),0) AS reused,coalesce(sum((op.result->'detail'->>'wasteMeasure')::numeric),0) AS waste" + CUTS + " AND f.kind='" + material + "'", params(f));
            Number used = (Number) m.get("used"), reused = (Number) m.get("reused"), waste = (Number) m.get("waste");
            metrics.add(new Metric("reuse-" + name, "Aprovechamiento de " + name, percent(reused, used), "%", "Material de " + name + " usado desde retazos / total de " + name + " usado en cortes del periodo.").format("percent").target(60, "high"));
            metrics.add(new Metric("waste-" + name, "Merma de " + name, percent(waste, used.doubleValue() + waste.doubleValue()), "%", "Desperdicio / (material usado + desperdicio) en cortes de " + name + " del periodo. Los sobrantes reutilizables no cuentan como merma.").format("percent").target(5, "low"));
        }
        panels.add(panel("Productos por reponer", "table", "", "Los mas urgentes primero (mayor diferencia con el minimo).",
            rows("SELECT p.code||' - '||p.name AS producto,p.stock AS existencia,p.min_stock AS minimo,p.unit AS unidad" + PS + " AND p.active AND p.stock<=p.min_stock ORDER BY (p.stock-p.min_stock),p.name LIMIT 15", f),
            List.of(column("producto", "Producto", "text"), column("existencia", "Existencia", "number"), column("minimo", "Minimo", "number"), column("unidad", "Unidad", "unit"))));
        panels.add(panel("Material fisico disponible", "table", "", "Piezas completas y retazos de vidrio y aluminio, con su magnitud real.",
            rows("SELECT CASE WHEN f.kind='VIDRIO' THEN 'Vidrio' ELSE 'Aluminio' END AS material,count(*) FILTER (WHERE NOT (" + PARTIAL + ")) AS completas,count(*) FILTER (WHERE " + PARTIAL + ") AS retazos,round(sum(CASE WHEN f.kind='VIDRIO' THEN x.width_cm*x.height_cm/10000 ELSE x.length_m END)::numeric,2) AS cantidad,CASE WHEN f.kind='VIDRIO' THEN 'm2' ELSE 'm' END AS unidad FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id JOIN inventario.product p ON p.id=x.product_id WHERE x.state='DISPONIBLE' AND " + PRODUCT + " AND (:space='' OR x.location=:space) GROUP BY f.kind ORDER BY 1", f),
            List.of(column("material", "Material", "text"), column("completas", "Piezas completas", "number"), column("retazos", "Retazos", "number"), column("cantidad", "Total", "number"), column("unidad", "Unidad", "unit"))));
        panels.add(panel("Antiguedad de retazos disponibles", "bars", "piezas", "Retazos viejos ocupan espacio: conviene usarlos primero.", rows("SELECT " + AGE_BUCKET + " AS label,count(*) AS value" + REM + " AND x.state='DISPONIBLE' GROUP BY 1 ORDER BY 1", f)));
        panels.add(panel("Productos con mas retazos", "bars", "piezas", "Donde hay mas material reutilizable acumulado.", rows("SELECT p.code||' - '||p.name AS label,count(*) AS value" + REM + " AND x.state='DISPONIBLE' GROUP BY p.code,p.name ORDER BY value DESC,p.code LIMIT 10", f)));
        panels.add(panel("Sin salidas en el periodo", "table", "", "Productos con existencia que no tuvieron ninguna salida: posible capital inmovilizado.",
            rows("SELECT p.code||' - '||p.name AS producto,p.stock AS existencia,p.unit AS unidad" + PS + " AND p.active AND p.stock>0 AND NOT EXISTS(SELECT 1 FROM inventario.movement m WHERE m.product_id=p.id AND m.delta<0 AND m.occurred_at>=:from AND m.occurred_at<:until) ORDER BY p.stock DESC,p.name LIMIT 15", f),
            List.of(column("producto", "Producto", "text"), column("existencia", "Existencia", "number"), column("unidad", "Unidad", "unit"))));
        all.put("inventario", section("Inventario y retazos", "Que reponer, que reutilizar y que material esta quieto.", metrics, panels, List.of(
            "No se suman unidades, metros y metros cuadrados entre si. Las planchas y perfiles se miden por su formato completo.",
            "Aprovechamiento y merma solo consideran cortes registrados en el sistema desde su implementacion.")));

        // ---------------- Pedidos y clientes
        metrics = new ArrayList<>(); panels = new ArrayList<>();
        Number orderValue = number("SELECT coalesce(sum(o.total),0) FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO')", f);
        Number cycleMinutes = nullable("SELECT avg(extract(epoch FROM (o.updated_at-o.confirmed_at))/60) FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state='ENTREGADO' AND o.confirmed_at IS NOT NULL AND o.updated_at>=o.confirmed_at", f);
        metrics.add(new Metric("orders", "Pedidos del periodo", (Number) closed.get("created"), "pedidos", "Pedidos creados en el periodo (sin borradores)."));
        metrics.add(new Metric("order-value", "Valor de pedidos", orderValue, "USD", "Suma del total de los pedidos del periodo, sin cancelados ni vencidos. No equivale a facturacion cobrada.").format("money"));
        metrics.add(new Metric("completion", "Pedidos completados", completion, "%", "De los pedidos del periodo ya cerrados, porcentaje entregado.").format("percent").target(95, "high"));
        metrics.add(new Metric("cycle", "Tiempo de atencion", cycleMinutes == null ? null : round1(cycleMinutes.doubleValue() / 60), "horas", "Promedio desde la confirmacion del pedido hasta su entrega completa.").format("hours").better("low"));
        metrics.add(new Metric("active-orders", "Pedidos activos", activeOrders, "pedidos", "Pedidos en curso en este momento.").records("active-orders"));
        metrics.add(new Metric("expiring", "Vencen en 24 h", expiring, "pedidos", "Reservas que vencen en las proximas 24 horas.").better("low").records("expiring"));
        metrics.add(new Metric("new-clients", "Clientes nuevos", number("SELECT count(*) FROM pedidos.client c WHERE c.created_at>=:from AND c.created_at<:until AND (:client='' OR position(:client IN lower(c.name))>0)", f), "clientes", "Clientes registrados durante el periodo."));
        metrics.add(new Metric("returning", "Clientes recurrentes", number("SELECT count(*) FROM (SELECT o.client_id FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.client_id IS NOT NULL AND o.state<>'BORRADOR' GROUP BY o.client_id HAVING count(*)>1) t", f), "clientes", "Clientes con mas de un pedido en el periodo."));
        panels.add(panel("Resultado de los pedidos del periodo", "donut", "pedidos", "Como terminaron (o en que van) los pedidos creados en el periodo.",
            rows("SELECT label,count(*) AS value FROM (SELECT CASE o.state WHEN 'ENTREGADO' THEN 'Entregados' WHEN 'CANCELADO' THEN 'Cancelados' WHEN 'VENCIDO' THEN 'Vencidos' ELSE 'En proceso' END AS label,CASE o.state WHEN 'ENTREGADO' THEN 1 WHEN 'CANCELADO' THEN 3 WHEN 'VENCIDO' THEN 4 ELSE 2 END AS ord FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state<>'BORRADOR') t GROUP BY label,ord ORDER BY ord", f)));
        panels.add(panel("Pedidos activos por etapa", "bars", "pedidos", "Cuellos de botella del flujo actual.", rows("SELECT st.label,count(o.id) AS value FROM " + ORDER_STAGES + " LEFT JOIN pedidos.sale_order o ON o.state=st.code AND " + ORDERS + " GROUP BY st.label,st.ord ORDER BY st.ord", f)));
        panels.add(panel("Mejores clientes", "table", "", "Clientes con mas pedidos en el periodo.",
            rows("SELECT o.client_name AS cliente,count(*) AS pedidos,count(*) FILTER (WHERE o.state='ENTREGADO') AS entregados,coalesce(sum(o.total) FILTER (WHERE o.state NOT IN ('CANCELADO','VENCIDO')),0) AS monto,max((o.created_at AT TIME ZONE 'America/Guayaquil')::date)::text AS ultimo FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state<>'BORRADOR' GROUP BY o.client_name ORDER BY pedidos DESC,monto DESC,cliente LIMIT 10", f),
            List.of(column("cliente", "Cliente", "text"), column("pedidos", "Pedidos", "number"), column("entregados", "Entregados", "number"), column("monto", "Monto", "money"), column("ultimo", "Ultimo pedido", "date"))));
        panels.add(panel("Productos mas pedidos", "table", "", "Que materiales mueve mas la demanda.",
            rows("SELECT ol.product_code||' - '||ol.product_name AS producto,count(DISTINCT o.id) AS pedidos,sum(ol.quantity) AS cantidad,p.unit AS unidad FROM pedidos.order_line ol JOIN pedidos.sale_order o ON o.id=ol.order_id JOIN inventario.product p ON p.id=ol.product_id WHERE " + ORDER_PERIOD + " AND " + PRODUCT_SCOPE + " AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO') GROUP BY ol.product_code,ol.product_name,p.unit ORDER BY pedidos DESC,cantidad DESC,producto LIMIT 10", f),
            List.of(column("producto", "Producto", "text"), column("pedidos", "Pedidos", "number"), column("cantidad", "Cantidad", "number"), column("unidad", "Unidad", "unit"))));
        panels.add(panel("Retiro en local o entrega a domicilio", "donut", "pedidos", "Ayuda a dimensionar la flota y el personal de despacho.",
            rows("SELECT CASE o.delivery_mode WHEN 'RETIRO' THEN 'Retiro en local' ELSE 'Entrega a domicilio' END AS label,count(*) AS value FROM pedidos.sale_order o WHERE " + ORDER_PERIOD + " AND o.state<>'BORRADOR' GROUP BY o.delivery_mode ORDER BY 1", f)));
        panels.add(panel("Motivos de cancelacion", "bars", "pedidos", "Por que se pierden pedidos.",
            rows("SELECT coalesce(nullif(trim(e.reason),''),'Sin motivo') AS label,count(*) AS value FROM pedidos.order_event e JOIN pedidos.sale_order o ON o.id=e.order_id WHERE e.action IN ('CANCEL','CANCELADO') AND e.created_at>=:from AND e.created_at<:until AND " + ORDERS + " GROUP BY 1 ORDER BY value DESC,label LIMIT 8", f)));
        all.put("pedidos", section("Pedidos y clientes", "Demanda, cumplimiento y quienes son los mejores clientes.", metrics, panels, List.of(
            "Los historicos se agrupan por fecha de creacion en hora de Ecuador.",
            "El valor de pedidos es lo registrado en el sistema, no la facturacion cobrada.")));

        // ---------------- Logistica y choferes
        metrics = new ArrayList<>(); panels = new ArrayList<>();
        Number stopMinutes = nullable("SELECT avg(t.minutes) FROM (SELECT " + STOP_MINUTES + " AS minutes" + DISPATCH + ") t WHERE t.minutes>=0", f);
        Number evidence = number("SELECT count(*)" + DISPATCH + " AND d.estado='ENTREGADO' AND " + EVIDENCE, f);
        metrics.add(new Metric("deliveries", "Entregas realizadas", delivered, "entregas", "Paradas entregadas entre las asignadas en el periodo."));
        metrics.add(new Metric("delivery-success", "Entregas exitosas", deliverySuccess, "%", "Entregadas / (entregadas + canceladas) en el periodo.").format("percent").target(95, "high"));
        metrics.add(new Metric("stop-minutes", "Tiempo por entrega", round1(stopMinutes), "min", "Promedio de minutos entre una entrega y la anterior de la misma ruta (la primera se mide desde el inicio de la ruta). Incluye manejo y atencion al cliente.").format("minutes").better("low"));
        metrics.add(new Metric("evidence", "Entregas con evidencia", percent(evidence, delivered), "%", "Entregas con foto y firma registradas / entregas realizadas.").format("percent").target(100, "high"));
        metrics.add(new Metric("active-routes", "Rutas en curso", activeRoutes, "rutas", "Rutas en camino o con retorno a bodega pendiente.").records("active-routes"));
        metrics.add(new Metric("gps-alerts", "Desviaciones GPS", gpsAlerts, "paradas", "Paradas del periodo donde el GPS detecto que el chofer se alejo mas de 150 m de la ruta.").better("low").records("gps-alerts"));
        metrics.add(new Metric("vehicles", "Vehiculos disponibles", table("flota.vehicle") ? number("SELECT count(*) FROM flota.vehicle v WHERE active AND state='DISPONIBLE' AND NOT EXISTS(SELECT 1 FROM flota.assignment a WHERE a.vehicle_id=v.id AND a.released_at IS NULL)", f) : null, "vehiculos", "Vehiculos activos, sin mantenimiento y sin asignar en este momento."));
        metrics.add(new Metric("unassigned", "Pedidos listos sin ruta", unassigned, "pedidos", "Pedidos a domicilio con material preparado que aun no se despacha.").better("low").records("unassigned"));
        panels.add(panel("Desempeno por chofer", "table", "", "Entregas, tiempos y calidad de cada chofer en el periodo.",
            rows("SELECT c.nombre AS chofer,count(*) FILTER (WHERE t.estado='ENTREGADO') AS entregas,count(*) FILTER (WHERE t.estado='CANCELADA') AS canceladas,round(avg(t.minutes) FILTER (WHERE t.minutes>=0)::numeric,1) AS minutos,count(*) FILTER (WHERE t.alerta IS TRUE) AS alertas,round(100.0*count(*) FILTER (WHERE t.estado='ENTREGADO' AND t.evidencia)/nullif(count(*) FILTER (WHERE t.estado='ENTREGADO'),0),0) AS evidencia FROM (SELECT d.chofer_id,d.estado,d.alerta_desviacion AS alerta," + EVIDENCE + " AS evidencia," + STOP_MINUTES + " AS minutes" + DISPATCH + ") t JOIN logistica.choferes c ON c.id=t.chofer_id GROUP BY c.id,c.nombre ORDER BY entregas DESC,c.nombre LIMIT 50", f),
            List.of(column("chofer", "Chofer", "text"), column("entregas", "Entregas", "number"), column("canceladas", "Canceladas", "number"), column("minutos", "Min. por entrega", "number"), column("alertas", "Alertas GPS", "number"), column("evidencia", "Evidencia %", "percent"))));
        panels.add(panel("Entregas por dia", "columns", "entregas", "Carga diaria de trabajo de reparto.", rows("SELECT (d.fecha_entrega AT TIME ZONE :logZone AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value" + DISPATCH + " AND d.estado='ENTREGADO' AND d.fecha_entrega IS NOT NULL GROUP BY 1 ORDER BY 1", f)));
        panels.add(panel("Rutas del periodo por estado", "donut", "rutas", "Rutas creadas en el periodo segun su estado actual.", relabel(rows("SELECT r.estado AS label,count(*) AS value FROM logistica.rutas r WHERE r.fecha_creacion>=:localFrom AND r.fecha_creacion<:localUntil AND " + ROUTES + " GROUP BY r.estado ORDER BY 1", f), ROUTE_STATES)));
        all.put("logistica", section("Logistica y choferes", "Como rinde el reparto y cada chofer.", metrics, panels, List.of(
            "El tiempo por entrega incluye manejo, espera y atencion; no es solo tiempo de conduccion.",
            "Una parada cancelada se cuenta como no exitosa; el sistema no distingue aun el motivo del fallo.")));

        // ---------------- Proveedores y compras
        metrics = new ArrayList<>(); panels = new ArrayList<>();
        if (purchasesSource) {
            String purchaseScope = " FROM compras.purchase c WHERE c.created_at>=:from AND c.created_at<:until AND (:supplier='' OR c.supplier_name=:supplier) AND (:category='' AND :q='' AND :space='' OR EXISTS(SELECT 1 FROM compras.line cl JOIN inventario.product p ON p.id=cl.product_id WHERE cl.purchase_id=c.id AND " + PRODUCT_SCOPE.replace("AND (:supplier='' OR p.supplier=:supplier)", "") + "))";
            String lineScope = " FROM compras.line cl JOIN compras.purchase c ON c.id=cl.purchase_id WHERE c.created_at>=:from AND c.created_at<:until AND (:supplier='' OR c.supplier_name=:supplier)";
            Number purchases = number("SELECT count(*)" + purchaseScope, f);
            Number received = number("SELECT count(*)" + purchaseScope + " AND c.state='RECIBIDA'", f);
            metrics.add(new Metric("suppliers", "Proveedores activos", number("SELECT count(*) FROM proveedores.supplier s WHERE s.active AND (:supplier='' OR s.name=:supplier)", f), "proveedores", "Proveedores activos registrados."));
            metrics.add(new Metric("purchases", "Compras del periodo", purchases, "compras", "Compras registradas en el periodo."));
            metrics.add(new Metric("purchase-amount", "Monto comprado", number("SELECT coalesce(sum(cl.quantity*cl.unit_cost),0)" + lineScope, f), "USD", "Cantidad x costo unitario de las compras del periodo. Lineas sin costo no suman.").format("money"));
            metrics.add(new Metric("purchases-received", "Compras recibidas", percent(received, purchases), "%", "Compras del periodo recibidas por completo en bodega.").format("percent").target(100, "high"));
            metrics.add(new Metric("purchases-pending", "Por recibir", purchasesPending, "compras", "Compras pendientes o recibidas en parte (todas las fechas).").better("low").records("purchases-pending"));
            panels.add(panel("Compras por proveedor", "table", "", "Con quien se compra mas y que tan completo llega el material.",
                rows("SELECT c.supplier_name AS proveedor,count(DISTINCT c.id) AS compras,coalesce(sum(cl.quantity),0) AS unidades,coalesce(sum(cl.quantity*cl.unit_cost),0) AS monto,round(100.0*coalesce(sum(cl.received),0)/nullif(sum(cl.quantity),0),0) AS recibido FROM compras.purchase c LEFT JOIN compras.line cl ON cl.purchase_id=c.id WHERE c.created_at>=:from AND c.created_at<:until AND (:supplier='' OR c.supplier_name=:supplier) GROUP BY c.supplier_name ORDER BY monto DESC,compras DESC,proveedor LIMIT 15", f),
                List.of(column("proveedor", "Proveedor", "text"), column("compras", "Compras", "number"), column("unidades", "Unidades", "number"), column("monto", "Monto", "money"), column("recibido", "Recibido %", "percent"))));
            panels.add(panel("Productos mas comprados", "table", "", "Materiales que mas se reponen.",
                rows("SELECT cl.product_code||' - '||cl.product_name AS producto,sum(cl.quantity) AS unidades,count(DISTINCT c.supplier_id) AS proveedores,round(avg(cl.unit_cost),2) AS costo" + lineScope + " GROUP BY cl.product_code,cl.product_name ORDER BY unidades DESC,producto LIMIT 10", f),
                List.of(column("producto", "Producto", "text"), column("unidades", "Unidades", "number"), column("proveedores", "Proveedores", "number"), column("costo", "Costo prom.", "money"))));
            panels.add(panel("Estado de recepcion", "donut", "compras", "Compras del periodo segun lo recibido en bodega.", relabel(rows("SELECT c.state AS label,count(*) AS value" + purchaseScope + " GROUP BY c.state ORDER BY 1", f), PURCHASE_STATES)));
            all.put("proveedores", section("Proveedores y compras", "A quien se compra, cuanto y si llega completo.", metrics, panels, List.of(
                "Los costos son los registrados en cada compra; no se calcula ahorro estimado.")));
        } else {
            metrics.add(new Metric("suppliers", "Proveedores referenciados", number("SELECT count(DISTINCT p.supplier)" + PS + " AND trim(p.supplier)<>''", f), "proveedores", "Nombres de proveedor usados en el catalogo."));
            metrics.add(new Metric("purchases", "Compras registradas", null, "compras", "El modulo de compras no esta disponible en esta base."));
            panels.add(panel("Productos por proveedor", "bars", "productos", "Referencias del catalogo por proveedor.", rows("SELECT p.supplier AS label,count(*) AS value" + PS + " AND trim(p.supplier)<>'' GROUP BY p.supplier ORDER BY value DESC,label LIMIT 15", f)));
            all.put("proveedores", section("Proveedores y compras", "A quien se compra, cuanto y si llega completo.", metrics, panels, List.of("Sin fuente de compras disponible; no se inventan datos.")));
        }

        String suppliers = purchasesSource ? "SELECT name AS label FROM proveedores.supplier WHERE active ORDER BY name" : "SELECT DISTINCT supplier AS label FROM inventario.product WHERE trim(supplier)<>'' ORDER BY 1";
        var result = new LinkedHashMap<String, Object>();
        result.put("generatedAt", Instant.now().toString());
        result.put("timezone", ECUADOR.toString());
        result.put("filters", Map.of("from", f.from.toString(), "to", f.to.toString(), "category", f.category, "q", f.q, "supplier", f.supplier, "space", f.space, "client", f.client, "driver", f.driver, "state", f.state));
        result.put("sections", all);
        result.put("categories", rows("SELECT DISTINCT category AS label FROM inventario.product ORDER BY 1", f));
        result.put("suppliers", rows(suppliers, f));
        result.put("spaces", rows("SELECT code AS label FROM ubicaciones.space WHERE active ORDER BY code", f));
        result.put("drivers", rows("SELECT id::text AS id,nombre AS label FROM logistica.choferes ORDER BY nombre", f));
        return result;
    }
}
