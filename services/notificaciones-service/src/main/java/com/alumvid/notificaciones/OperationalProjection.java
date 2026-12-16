package com.alumvid.notificaciones;
import java.math.BigDecimal;import java.util.*;import org.springframework.stereotype.Component;import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.transaction.PlatformTransactionManager;import org.springframework.transaction.support.TransactionTemplate;import com.alumvid.notificaciones.Notifications.Notice;
/**
 * Read-only source projections; a source event and all recipients are acknowledged atomically.
 * Every notice says WHAT happened and to WHICH record (number, client, product, route) and carries
 * a deep link "/modulo/id" that the apps open when the push or inbox entry is tapped.
 */
@Component class OperationalProjection {
 final JdbcTemplate db;final Notifications inbox;final TransactionTemplate tx;final String logisticsZone;
 OperationalProjection(JdbcTemplate d,Notifications i,PlatformTransactionManager tm,@org.springframework.beans.factory.annotation.Value("${DASHBOARD_LOGISTICS_ZONE:}")String zone){db=d;inbox=i;tx=new TransactionTemplate(tm);logisticsZone=zone.isBlank()?java.time.ZoneId.systemDefault().getId():java.time.ZoneId.of(zone).getId();}
 boolean table(String name){return db.queryForObject("SELECT to_regclass(?) IS NOT NULL",Boolean.class,name);}
 boolean column(String table,String name){return Boolean.TRUE.equals(db.queryForObject("SELECT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema||'.'||table_name=? AND column_name=?)",Boolean.class,table,name));}
 static final String START="(SELECT started_at FROM notificaciones.source_cursor WHERE source='operaciones')";
 /** Publishes per recipient (each may get a different kind) and acknowledges the source event atomically. */
 void deliver(String key,Map<UUID,Notice> recipients){tx.executeWithoutResult(s->{recipients.forEach((u,n)->inbox.publish(key,u,new Notice(cut(n.title(),160),cut(n.body(),500),n.link(),n.kind(),n.subject(),n.action(),n.resolved())));db.update("INSERT INTO notificaciones.projected_event(event_key) VALUES (?) ON CONFLICT DO NOTHING",key);});}
 static Map<UUID,Notice> to(Collection<UUID> users,Notice n){var m=new LinkedHashMap<UUID,Notice>();for(var u:users)m.put(u,n);return m;}
 /** Informed users get INFO; tracking users (added last, so they win) keep the live card. */
 static Map<UUID,Notice> split(Collection<UUID> tracking,Notice live,Collection<UUID> informed,Notice info){var m=to(informed,info);for(var u:tracking)m.put(u,live);return m;}
 List<UUID> ids(String condition,Object... args){return db.queryForList("SELECT id FROM usuarios.app_user WHERE active AND NOT must_change_password AND ("+condition+")",UUID.class,args);}
 List<UUID> admins(){return ids("roles LIKE '%ADMINISTRADOR%'");}
 List<UUID> warehouse(){return ids("roles LIKE '%BODEGUERO%'");}
 List<UUID> one(Object id){return id==null?List.of():ids("id=?",id);}
 List<UUID> stockReceivers(){return ids("roles LIKE '%ADMINISTRADOR%' OR roles LIKE '%BODEGUERO%'");}
 /** Administración y quienes pueden crear rutas: siguen pedidos y rutas hasta que el chofer regresa. */
 List<UUID> routePlanners(){return ids("roles LIKE '%ADMINISTRADOR%'"+(column("usuarios.app_user","additional_permissions")?" OR additional_permissions LIKE '%ROUTE_CREATE%'":""));}
 static Set<UUID> union(Collection<UUID> a,Collection<UUID> b){var r=new LinkedHashSet<UUID>(a);r.addAll(b);return r;}

 // ---- Text helpers -------------------------------------------------------------------------
 static String cut(String s,int max){s=s==null?"":s.strip().replaceAll("\\s+"," ");return s.length()<=max?s:s.substring(0,max-1).stripTrailing()+"…";}
 static String txt(Object o){return o==null?"":o.toString().strip();}
 static String qty(Object o){if(o==null)return "0";try{return new BigDecimal(o.toString()).stripTrailingZeros().toPlainString();}catch(NumberFormatException e){return o.toString();}}
 static String sentence(String s){s=txt(s);if(s.isEmpty())return "";return s.endsWith(".")||s.endsWith("!")||s.endsWith("?")?s:s+".";}
 static String join(String... parts){var b=new StringJoiner(" ");for(var p:parts)if(p!=null&&!p.isBlank())b.add(p.strip());return b.toString();}
 static String unit(Object u){return switch(txt(u)){case "METRO"->"m";case "METRO_CUADRADO"->"m²";case "ROLLO"->"rollos";case "KILOGRAMO"->"kg";case "LITRO"->"l";default->"u.";};}
 static String order(Object number){return number==null?"Pedido":"Pedido #"+number;}

 static String orderTitle(String action) { return switch(action) {
  case "DELAY" -> "Pedido con retraso"; case "RESUME" -> "Pedido reanudado";
  case "DELIVER", "ENTREGA_LOGISTICA" -> "Pedido entregado al cliente"; case "DISPATCH" -> "Pedido asignado a reparto";
  case "PREPARE" -> "Material listo para entregar"; case "CANCEL" -> "Pedido cancelado";
  case "VENCIMIENTO" -> "Reserva vencida"; case "RECEPCION_REPARTO" -> "Devolución recibida en bodega";
  case "DESPACHO_ANULADO" -> "Despacho cancelado"; case "RETIRO_PROGRAMADO" -> "Retiro programado";
  default -> "Estado de entrega actualizado";
 }; }
 static String orderHint(String action) { return switch(action) {
  case "DELAY" -> "Revisa la nueva fecha y avisa al cliente.";
  case "RESUME" -> "El pedido retomó su proceso normal.";
  case "DELIVER", "ENTREGA_LOGISTICA" -> "La recepción del cliente quedó registrada.";
  case "DISPATCH" -> "El material ya forma parte de una ruta de reparto.";
  case "PREPARE" -> "Bodega terminó de preparar el material.";
  case "CANCEL" -> "Se liberaron las reservas del pedido.";
  case "VENCIMIENTO" -> "La reserva superó su fecha límite; confirma si el cliente aún lo necesita.";
  case "RECEPCION_REPARTO" -> "El material devuelto ya está en bodega.";
  case "DESPACHO_ANULADO" -> "El pedido vuelve a quedar pendiente de entrega.";
  case "RETIRO_PROGRAMADO" -> "El cliente pasará a retirar el material.";
  default -> "Revisa el estado y las cantidades pendientes.";
 }; }
 static boolean showsReason(String action){return Set.of("DELAY","CANCEL","DESPACHO_ANULADO","RETIRO_PROGRAMADO").contains(action);}
 static String adjustmentKind(Object kind){return switch(txt(kind)){case "PIEZA_ENCONTRADA"->"Pieza encontrada";case "DESCARTE_PIEZA"->"Descarte de pieza";default->"Conteo de inventario";};}
 static String adjustmentTitle(String action){return switch(action){case "SOLICITADO"->"Nuevo ajuste por revisar";case "APROBADO"->"Ajuste aprobado";case "RECHAZADO"->"Ajuste rechazado";case "APLICADO"->"Ajuste aplicado al inventario";case "APLICACION_PENDIENTE"->"Ajuste pendiente de aplicar";default->"Ajuste de inventario actualizado";};}
 static String routeState(Object state){return switch(txt(state)){case "PENDIENTE"->"asignada";case "EN_CURSO"->"en curso";case "COMPLETADA"->"completada";case "CANCELADA"->"cancelada";default->"actualizada";};}

 static final Set<String> ORDER_DONE=Set.of("DELIVER","ENTREGA_LOGISTICA","CANCEL","VENCIMIENTO");

 void run(){
  if(!table("usuarios.app_user"))return;
  if(table("pedidos.order_event")){
   boolean reason=column("pedidos.order_event","reason"),number=column("pedidos.sale_order","number"),client=column("pedidos.sale_order","client_name");
   for(var e:db.queryForList("SELECT e.id,e.action,e.order_id,o.created_by,"+(reason?"e.reason":"NULL")+" AS reason,"+(number?"o.number":"NULL")+" AS number,"+(client?"o.client_name":"NULL")+" AS client_name FROM pedidos.order_event e JOIN pedidos.sale_order o ON o.id=e.order_id WHERE e.action IN ('DELAY','RESUME','DELIVER','ENTREGA_LOGISTICA','DISPATCH','PREPARE','CANCEL','VENCIMIENTO','RECEPCION_REPARTO','DESPACHO_ANULADO','RETIRO_PROGRAMADO') AND e.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='pedido:'||e.id::text) ORDER BY e.created_at LIMIT 100")){
    String action=e.get("action").toString(),who=txt(e.get("client_name"));
    String title=orderTitle(action)+" · "+order(e.get("number")),body=join(who.isEmpty()?"":"Cliente: "+who+".",showsReason(action)&&!txt(e.get("reason")).isEmpty()?"Motivo: "+sentence(txt(e.get("reason"))):"",orderHint(action)),link="/pedidos/"+e.get("order_id");
    deliver("pedido:"+e.get("id"),split(union(routePlanners(),one(e.get("created_by"))),Notice.tracking(title,body,link,"pedido:"+e.get("order_id"),ORDER_DONE.contains(action)),warehouse(),Notice.info(title,body,link)));
   }
  }
  if(table("ajustes.event"))for(var e:db.queryForList("SELECT e.id,e.action,e.detail,e.actor_name,r.id AS request_id,r.requester_id,r.requester_name,r.product_code,r.product_name,r.kind FROM ajustes.event e JOIN ajustes.request r ON r.id=e.request_id WHERE e.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='ajuste:'||e.id::text) ORDER BY e.created_at LIMIT 100")){
   String action=txt(e.get("action")),product=join(txt(e.get("product_code")),txt(e.get("product_name")).isEmpty()?"":"· "+txt(e.get("product_name")));
   String detail=switch(action){case "SOLICITADO"->"Solicitado por "+txt(e.get("requester_name"))+". Motivo: "+sentence(txt(e.get("detail")));case "APROBADO","RECHAZADO"->"Decidido por "+txt(e.get("actor_name"))+(txt(e.get("detail")).isEmpty()?".":". Motivo: "+sentence(txt(e.get("detail"))));case "APLICACION_PENDIENTE"->"No se pudo aplicar todavía: "+sentence(txt(e.get("detail")));default->"El inventario ya refleja el cambio.";};
   String title=adjustmentTitle(action)+": "+txt(e.get("product_name")),body=join(adjustmentKind(e.get("kind"))+" de "+product+".",detail),link="/ajustes/"+e.get("request_id"),subject="ajuste:"+e.get("request_id");
   // Quien puede decidir (STOCK_ADJUST = administración) debe actuar; quien lo pidió solo se entera del resultado.
   var recipients=switch(action){case "SOLICITADO"->to(admins(),Notice.action(title,body,link,subject,"AJUSTE_DECIDIR"));case "APLICACION_PENDIENTE"->to(admins(),Notice.action(title,body,link,subject,"AJUSTE_APLICAR"));default->to(one(e.get("requester_id")),Notice.info(title,body,link));};
   deliver("ajuste:"+e.get("id"),recipients);
  }
  if(table("compras.receipt"))for(var e:db.queryForList("SELECT r.id,r.state,r.purchase_id,p.created_by,p.number,p.supplier_name,(SELECT count(*) FROM compras.receipt_line l WHERE l.receipt_id=r.id) AS lines,(SELECT count(*) FROM compras.receipt_line l WHERE l.receipt_id=r.id AND l.state<>'APLICADO') AS pending FROM compras.receipt r JOIN compras.purchase p ON p.id=r.purchase_id WHERE r.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='recepcion:'||r.id::text||':'||r.state) LIMIT 100")){
   boolean applied="APLICADO".equals(e.get("state"));String purchase="Compra #"+e.get("number")+" de "+txt(e.get("supplier_name")),link="/compras/"+e.get("purchase_id");
   String body=applied?purchase+": "+e.get("lines")+" línea(s) ingresaron al inventario.":purchase+": "+e.get("pending")+" de "+e.get("lines")+" línea(s) esperan confirmación en bodega.";
   String title=applied?"Recepción de compra confirmada":"Recepción pendiente de aplicar";
   var recipients=applied?to(one(e.get("created_by")),Notice.info(title,body,link)):split(stockReceivers(),Notice.action(title,body,link,"recepcion:"+e.get("id"),"RECEPCION_APLICAR"),one(e.get("created_by")),Notice.info(title,body,link));
   deliver("recepcion:"+e.get("id")+":"+e.get("state"),recipients);
  }
  if(table("ubicaciones.deletion_request"))for(var e:db.queryForList("SELECT r.id,r.state,r.requested_by,r.requested_name,r.reason,r.decision_reason,s.code FROM ubicaciones.deletion_request r LEFT JOIN ubicaciones.space s ON s.id=r.space_id WHERE r.created_at>="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='espacio:'||r.id::text||':'||r.state) LIMIT 100")){
   String state=txt(e.get("state")),space="Espacio "+txt(e.get("code"));
   String title=switch(state){case "APROBADO"->"Eliminación de espacio aprobada";case "RECHAZADO"->"Eliminación de espacio rechazada";default->"Solicitud para eliminar un espacio";};
   boolean pending="PENDIENTE".equals(state);
   String body=pending?space+" · solicitado por "+txt(e.get("requested_name"))+". Motivo: "+sentence(txt(e.get("reason"))):space+". "+(txt(e.get("decision_reason")).isEmpty()?"":"Motivo: "+sentence(txt(e.get("decision_reason"))));
   deliver("espacio:"+e.get("id")+":"+state,pending?to(admins(),Notice.action(title,body,"/bodega","espacio:"+e.get("id"),"ESPACIO_DECIDIR")):to(one(e.get("requested_by")),Notice.info(title,body,"/bodega")));
  }
  if(table("inventario.product")) {
   db.update("UPDATE notificaciones.stock_alert a SET recovered=TRUE FROM inventario.product p WHERE p.id=a.product_id AND (NOT p.active OR p.stock>p.min_stock)");
   for(var e:db.queryForList("SELECT p.id,p.code,p.name,p.unit,p.stock,p.min_stock,'stock:'||p.id::text||':'||p.updated_at::text AS event_key FROM inventario.product p LEFT JOIN notificaciones.stock_alert a ON a.product_id=p.id WHERE p.active AND p.stock<=p.min_stock AND p.updated_at>="+START+" AND (a.product_id IS NULL OR a.recovered) LIMIT 100"))tx.executeWithoutResult(status->{
    String u=unit(e.get("unit"));boolean empty=new BigDecimal(qty(e.get("stock"))).signum()==0;
    String title=(empty?"Sin stock: ":"Stock bajo: ")+txt(e.get("name")),body=txt(e.get("code"))+" · quedan "+qty(e.get("stock"))+" "+u+" (mínimo "+qty(e.get("min_stock"))+" "+u+"). Revisa la reposición con compras.";
    deliver(e.get("event_key").toString(),to(stockReceivers(),Notice.action(title,body,"/inventario/"+e.get("id"),"stock:"+e.get("id"),"STOCK_REPONER")));
    db.update("INSERT INTO notificaciones.stock_alert(product_id) VALUES (?) ON CONFLICT(product_id) DO UPDATE SET recovered=FALSE,alerted_at=CURRENT_TIMESTAMP",e.get("id"));
   });
  }
  if(table("logistica.despachos") && table("pedidos.sale_order"))for(var e:db.queryForList("SELECT 'entrega:'||d.id::text||':'||d.estado AS event_key,d.estado,d.chofer_id,o.created_by,o.id AS order_id,o.number,o.client_name,o.delivery_address FROM logistica.despachos d LEFT JOIN pedidos.sale_order o ON o.id=d.pedido_comercial_id WHERE d.estado IN ('EN_CURSO','CANCELADA') AND (d.updated_at AT TIME ZONE ?) >="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='entrega:'||d.id::text||':'||d.estado) LIMIT 100",logisticsZone)){
   boolean cancelled="CANCELADA".equals(e.get("estado"));String target=e.get("order_id")==null?"Una entrega":order(e.get("number"))+(txt(e.get("client_name")).isEmpty()?"":" de "+txt(e.get("client_name")));
   String title=cancelled?"Entrega cancelada o con inconveniente":"Entrega en camino",body=cancelled?target+" no pudo completarse. Revisa la novedad registrada por el chofer.":join(target+" va en camino.",txt(e.get("delivery_address")).isEmpty()?"":"Destino: "+sentence(txt(e.get("delivery_address"))));
   var tracking=union(union(routePlanners(),one(e.get("created_by"))),one(e.get("chofer_id")));
   deliver(e.get("event_key").toString(),e.get("order_id")==null?to(union(tracking,warehouse()),Notice.info(title,body,"/rutas")):split(tracking,Notice.tracking(title,body,"/pedidos/"+e.get("order_id"),"pedido:"+e.get("order_id"),false),warehouse(),Notice.info(title,body,"/pedidos/"+e.get("order_id"))));
  }
  if(table("logistica.rutas"))for(var e:db.queryForList("SELECT 'ruta:'||r.id::text||':'||r.estado AS event_key,r.id,r.codigo_ruta,r.estado,r.chofer_id FROM logistica.rutas r WHERE (r.updated_at AT TIME ZONE ?) >="+START+" AND NOT EXISTS(SELECT 1 FROM notificaciones.projected_event i WHERE i.event_key='ruta:'||r.id::text||':'||r.estado) LIMIT 100",logisticsZone)){
   String state=txt(e.get("estado"));
   String body=switch(state){case "PENDIENTE"->"El recorrido tiene chofer asignado; revisa las paradas antes de salir.";case "EN_CURSO"->"El recorrido inició; sigue su avance en el mapa.";case "COMPLETADA"->"El chofer cerró todas las paradas y terminó el recorrido.";case "CANCELADA"->"El recorrido se canceló; los pedidos vuelven a quedar pendientes.";default->"Consulta el estado del recorrido.";};
   String title="Ruta "+txt(e.get("codigo_ruta"))+" "+routeState(state),link="/rutas/"+e.get("id");
   deliver(e.get("event_key").toString(),split(union(routePlanners(),one(e.get("chofer_id"))),Notice.tracking(title,body,link,"ruta:"+e.get("id"),Set.of("COMPLETADA","CANCELADA").contains(state)),warehouse(),Notice.info(title,body,link)));
  }
  resolve();
 }

 /** Pending actions disappear for everyone as soon as someone resolves them (in the app, the web or the tray). */
 void resolve(){
  if(table("ajustes.request")){
   retire("i.action='AJUSTE_DECIDIR' AND EXISTS(SELECT 1 FROM ajustes.request r WHERE 'ajuste:'||r.id::text=i.subject AND r.state<>'PENDIENTE')");
   retire("i.action='AJUSTE_APLICAR' AND EXISTS(SELECT 1 FROM ajustes.request r WHERE 'ajuste:'||r.id::text=i.subject AND r.state<>'APROBADO')");
  }
  if(table("ubicaciones.deletion_request"))retire("i.action='ESPACIO_DECIDIR' AND EXISTS(SELECT 1 FROM ubicaciones.deletion_request r WHERE 'espacio:'||r.id::text=i.subject AND r.state<>'PENDIENTE')");
  if(table("compras.receipt"))retire("i.action='RECEPCION_APLICAR' AND EXISTS(SELECT 1 FROM compras.receipt r WHERE 'recepcion:'||r.id::text=i.subject AND r.state<>'PENDIENTE')");
  if(table("inventario.product"))retire("i.action='STOCK_REPONER' AND EXISTS(SELECT 1 FROM inventario.product p WHERE 'stock:'||p.id::text=i.subject AND (NOT p.active OR p.stock>p.min_stock))");
 }
 void retire(String where){tx.executeWithoutResult(s->inbox.retire("i.kind='ACCION' AND "+where));}
}
