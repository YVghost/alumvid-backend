package com.alumvid.reportes;

import java.time.*;
import java.util.*;
import org.springframework.jdbc.core.namedparam.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.*;

/** Read-only business reporting over the existing shared database. No synthetic KPI values. */
@Service
class DashboardService {
    static final ZoneId ECUADOR=ZoneId.of("America/Guayaquil");
    record Filters(LocalDate from,LocalDate to,String category,String q,String supplier,String space,String client,String driver,String state) {
        Filters {
            LocalDate today=LocalDate.now(ECUADOR);
            from=from==null?today.withDayOfMonth(1):from;to=to==null?today:to;
            if(to.isBefore(from)||from.plusYears(2).isBefore(to))throw new ApiSupport.Failure(400,"El rango debe ser valido y no superar dos anos");
            category=clean(category);q=clean(q);supplier=clean(supplier);space=clean(space);client=clean(client);driver=clean(driver);state=clean(state);
        }
        private static String clean(String s){if(s==null)return "";if(s.length()>150)throw new ApiSupport.Failure(400,"Filtro demasiado largo");return s.trim();}
        MapSqlParameterSource params(){return new MapSqlParameterSource().addValue("from",from.atStartOfDay(ECUADOR).toOffsetDateTime()).addValue("until",to.plusDays(1).atStartOfDay(ECUADOR).toOffsetDateTime()).addValue("localFrom",from.atStartOfDay()).addValue("localUntil",to.plusDays(1).atStartOfDay()).addValue("category",category).addValue("q",q.toLowerCase(Locale.ROOT)).addValue("supplier",supplier).addValue("space",space).addValue("client",client.toLowerCase(Locale.ROOT)).addValue("driver",driver).addValue("state",state);
        }
    }
    private final NamedParameterJdbcTemplate db;
    private final ZoneId logisticsZone;
    DashboardService(org.springframework.jdbc.core.JdbcTemplate jdbc,@org.springframework.beans.factory.annotation.Value("${DASHBOARD_LOGISTICS_ZONE:}") String zone){db=new NamedParameterJdbcTemplate(jdbc);logisticsZone=zone.isBlank()?ZoneId.systemDefault():ZoneId.of(zone);}
    private MapSqlParameterSource params(Filters f){return f.params().addValue("localFrom",f.from.atStartOfDay(ECUADOR).withZoneSameInstant(logisticsZone).toLocalDateTime()).addValue("localUntil",f.to.plusDays(1).atStartOfDay(ECUADOR).withZoneSameInstant(logisticsZone).toLocalDateTime()).addValue("logZone",logisticsZone.getId());}
    static final String PRODUCT=" (:category='' OR p.category=:category) AND (:q='' OR position(:q IN lower(p.code||' '||p.name))>0) AND (:supplier='' OR p.supplier=:supplier) ";
    static final String PRODUCT_SCOPE=PRODUCT+" AND (:space='' OR p.location=:space OR EXISTS(SELECT 1 FROM retazos.piece x WHERE x.product_id=p.id AND x.location=:space) OR EXISTS(SELECT 1 FROM ubicaciones.placement pl JOIN ubicaciones.space sp ON sp.id=pl.space_id WHERE pl.product_id=p.id AND sp.code=:space AND pl.quantity>0)) ";
    static final String ORDERS=" (:client='' OR position(:client IN lower(o.client_name))>0) AND (:state='' OR o.state=:state) AND (:category='' AND :q='' AND :supplier='' AND :space='' OR EXISTS(SELECT 1 FROM pedidos.order_line ol JOIN inventario.product p ON p.id=ol.product_id WHERE ol.order_id=o.id AND "+PRODUCT_SCOPE+")) ";
    static final String ORDER_PERIOD=" o.created_at>=:from AND o.created_at<:until AND "+ORDERS;
    static final String ROUTES=" (:driver='' OR r.chofer_id::text=:driver) AND (:state='' OR r.estado=:state) AND (:client='' AND :category='' AND :q='' AND :supplier='' AND :space='' OR EXISTS(SELECT 1 FROM logistica.despachos d JOIN pedidos.commercial_shipment sh ON sh.dispatch_id=d.id JOIN pedidos.sale_order o ON o.id=sh.order_id WHERE d.ruta_id=r.id AND "+ORDERS.replace("(:state='' OR o.state=:state) AND ","")+")) ";
    static final String PARTIAL="coalesce(x.length_m,x.width_cm*x.height_cm)<coalesce(f.full_length_m,f.full_width_cm*f.full_height_cm)";
    List<Map<String,Object>> rows(String sql,Filters f){return db.queryForList(sql,params(f));}
    boolean table(String name){return Boolean.TRUE.equals(db.queryForObject("SELECT to_regclass(:name) IS NOT NULL",Map.of("name",name),Boolean.class));}
    Number number(String sql,Filters f){Number n=db.queryForObject(sql,params(f),Number.class);return n==null?0:n;}
    Map<String,Object> metric(String key,String label,Object value,String unit,String definition){var m=new LinkedHashMap<String,Object>();m.put("key",key);m.put("label",label);m.put("value",value);m.put("unit",unit);m.put("definition",definition);return m;}
    void add(List<Map<String,Object>> ms,String key,String label,Object value,String unit,String definition){ms.add(metric(key,label,value,unit,definition));}
    Map<String,Object> section(List<Map<String,Object>> metrics,Map<String,Object> charts,List<String> notes){return Map.of("metrics",metrics,"charts",charts,"notes",notes);}
    @Transactional(readOnly=true,isolation=Isolation.REPEATABLE_READ)
    public Map<String,Object> records(Filters f,String kind,int page){
        if(page<0||page>100000)throw new ApiSupport.Failure(400,"Pagina invalida");
        String select;
        if(Set.of("products","low-stock","empty","unlocated").contains(kind)){
            select="SELECT p.code AS codigo,p.name AS producto,p.category AS categoria,p.stock AS existencia,p.unit AS unidad,p.location AS espacio FROM inventario.product p WHERE "+PRODUCT_SCOPE+" AND p.active";
            if(kind.equals("low-stock"))select+=" AND p.stock<=p.min_stock";
            if(kind.equals("empty"))select+=" AND p.stock=0";
            if(kind.equals("unlocated"))select+=" AND p.stock>0 AND (CASE WHEN p.pieces_managed THEN EXISTS(SELECT 1 FROM retazos.piece x WHERE x.product_id=p.id AND x.state='DISPONIBLE' AND trim(x.location)='') OR EXISTS(SELECT 1 FROM retazos.material_format f WHERE f.product_id=p.id AND f.unallocated_measure>0) ELSE p.stock>(SELECT coalesce(sum(pl.quantity),0) FROM ubicaciones.placement pl WHERE pl.product_id=p.id) END)";
        }else if(kind.equals("remnants")||kind.equals("unreserved")){
            select="SELECT p.code AS codigo,p.name AS producto,x.location AS espacio,x.length_m AS largo_m,x.width_cm AS ancho_cm,x.height_cm AS alto_cm FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id JOIN inventario.product p ON p.id=x.product_id WHERE "+PRODUCT+" AND (:space='' OR x.location=:space) AND "+PARTIAL+" AND x.state='DISPONIBLE'";
            if(kind.equals("unreserved"))select+=" AND NOT EXISTS(SELECT 1 FROM inventario.stock_reservation sr WHERE sr.piece_id=x.id AND sr.state='ACTIVA')";
        }else if(kind.equals("active-orders")||kind.equals("expiring")||kind.equals("expired")){
            select="SELECT o.number AS numero,o.client_name AS cliente,o.state AS estado,o.delivery_mode AS modalidad,o.expires_at AS vencimiento FROM pedidos.sale_order o WHERE "+ORDERS;
            if(kind.equals("expired"))select+=" AND o.created_at>=:from AND o.created_at<:until AND o.state='VENCIDO'";
            else select+=" AND o.state NOT IN ('ENTREGADO','CANCELADO','VENCIDO','BORRADOR')";
            if(kind.equals("expiring"))select+=" AND o.expires_at>=CURRENT_TIMESTAMP AND o.expires_at<CURRENT_TIMESTAMP+interval '24 hours'";
        }else if(kind.equals("active-routes")){
            select="SELECT r.codigo_ruta AS ruta,r.estado AS estado,r.fecha_inicio AS inicio FROM logistica.rutas r WHERE "+ROUTES+" AND r.estado='EN_CURSO'";
        }else throw new ApiSupport.Failure(400,"Indicador sin listado disponible");
        long total=db.queryForObject("SELECT count(*) FROM ("+select+") t",params(f),Long.class);
        return Map.of("items",db.queryForList(select+" ORDER BY 1,2 LIMIT 25 OFFSET :offset",params(f).addValue("offset",(long)page*25)),"total",total,"page",page,"size",25);
    }
    @Transactional(readOnly=true,isolation=Isolation.REPEATABLE_READ)
    public Map<String,Object> load(Filters f){
        var all=new LinkedHashMap<String,Object>();var metrics=new ArrayList<Map<String,Object>>();var charts=new LinkedHashMap<String,Object>();
        String ps=" FROM inventario.product p WHERE "+PRODUCT_SCOPE;
        Number active=number("SELECT count(*)"+ps+" AND p.active",f),low=number("SELECT count(*)"+ps+" AND p.active AND p.stock<=p.min_stock",f),empty=number("SELECT count(*)"+ps+" AND p.active AND p.stock=0",f);
        Number activeOrders=number("SELECT count(*) FROM pedidos.sale_order o WHERE "+ORDERS+" AND o.state NOT IN ('ENTREGADO','CANCELADO','VENCIDO','BORRADOR')",f);
        String rem=" FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id JOIN inventario.product p ON p.id=x.product_id WHERE "+PRODUCT+" AND (:space='' OR x.location=:space) AND "+PARTIAL;
        Number remnants=number("SELECT count(*)"+rem+" AND x.state='DISPONIBLE'",f);
        Number routes=number("SELECT count(*) FROM logistica.rutas r WHERE "+ROUTES+" AND (r.estado='EN_CURSO' OR r.return_pending)",f);
        String dispatch=" FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id WHERE d.fecha_asignacion>=:localFrom AND d.fecha_asignacion<:localUntil AND "+ROUTES;
        Number delivered=number("SELECT count(*)"+dispatch+" AND d.estado='ENTREGADO'",f);
        add(metrics,"active-orders","Pedidos activos",activeOrders,"pedidos","Estado actual, excluye borradores y terminales; no depende de fecha de creacion.");
        add(metrics,"low-stock","Productos con stock bajo",low,"productos","Productos activos con saldo total menor o igual al minimo configurado; incluye agotados. Espacio selecciona referencias, no minimos por espacio.");
        add(metrics,"remnants","Retazos disponibles",remnants,"piezas","Piezas DISPONIBLE menores al formato completo, incluidas las reservadas; no confundir con disponibilidad para prometer.");
        add(metrics,"deliveries","Entregas exitosas",delivered,"paradas","Paradas ENTREGADO entre las asignadas durante el periodo.");
        add(metrics,"active-routes","Rutas activas",routes,"rutas","Estado actual EN_CURSO.");
        add(metrics,"adjustments","Solicitudes de ajuste pendientes",null,"solicitudes","Sin fuente: flujo de aprobacion pendiente de implementacion.");
        charts.put("Pedidos por dia",rows("SELECT (o.created_at AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" GROUP BY 1 ORDER BY 1",f));
        charts.put("Situacion de inventario",List.of(Map.of("label","Activos","value",active),Map.of("label","Stock bajo","value",low),Map.of("label","Agotados","value",empty)));
        all.put("general",section(metrics,charts,List.of("Existencias y estados activos son una fotografia actual. Graficos historicos usan el periodo seleccionado.","La carga inicial del Excel no acredita antiguedad real ni recepciones de compras. Ubicaciones y desglose fisico de esa carga son simulados.","Compras pendientes: sin fuente hasta implementar compras.")));
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        add(metrics,"products","Productos activos",active,"productos","Catalogo activo dentro del filtro.");add(metrics,"low-stock","Stock bajo",low,"productos","Stock <= minimo.");add(metrics,"empty","Agotados",empty,"productos","Stock actual igual a cero.");
        Number unlocated=number("SELECT count(*)"+ps+" AND p.stock>0 AND (CASE WHEN p.pieces_managed THEN EXISTS(SELECT 1 FROM retazos.piece x WHERE x.product_id=p.id AND x.state='DISPONIBLE' AND trim(x.location)='') OR EXISTS(SELECT 1 FROM retazos.material_format f WHERE f.product_id=p.id AND f.unallocated_measure>0) ELSE p.stock>(SELECT coalesce(sum(pl.quantity),0) FROM ubicaciones.placement pl WHERE pl.product_id=p.id) END)",f);
        add(metrics,"unlocated","Material sin ubicacion",unlocated,"productos","Productos con alguna cantidad o pieza sin espacio; una referencia puede tener varios espacios.");
        add(metrics,"reserved","Productos con reserva",number("SELECT count(DISTINCT p.id) FROM inventario.stock_reservation sr JOIN inventario.product p ON p.id=sr.product_id WHERE sr.state='ACTIVA' AND "+PRODUCT+" AND (:space='' OR EXISTS(SELECT 1 FROM retazos.piece rp WHERE rp.id=sr.piece_id AND rp.location=:space))",f),"productos","Referencias distintas con reserva ACTIVA. Con espacio se incluyen solo reservas de piezas ubicadas alli; reservas generales carecen de espacio verificable.");
        add(metrics,"prepared","Productos preparados",number("SELECT count(DISTINCT p.id) FROM pedidos.fulfillment_item fi JOIN inventario.product p ON p.id=fi.product_id WHERE fi.quantity-fi.delivered_quantity-fi.returned_quantity>0 AND "+PRODUCT+" AND (:space='' OR fi.location=:space)",f),"productos","Material preparado pendiente de entrega/devolucion, incluido el material en reparto.");
        add(metrics,"physical-pieces","Piezas fisicas disponibles",number("SELECT count(*) FROM retazos.piece x JOIN inventario.product p ON p.id=x.product_id WHERE x.state='DISPONIBLE' AND "+PRODUCT+" AND (:space='' OR x.location=:space)",f),"piezas","Planchas, perfiles y retazos registrados individualmente; excluye referencias sin desglose fisico.");
        add(metrics,"accuracy","Exactitud de inventario",null,"%","Requiere conteos fisicos comparables; no se deduce del stock del sistema.");
        String stock="CASE WHEN :space='' THEN p.stock WHEN p.pieces_managed THEN (SELECT coalesce(sum(coalesce(x.length_m,x.width_cm*x.height_cm)/coalesce(f.full_length_m,f.full_width_cm*f.full_height_cm)),0) FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id WHERE x.product_id=p.id AND x.state='DISPONIBLE' AND x.location=:space) ELSE (SELECT coalesce(sum(pl.quantity),0) FROM ubicaciones.placement pl JOIN ubicaciones.space sp ON sp.id=pl.space_id WHERE pl.product_id=p.id AND sp.code=:space) END";
        charts.put("Existencias por categoria y unidad",rows("SELECT p.category||' / '||p.unit AS label,sum("+stock+") AS value"+ps+" GROUP BY p.category,p.unit ORDER BY 1",f));
        charts.put("Movimientos del periodo (eventos)",rows("SELECT m.type||' / '||p.unit AS label,count(*) AS value FROM inventario.movement m JOIN inventario.product p ON p.id=m.product_id WHERE m.occurred_at>=:from AND m.occurred_at<:until AND "+PRODUCT_SCOPE+" GROUP BY m.type,p.unit ORDER BY 1",f));
        charts.put("Magnitudes fisicas disponibles",rows("SELECT CASE WHEN f.kind='VIDRIO' THEN 'Vidrio / m2' ELSE 'Aluminio / m' END AS label,sum(CASE WHEN f.kind='VIDRIO' THEN x.width_cm*x.height_cm/10000 ELSE x.length_m END) AS value FROM retazos.piece x JOIN retazos.material_format f ON f.product_id=x.product_id JOIN inventario.product p ON p.id=x.product_id WHERE x.state='DISPONIBLE' AND "+PRODUCT+" AND (:space='' OR x.location=:space) GROUP BY f.kind ORDER BY 1",f));
        charts.put("Sin salidas registradas en el periodo",rows("SELECT p.code||' - '||p.name AS label,p.stock AS value"+ps+" AND p.stock>0 AND NOT EXISTS(SELECT 1 FROM inventario.movement m WHERE m.product_id=p.id AND m.delta<0 AND m.occurred_at>=:from AND m.occurred_at<:until) ORDER BY p.name LIMIT 100",f));
        charts.put("Antiguedad registrada del catalogo",rows("SELECT CASE WHEN p.created_at>=CURRENT_TIMESTAMP-interval '30 days' THEN '0-30 dias' WHEN p.created_at>=CURRENT_TIMESTAMP-interval '60 days' THEN '31-60 dias' WHEN p.created_at>=CURRENT_TIMESTAMP-interval '90 days' THEN '61-90 dias' ELSE 'Mas de 90 dias' END AS label,count(*) AS value"+ps+" GROUP BY 1 ORDER BY 1",f));
        charts.put("Reservado por categoria y unidad",rows("SELECT p.category||' / '||p.unit AS label,sum(sr.quantity) AS value FROM inventario.stock_reservation sr JOIN inventario.product p ON p.id=sr.product_id WHERE sr.state='ACTIVA' AND "+PRODUCT+" AND (:space='' OR EXISTS(SELECT 1 FROM retazos.piece rp WHERE rp.id=sr.piece_id AND rp.location=:space)) GROUP BY p.category,p.unit ORDER BY 1",f));
        all.put("inventario",section(metrics,charts,List.of("No se suman unidades, metros y metros cuadrados. Las unidades de perfiles/planchas representan equivalentes de sus formatos.","Sin salidas registradas no demuestra baja rotacion anterior a la carga. Lista limitada a 100 referencias.","Variantes, conteos fisicos y recepciones de compras necesitan sus modulos; no se fabrican indicadores.")));
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        add(metrics,"remnants","Retazos disponibles",remnants,"piezas","Menores al formato de referencia, estado DISPONIBLE.");
        add(metrics,"generated","Retazos generados",number("SELECT count(*)"+rem+" AND x.parent_id IS NOT NULL AND x.created_at>=:from AND x.created_at<:until",f),"piezas","Sobrantes con pieza padre creados durante el periodo; excluye carga inicial.");
        add(metrics,"unreserved","Retazos sin reserva",number("SELECT count(*)"+rem+" AND x.state='DISPONIBLE' AND NOT EXISTS(SELECT 1 FROM inventario.stock_reservation sr WHERE sr.piece_id=x.id AND sr.state='ACTIVA')",f),"piezas","Piezas disponibles sin reserva activa.");
        String cuts=" FROM (SELECT product_id,created_at,result FROM retazos.operation WHERE action='CORTE' UNION ALL SELECT product_id,created_at,jsonb_build_object('detail',jsonb_build_object('sourcePieceId',source_piece_id,'usedMeasure',used_measure,'wasteMeasure',waste_measure)) FROM pedidos.material_cut) op JOIN inventario.product p ON p.id=op.product_id JOIN retazos.material_format f ON f.product_id=p.id JOIN retazos.piece x ON x.id::text=op.result->'detail'->>'sourcePieceId' WHERE op.created_at>=:from AND op.created_at<:until AND "+PRODUCT+" AND (:space='' OR x.location=:space)";
        Number reused=number("SELECT count(*)"+cuts+" AND "+PARTIAL,f);add(metrics,"reused","Cortes desde retazos",reused,"cortes","Operaciones CORTE registradas cuya pieza origen era menor al formato; no equivale a porcentaje de material.");
        for(String material:List.of("VIDRIO","ALUMINIO")){
            Number used=number("SELECT coalesce(sum((op.result->'detail'->>'usedMeasure')::numeric),0)"+cuts+" AND f.kind='"+material+"'",f);
            Number reusedMeasure=number("SELECT coalesce(sum((op.result->'detail'->>'usedMeasure')::numeric),0)"+cuts+" AND f.kind='"+material+"' AND "+PARTIAL,f);
            add(metrics,"reuse-share-"+material.toLowerCase(Locale.ROOT),"Material reutilizado / "+material,used.doubleValue()>0?100.0*reusedMeasure.doubleValue()/used.doubleValue():null,"%","Material usado desde retazos / material total usado del mismo tipo * 100; incluye cortes medidos de pedidos y cortes directos. No mezcla metros y areas.");
        }

        add(metrics,"priority","Cumplimiento de priorizacion",null,"%","No existe una auditoria de oportunidades elegibles comparable a todos los cortes.");
        charts.put("Antiguedad registrada de retazos",rows("SELECT CASE WHEN x.created_at>=CURRENT_TIMESTAMP-interval '30 days' THEN '0-30 dias' WHEN x.created_at>=CURRENT_TIMESTAMP-interval '60 days' THEN '31-60 dias' WHEN x.created_at>=CURRENT_TIMESTAMP-interval '90 days' THEN '61-90 dias' ELSE 'Mas de 90 dias' END AS label,count(*) AS value"+rem+" AND x.state='DISPONIBLE' GROUP BY 1 ORDER BY 1",f));
        charts.put("Retazos por producto (piezas)",rows("SELECT p.code||' - '||p.name AS label,count(*) AS value"+rem+" AND x.state='DISPONIBLE' GROUP BY p.code,p.name ORDER BY value DESC,p.code LIMIT 100",f));
        charts.put("Retazos por material (piezas)",rows("SELECT f.kind AS label,count(*) AS value"+rem+" AND x.state='DISPONIBLE' GROUP BY f.kind ORDER BY 1",f));
        charts.put("Retazos disponibles por magnitud",rows("SELECT CASE WHEN f.kind='VIDRIO' THEN 'Vidrio / m2' ELSE 'Aluminio / m' END AS label,sum(CASE WHEN f.kind='VIDRIO' THEN x.width_cm*x.height_cm/10000 ELSE x.length_m END) AS value"+rem+" AND x.state='DISPONIBLE' GROUP BY f.kind ORDER BY 1",f));
        charts.put("Evolucion de retazos generados",rows("SELECT (x.created_at AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value"+rem+" AND x.parent_id IS NOT NULL AND x.created_at>=:from AND x.created_at<:until GROUP BY 1 ORDER BY 1",f));
        charts.put("Material usado y merma de cortes",rows("SELECT CASE WHEN f.kind='VIDRIO' THEN 'Vidrio / cm2' ELSE 'Aluminio / m' END AS label,coalesce(sum((op.result->'detail'->>'usedMeasure')::numeric),0) AS used,coalesce(sum((op.result->'detail'->>'wasteMeasure')::numeric),0) AS waste"+cuts+" GROUP BY f.kind ORDER BY 1",f));
        charts.put("Evolucion de cortes desde retazos",rows("SELECT (op.created_at AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value"+cuts+" AND "+PARTIAL+" GROUP BY 1 ORDER BY 1",f));
        charts.put("Material recuperado desde retazos por magnitud",rows("SELECT CASE WHEN f.kind='VIDRIO' THEN 'Vidrio / m2' ELSE 'Aluminio / m' END AS label,sum((op.result->'detail'->>'usedMeasure')::numeric/CASE WHEN f.kind='VIDRIO' THEN 10000 ELSE 1 END) AS value"+cuts+" AND "+PARTIAL+" GROUP BY f.kind ORDER BY 1",f));
        all.put("retazos",section(metrics,charts,List.of("La antiguedad es desde el registro en este sistema; la carga QA no revela la fecha fisica original.","Merma = desperdicio / (material usado + desperdicio) por magnitud en cortes auditados; remanentes no son desperdicio. Sin cortes o denominador valido: Sin datos.","Incluye cortes directos auditados y preparaciones medidas desde esta migracion; no reconstruye medidas desconocidas de pedidos historicos.")));
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        add(metrics,"clients","Clientes activos",number("SELECT count(*) FROM pedidos.client c WHERE c.active AND (:client='' OR position(:client IN lower(c.name))>0)",f),"clientes","Catalogo actual; no se exportan contactos ni identificaciones.");
        add(metrics,"new-clients","Clientes nuevos",number("SELECT count(*) FROM pedidos.client c WHERE c.created_at>=:from AND c.created_at<:until AND (:client='' OR position(:client IN lower(c.name))>0)",f),"clientes","Altas durante el periodo.");
        add(metrics,"returning","Clientes recurrentes",number("SELECT count(*) FROM (SELECT o.client_id FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" AND o.client_id IS NOT NULL AND o.state<>'BORRADOR' GROUP BY o.client_id HAVING count(*)>1) t",f),"clientes","Mas de un pedido no borrador en el periodo; no representa ingresos monetarios.");
        charts.put("Pedidos por cliente",rows("SELECT o.client_name AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" GROUP BY o.client_name ORDER BY value DESC,label LIMIT 100",f));
        charts.put("Modalidad de entrega",rows("SELECT o.delivery_mode AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" GROUP BY o.delivery_mode ORDER BY 1",f));
        charts.put("Demanda por producto y unidad",rows("SELECT ol.product_code||' - '||ol.product_name||' / '||p.unit AS label,sum(ol.quantity) AS value FROM pedidos.order_line ol JOIN pedidos.sale_order o ON o.id=ol.order_id JOIN inventario.product p ON p.id=ol.product_id WHERE "+ORDER_PERIOD+" AND "+PRODUCT_SCOPE+" AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO') GROUP BY ol.product_code,ol.product_name,p.unit ORDER BY value DESC,label LIMIT 100",f));
        charts.put("Estado de pedidos de clientes",rows("SELECT o.state AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" GROUP BY o.state ORDER BY 1",f));
        charts.put("Evolucion de demanda (pedidos)",rows("SELECT (o.created_at AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO') GROUP BY 1 ORDER BY 1",f));
        charts.put("Dias entre pedidos recurrentes",rows("SELECT t.name AS label,avg(extract(epoch FROM (t.created_at-t.previous))/86400) AS value FROM (SELECT o.client_name AS name,o.created_at,lag(o.created_at) OVER(PARTITION BY o.client_id ORDER BY o.created_at,o.id) AS previous FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" AND o.client_id IS NOT NULL AND o.state<>'BORRADOR') t WHERE t.previous IS NOT NULL GROUP BY t.name ORDER BY 1 LIMIT 100",f));
        all.put("clientes",section(metrics,charts,List.of("Se mide demanda y pedidos registrados, no facturacion cobrada. Las listas se limitan a 100 referencias.")));
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        if(table("compras.purchase")&&table("proveedores.supplier")){
            String purchaseScope=" FROM compras.purchase c WHERE c.created_at>=:from AND c.created_at<:until AND (:supplier='' OR c.supplier_name=:supplier) AND (:category='' AND :q='' AND :space='' OR EXISTS(SELECT 1 FROM compras.line cl JOIN inventario.product p ON p.id=cl.product_id WHERE cl.purchase_id=c.id AND "+PRODUCT_SCOPE.replace("AND (:supplier='' OR p.supplier=:supplier)","")+"))";
            add(metrics,"suppliers","Proveedores activos",number("SELECT count(*) FROM proveedores.supplier s WHERE s.active AND (:supplier='' OR s.name=:supplier)",f),"proveedores","Catalogo independiente, no nombres libres de productos.");
            add(metrics,"purchases","Compras registradas",number("SELECT count(*)"+purchaseScope,f),"compras","Compras creadas en el periodo; proveedor y material segun filtros.");
            add(metrics,"purchases-received","Compras recibidas",number("SELECT count(*)"+purchaseScope+" AND c.state='RECIBIDA'",f),"compras","Todas sus cantidades confirmadas por los servicios propietarios del stock.");
            charts.put("Compras por proveedor",rows("SELECT c.supplier_name AS label,count(*) AS value"+purchaseScope+" GROUP BY c.supplier_name ORDER BY value DESC,label",f));
            charts.put("Recepcion de compras por estado",rows("SELECT c.state AS label,count(*) AS value"+purchaseScope+" GROUP BY c.state ORDER BY 1",f));
            all.put("proveedores",section(metrics,charts,List.of("Los costos no se convierten en ahorro monetario. No se calculan cumplimiento de plazos ni devoluciones de compra sin sus datos fuente.")));
        }else{
            add(metrics,"suppliers","Proveedores referenciados",number("SELECT count(DISTINCT p.supplier)"+ps+" AND trim(p.supplier)<>''",f),"referencias","Catalogo historico; fuente independiente aun no disponible.");
            add(metrics,"purchases","Compras registradas",null,"compras","Fuente Compras no disponible en esta base.");
            charts.put("Productos por proveedor",rows("SELECT p.supplier AS label,count(*) AS value"+ps+" AND trim(p.supplier)<>'' GROUP BY p.supplier ORDER BY value DESC,label",f));
            all.put("proveedores",section(metrics,charts,List.of("Sin fuente de Compras disponible; no se inventan datos.")));
        }
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        add(metrics,"active-orders","Pedidos activos",activeOrders,"pedidos","Fotografia actual del estado operativo.");
        add(metrics,"expiring","Reservas proximas a vencer",number("SELECT count(*) FROM pedidos.sale_order o WHERE "+ORDERS+" AND o.state NOT IN ('ENTREGADO','CANCELADO','VENCIDO','BORRADOR') AND o.expires_at>=CURRENT_TIMESTAMP AND o.expires_at<CURRENT_TIMESTAMP+interval '24 hours'",f),"pedidos","Vencimiento dentro de las siguientes 24 horas, excluidos estados terminales.");
        add(metrics,"expired","Pedidos vencidos",number("SELECT count(*) FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" AND o.state='VENCIDO'",f),"pedidos","Pedidos creados en el periodo, estado actual VENCIDO.");
        add(metrics,"partial","Entregados parcialmente",number("SELECT count(*) FROM pedidos.sale_order o WHERE "+ORDERS+" AND EXISTS(SELECT 1 FROM pedidos.order_line l WHERE l.order_id=o.id AND l.delivered_quantity>0) AND EXISTS(SELECT 1 FROM pedidos.order_line l WHERE l.order_id=o.id AND l.delivered_quantity<l.quantity) AND o.state NOT IN ('CANCELADO','VENCIDO')",f),"pedidos","Algun material entregado y algun saldo pendiente; no usa PARCIAL como sinonimo de entrega parcial.");
        add(metrics,"unassigned","Con saldo listo por asignar",number("SELECT count(*) FROM pedidos.sale_order o WHERE "+ORDERS+" AND o.delivery_mode='ENTREGA' AND o.state NOT IN ('BORRADOR','CANCELADO','VENCIDO','ENTREGADO') AND EXISTS(SELECT 1 FROM pedidos.fulfillment_item fi WHERE fi.order_id=o.id AND fi.quantity>fi.delivered_quantity+fi.dispatched_quantity+fi.returned_quantity)",f),"pedidos","Entrega a domicilio con material preparado sin despachar; incluye saldos de entregas parciales.");
        charts.put("Pedidos por estado",rows("SELECT o.state AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" GROUP BY o.state ORDER BY 1",f));
        charts.put("Pendientes de retiro o reparto",rows("SELECT o.delivery_mode AS label,count(*) AS value FROM pedidos.sale_order o WHERE "+ORDERS+" AND o.state IN ('LISTO','EN_REPARTO') GROUP BY o.delivery_mode ORDER BY 1",f));
        charts.put("Motivos de cancelacion",rows("SELECT e.reason AS label,count(*) AS value FROM pedidos.order_event e JOIN pedidos.sale_order o ON o.id=e.order_id WHERE e.action IN ('CANCEL','CANCELADO') AND e.created_at>=:from AND e.created_at<:until AND "+ORDERS+" GROUP BY e.reason ORDER BY value DESC,label LIMIT 100",f));
        charts.put("Minutos desde confirmacion hasta primer preparado",rows("SELECT 'Promedio hasta primera preparacion (no tiempo de trabajo)' AS label,avg(extract(epoch FROM (t.first_prepared-o.confirmed_at))/60) AS value FROM pedidos.sale_order o JOIN (SELECT order_id,min(created_at) AS first_prepared FROM pedidos.fulfillment_item GROUP BY order_id) t ON t.order_id=o.id WHERE "+ORDER_PERIOD+" AND o.confirmed_at IS NOT NULL AND t.first_prepared>=o.confirmed_at HAVING count(*)>0",f));
        charts.put("Minutos transcurridos hasta entrega completa",rows("SELECT 'Confirmacion hasta estado ENTREGADO' AS label,avg(extract(epoch FROM (o.updated_at-o.confirmed_at))/60) AS value FROM pedidos.sale_order o WHERE "+ORDER_PERIOD+" AND o.state='ENTREGADO' AND o.confirmed_at IS NOT NULL AND o.updated_at>=o.confirmed_at HAVING count(*)>0",f));
        all.put("pedidos",section(metrics,charts,List.of("Historicos agrupados por fecha de creacion en Ecuador. Las tarjetas de activos, parciales y proximos vencimientos muestran estado actual.","El promedio hasta primer preparado mide espera transcurrida, no duracion efectiva de todo el trabajo ni preparacion completa.")));
        metrics=new ArrayList<>();charts=new LinkedHashMap<>();
        add(metrics,"active-routes","Rutas activas",routes,"rutas","En curso o con retorno fisico pendiente.");add(metrics,"deliveries","Entregas exitosas",delivered,"paradas","ENTREGADO, cohorte por fecha de asignacion.");
        add(metrics,"completed-routes","Rutas finalizadas",number("SELECT count(*) FROM logistica.rutas r WHERE r.fecha_creacion>=:localFrom AND r.fecha_creacion<:localUntil AND "+ROUTES+" AND r.estado='COMPLETADA'",f),"rutas","Rutas creadas en el periodo y actualmente COMPLETADA.");
        add(metrics,"gps-alerts","Alertas de desviacion GPS",number("SELECT count(*)"+dispatch+" AND d.alerta_desviacion IS TRUE",f),"paradas","Bandera de desviacion registrada; no implica seguimiento GPS continuo.");
        Number evidence=number("SELECT count(*)"+dispatch+" AND d.estado='ENTREGADO' AND nullif(trim(d.foto_pod_url),'') IS NOT NULL AND nullif(trim(d.firma_url),'') IS NOT NULL",f);
        add(metrics,"evidence","Evidencia digital completa",delivered.longValue()>0?100.0*evidence.doubleValue()/delivered.doubleValue():null,"%","Entregadas con referencia de foto y firma / entregadas * 100; no verifica archivos externos. Numerador "+evidence+", denominador "+delivered+".");
        add(metrics,"vehicles","Vehiculos disponibles",table("flota.vehicle")?number("SELECT count(*) FROM flota.vehicle v WHERE active AND state='DISPONIBLE' AND NOT EXISTS(SELECT 1 FROM flota.assignment a WHERE a.vehicle_id=v.id AND a.released_at IS NULL)",f):null,"vehiculos","Disponibles en Flota, excluye mantenimiento, inactivos y asignados.");
        add(metrics,"physical-return-pending","Retorno fisico pendiente",number("SELECT count(*) FROM logistica.rutas r WHERE r.return_pending AND "+ROUTES,f),"rutas","Incluye rutas canceladas despues de salir que aun no regresaron a bodega.");
        add(metrics,"gps-history","Observaciones GPS registradas",number("SELECT count(*) FROM logistica.gps_observation g JOIN logistica.rutas r ON r.id=g.route_id WHERE g.observed_at>=:from AND g.observed_at<:until AND "+ROUTES,f),"observaciones","Fecha original de captura; historico no equivale a ubicacion en vivo.");
        add(metrics,"return-pending","Rutas con devolucion de material pendiente",number("SELECT count(DISTINCT r.id) FROM logistica.rutas r JOIN pedidos.commercial_shipment sh ON sh.route_id=r.id WHERE sh.state='RETORNO_PENDIENTE' AND "+ROUTES,f),"rutas","Envios con retorno de material pendiente; separado del retorno fisico del vehiculo.");
        add(metrics,"failed","Entregas fallidas",null,"intentos","No existe registro independiente de intentos fallidos; cancelaciones no se cuentan como fallos.");
        charts.put("Rutas por estado",rows("SELECT r.estado AS label,count(*) AS value FROM logistica.rutas r WHERE r.fecha_creacion>=:localFrom AND r.fecha_creacion<:localUntil AND "+ROUTES+" GROUP BY r.estado ORDER BY 1",f));
        charts.put("Paradas por estado",rows("SELECT d.estado AS label,count(*) AS value"+dispatch+" GROUP BY d.estado ORDER BY 1",f));
        charts.put("Entregas por chofer",rows("SELECT c.nombre AS label,count(*) AS value FROM logistica.despachos d JOIN logistica.rutas r ON r.id=d.ruta_id JOIN logistica.choferes c ON c.id=d.chofer_id WHERE d.fecha_asignacion>=:localFrom AND d.fecha_asignacion<:localUntil AND "+ROUTES+" AND d.estado='ENTREGADO' GROUP BY c.id,c.nombre ORDER BY value DESC,c.nombre",f));
        charts.put("Entregas por jornada",rows("SELECT (d.fecha_entrega AT TIME ZONE :logZone AT TIME ZONE 'America/Guayaquil')::date::text AS label,count(*) AS value"+dispatch+" AND d.estado='ENTREGADO' AND d.fecha_entrega IS NOT NULL GROUP BY 1 ORDER BY 1",f));
        charts.put("Duracion total de rutas (minutos)",rows("SELECT 'Promedio inicio a fin (incluye atencion y espera)' AS label,avg(extract(epoch FROM (r.fecha_fin-r.fecha_inicio))/60) AS value FROM logistica.rutas r WHERE r.fecha_creacion>=:localFrom AND r.fecha_creacion<:localUntil AND "+ROUTES+" AND r.estado='COMPLETADA' AND r.fecha_fin>=r.fecha_inicio HAVING count(*)>0",f));
        all.put("logistica",section(metrics,charts,List.of("Cancelada no significa entrega fallida: el esquema actual no registra intentos fallidos independientes.","Las observaciones GPS y los retornos son registros operativos; no se infiere ahorro monetario, distancia planificada ni tiempo de conduccion a partir de dos puntos.")));
        return Map.of("generatedAt",Instant.now().toString(),"timezone",ECUADOR.toString(),"filters",Map.of("from",f.from.toString(),"to",f.to.toString(),"category",f.category,"q",f.q,"supplier",f.supplier,"space",f.space,"client",f.client,"driver",f.driver,"state",f.state),"sections",all,"categories",rows("SELECT DISTINCT category AS label FROM inventario.product ORDER BY 1",f),"suppliers",rows("SELECT DISTINCT supplier AS label FROM inventario.product WHERE trim(supplier)<>'' ORDER BY 1",f),"spaces",rows("SELECT code AS label FROM ubicaciones.space WHERE active ORDER BY code",f),"drivers",rows("SELECT id::text AS id,nombre AS label FROM logistica.choferes ORDER BY nombre",f));
    }
}
