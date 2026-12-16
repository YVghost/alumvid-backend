package com.alumvid.notificaciones;
import java.util.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.stereotype.Service;

@RestController @RequestMapping("/api/notificaciones")
class NotificationsApi {
 private final Notifications service;
 NotificationsApi(Notifications s){service=s;}
 record Device(@NotNull UUID installationId,@NotBlank @Size(max=4096) String token,@Pattern(regexp="ANDROID|WEB") @NotNull String platform){}
 @GetMapping Object list(@RequestParam(defaultValue="0")int page,@RequestParam(defaultValue="25")int size,@RequestParam(defaultValue="false")boolean unread,@AuthenticationPrincipal ApiSupport.Identity who){return service.list(who,page,size,unread);}
 @PostMapping("/read-all") Object readAll(@AuthenticationPrincipal ApiSupport.Identity who){return service.readAll(who);}
 @PostMapping("/{id}/read") Object read(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity who){return service.read(id,who);}
 @PostMapping("/devices") Object bind(@Valid @RequestBody Device d,@RequestHeader("Authorization")String bearer,@AuthenticationPrincipal ApiSupport.Identity who){return service.bind(d,bearer,who);}
 @DeleteMapping("/devices/{id}") Object unbind(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity who){service.unbind(id,who);return Map.of("removed",true);}
 @PostMapping("/test") Object test(@AuthenticationPrincipal ApiSupport.Identity who){ApiSupport.require(who,"DASHBOARD_READ");return service.publish("test:"+UUID.randomUUID(),who.id(),"Prueba de notificaciones","Si ves este mensaje en tu teléfono, los avisos de AlumVid están funcionando. Tócalo para abrir la bandeja.","/notificaciones");}
}
@Service
class Notifications {
 private final JdbcTemplate db;
 Notifications(JdbcTemplate d){db=d;}
 static String hash(String s){try{return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));}catch(Exception e){throw new IllegalStateException(e);}}
 /** Tray tag: tracking replaces its previous notice; actions and info are one per row. */
 static final String TAG="CASE WHEN i.kind='SEGUIMIENTO' THEN i.subject WHEN i.kind='ACCION' THEN i.action||':'||i.subject ELSE i.id::text END";
 Object list(ApiSupport.Identity who,int page,int size,boolean unread){ApiSupport.page(page,size);String where="user_id=?"+(unread?" AND read_at IS NULL":"");return Map.of("items",db.queryForList("SELECT id,title,body,link,created_at,read_at,kind,subject,action,resolved FROM notificaciones.inbox WHERE "+where+" ORDER BY CASE kind WHEN 'ACCION' THEN 0 WHEN 'SEGUIMIENTO' THEN 1 ELSE 2 END,created_at DESC,id LIMIT ? OFFSET ?",who.id(),size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM notificaciones.inbox WHERE "+where,Long.class,who.id()),"unread",db.queryForObject("SELECT count(*) FROM notificaciones.inbox WHERE user_id=? AND read_at IS NULL",Long.class,who.id()));}
 /** Removes notices (no history) and asks every device that showed them to clear the tray. */
 int retire(String where,Object... args){
  db.update("INSERT INTO notificaciones.dismissal(id,device_id,tag) SELECT gen_random_uuid(),x.device_id,"+TAG+" FROM notificaciones.inbox i JOIN notificaciones.delivery x ON x.inbox_id=i.id AND x.state='ENVIADO' WHERE "+where+" ON CONFLICT(device_id,tag) DO NOTHING",args);
  return db.update("DELETE FROM notificaciones.inbox i WHERE "+where,args);
 }
 /** Reviewed: information disappears; pending actions and active tracking stay until resolved. */
 @Transactional public Object read(UUID id,ApiSupport.Identity who){
  var rows=db.queryForList("SELECT kind,resolved FROM notificaciones.inbox WHERE id=? AND user_id=?",id,who.id());if(rows.isEmpty())throw new ApiSupport.Failure(404,"Aviso no encontrado");
  boolean stays=!"INFO".equals(rows.getFirst().get("kind"))&&!Boolean.TRUE.equals(rows.getFirst().get("resolved"));
  if(stays)db.update("UPDATE notificaciones.inbox SET read_at=coalesce(read_at,CURRENT_TIMESTAMP) WHERE id=?",id);else retire("i.id=? AND i.user_id=?",id,who.id());
  return Map.of("read",true,"removed",!stays);
 }
 @Transactional public Object readAll(ApiSupport.Identity who){int removed=retire("i.user_id=? AND (i.kind='INFO' OR i.resolved)",who.id());int kept=db.update("UPDATE notificaciones.inbox SET read_at=CURRENT_TIMESTAMP WHERE user_id=? AND read_at IS NULL",who.id());return Map.of("read",removed+kept,"removed",removed);}
 @Transactional public Object bind(NotificationsApi.Device d,String bearer,ApiSupport.Identity who){
  if(!d.token().equals(d.token().trim())||d.token().chars().anyMatch(Character::isWhitespace))throw new ApiSupport.Failure(400,"Token de dispositivo invalido");
  // Token ownership is a capability supplied by the Firebase SDK, never an arbitrary user id.
  db.update("DELETE FROM notificaciones.device WHERE token=? AND id<>?",d.token(),d.installationId());
  db.update("DELETE FROM notificaciones.device WHERE id=? AND user_id<>?",d.installationId(),who.id());
  db.update("INSERT INTO notificaciones.device(id,user_id,session_hash,token,platform) VALUES (?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET user_id=EXCLUDED.user_id,session_hash=EXCLUDED.session_hash,token=EXCLUDED.token,platform=EXCLUDED.platform,updated_at=CURRENT_TIMESTAMP",d.installationId(),who.id(),hash(bearer.substring(7)),d.token(),d.platform());return Map.of("registered",true,"installationId",d.installationId());
 }
 void unbind(UUID id,ApiSupport.Identity who){db.update("DELETE FROM notificaciones.device WHERE id=? AND user_id=?",id,who.id());}
 @Transactional public UUID publish(String key,UUID user,String title,String body,String link){return publish(key,user,new Notice(title,body,link,"INFO",null,null,false));}
 /** Kind of notice: INFO (gone once reviewed), ACCION (until resolved), SEGUIMIENTO (one live card per subject). */
 record Notice(String title,String body,String link,String kind,String subject,String action,boolean resolved){
  static Notice info(String t,String b,String l){return new Notice(t,b,l,"INFO",null,null,false);}
  static Notice action(String t,String b,String l,String subject,String action){return new Notice(t,b,l,"ACCION",subject,action,false);}
  static Notice tracking(String t,String b,String l,String subject,boolean done){return new Notice(t,b,l,"SEGUIMIENTO",subject,null,done);}
 }
 @Transactional public UUID publish(String key,UUID user,Notice n){
  if("ACCION".equals(n.kind())){var open=db.queryForList("SELECT id FROM notificaciones.inbox WHERE user_id=? AND kind='ACCION' AND subject=? AND action=?",UUID.class,user,n.subject(),n.action());if(!open.isEmpty())return open.getFirst();}
  UUID id=UUID.randomUUID();
  int inserted=db.update("INSERT INTO notificaciones.inbox(id,event_key,user_id,title,body,link,kind,subject,action,resolved) VALUES (?,?,?,?,?,?,?,?,?,?) ON CONFLICT(event_key,user_id) DO NOTHING",id,key,user,n.title(),n.body(),n.link(),n.kind(),n.subject(),n.action(),n.resolved());
  // A tracking card is replaced by its newest state; the phone replaces it too (same tray tag).
  if(inserted>0&&"SEGUIMIENTO".equals(n.kind()))db.update("DELETE FROM notificaciones.inbox WHERE user_id=? AND kind='SEGUIMIENTO' AND subject=? AND id<>?",user,n.subject(),id);
  var found=db.queryForList("SELECT id FROM notificaciones.inbox WHERE event_key=? AND user_id=?",UUID.class,key,user);return found.isEmpty()?id:found.getFirst();
 }
}
