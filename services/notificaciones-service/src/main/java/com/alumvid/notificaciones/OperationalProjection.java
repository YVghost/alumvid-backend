package com.alumvid.notificaciones;
import java.util.*;import org.springframework.stereotype.Component;import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.transaction.PlatformTransactionManager;import org.springframework.transaction.support.TransactionTemplate;
/** Read-only source projections; a source event and all recipients are acknowledged atomically. */
@Component class OperationalProjection {
 final JdbcTemplate db;final Notifications inbox;final TransactionTemplate tx;final String logisticsZone;
 OperationalProjection(JdbcTemplate d,Notifications i,PlatformTransactionManager tm,@org.springframework.beans.factory.annotation.Value("${DASHBOARD_LOGISTICS_ZONE:}")String zone){db=d;inbox=i;tx=new TransactionTemplate(tm);logisticsZone=zone.isBlank()?java.time.ZoneId.systemDefault().getId():java.time.ZoneId.of(zone).getId();}
 boolean table(String name){return db.queryForObject("SELECT to_regclass(?) IS NOT NULL",Boolean.class,name);}
 static final String START="(SELECT started_at FROM notificaciones.source_cursor WHERE source='operaciones')";
 void deliver(String key,String title,String body,String link,List<Map<String,Object>> users){tx.executeWithoutResult(s->{for(var u:users)inbox.publish(key,(UUID)u.get("id"),title,body,link);db.update("INSERT INTO notificaciones.projected_event(event_key) VALUES (?) ON CONFLICT DO NOTHING",key);});}
 List<Map<String,Object>> users(Object owner,boolean warehouse){return db.queryForList("SELECT id FROM usuarios.app_user WHERE active AND NOT must_change_password AND (id=? OR roles LIKE '%ADMINISTRADOR%'"+(warehouse?" OR roles LIKE '%BODEGUERO%'":"")+")",owner);}
 static String orderTitle(String action) { return switch(action) {
  case "DELAY" -> "Pedido con retraso"; case "RESUME" -> "Pedido reanudado";
  case "DELIVER", "ENTREGA_LOGISTICA" -> "Recepcion del cliente registrada"; case "DISPATCH" -> "Pedido asignado a reparto";
  case "PREPARE" -> "Material preparado para entregar"; case "CANCEL" -> "Pedido cancelado";
  case "VENCIMIENTO" -> "Reserva vencida"; case "RECEPCION_REPARTO" -> "Devolucion recibida en bodega";
  case "DESPACHO_ANULADO" -> "Despacho cancelado"; case "RETIRO_PROGRAMADO" -> "Retiro programado";
  default -> "Estado de entrega actualizado";
 }; }
 void run(){
  if(!table("usuarios.app_user"))return;
  if(table("pedidos.order_event"))for(var e:db.queryForList("SELECT e.id,e.action,e.order_id,o.created_by FROM pedidos.order_event e JOIN pedidos.sale_order o ON o.id=e.order_id WHERE e.action IN ('DELAY','RESUME','DELIVER','ENTREGA_LOGISTICA','DISPATCH','PREPARE','CANCEL','VENCIMIENTO','RECEPCION_REPARTO','DESPACHO_ANULADO','RETIRO_PROGRAMADO') AND e.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='pedido:'||e.id::text) ORDER BY e.created_at LIMIT 100"))deliver("pedido:"+e.get("id"),orderTitle(e.get("action").toString()),"Revisa el estado y las cantidades pendientes de tu pedido.","/pedidos/"+e.get("order_id"),users(e.get("created_by"),true));
  if(table("ajustes.event"))for(var e:db.queryForList("SELECT e.id,r.requester_id FROM ajustes.event e JOIN ajustes.request r ON r.id=e.request_id WHERE e.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='ajuste:'||e.id::text) ORDER BY e.created_at LIMIT 100"))deliver("ajuste:"+e.get("id"),"Ajuste de inventario","Hay una actualizacion en una solicitud de ajuste.","/ajustes",users(e.get("requester_id"),false));
  if(table("compras.receipt"))for(var e:db.queryForList("SELECT r.id,r.state,p.created_by FROM compras.receipt r JOIN compras.purchase p ON p.id=r.purchase_id WHERE r.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='recepcion:'||r.id::text||':'||r.state) LIMIT 100"))deliver("recepcion:"+e.get("id")+":"+e.get("state"),"APLICADO".equals(e.get("state"))?"Recepcion de compra confirmada":"Recepcion pendiente de aplicar","Revisa el material recibido y las lineas pendientes de inventario.","/inventario/recepciones",users(e.get("created_by"),true));
  if(table("ubicaciones.deletion_request"))for(var e:db.queryForList("SELECT id,state,requested_by FROM ubicaciones.deletion_request r WHERE created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='espacio:'||r.id::text||':'||r.state) LIMIT 100"))deliver("espacio:"+e.get("id")+":"+e.get("state"),"Autorizacion de espacio","Hay una solicitud de eliminacion de espacio actualizada.","/bodega",users(e.get("requested_by"),false));
  if(table("inventario.product")) {
   db.update("UPDATE notificaciones.stock_alert a SET recovered=TRUE FROM inventario.product p WHERE p.id=a.product_id AND (NOT p.active OR p.stock>p.min_stock)");
   for(var e:db.queryForList("SELECT p.id,'stock:'||p.id::text||':'||p.updated_at::text AS event_key FROM inventario.product p LEFT JOIN notificaciones.stock_alert a ON a.product_id=p.id WHERE p.active AND p.stock<=p.min_stock AND p.updated_at>="+START+" AND (a.product_id IS NULL OR a.recovered) LIMIT 100"))tx.executeWithoutResult(status->{
    deliver(e.get("event_key").toString(),"Stock bajo","Revisa disponibilidad y reposicion de material.","/inventario",users(null,true));
    db.update("INSERT INTO notificaciones.stock_alert(product_id) VALUES (?) ON CONFLICT(product_id) DO UPDATE SET recovered=FALSE,alerted_at=CURRENT_TIMESTAMP",e.get("id"));
   });
  }
  if(table("logistica.despachos") && table("pedidos.sale_order"))for(var e:db.queryForList("SELECT 'entrega:'||d.id::text||':'||d.estado AS event_key,d.estado,d.chofer_id,o.created_by FROM logistica.despachos d LEFT JOIN pedidos.sale_order o ON o.id=d.pedido_comercial_id WHERE d.estado IN ('EN_CURSO','CANCELADA') AND (d.updated_at AT TIME ZONE ?) >="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='entrega:'||d.id::text||':'||d.estado) LIMIT 100",logisticsZone))deliver(e.get("event_key").toString(),"CANCELADA".equals(e.get("estado"))?"Entrega cancelada o con inconveniente":"Entrega en camino","Consulta el estado del envio y sus novedades.","/rutas",java.util.stream.Stream.concat(users(e.get("created_by"),true).stream(),users(e.get("chofer_id"),false).stream()).distinct().toList());
  if(table("logistica.rutas"))for(var e:db.queryForList("SELECT 'ruta:'||r.id::text||':'||r.estado AS event_key,r.chofer_id FROM logistica.rutas r WHERE (r.updated_at AT TIME ZONE ?) >="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='ruta:'||r.id::text||':'||r.estado) LIMIT 100",logisticsZone))deliver(e.get("event_key").toString(),"Ruta actualizada","Consulta el estado de tu recorrido de trabajo.","/rutas",users(e.get("chofer_id"),true));
 }
}
