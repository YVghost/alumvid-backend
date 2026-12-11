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
 @PostMapping("/{id}/read") Object read(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity who){return service.read(id,who);}
 @PostMapping("/devices") Object bind(@Valid @RequestBody Device d,@RequestHeader("Authorization")String bearer,@AuthenticationPrincipal ApiSupport.Identity who){return service.bind(d,bearer,who);}
 @DeleteMapping("/devices/{id}") Object unbind(@PathVariable UUID id,@AuthenticationPrincipal ApiSupport.Identity who){service.unbind(id,who);return Map.of("removed",true);}
 @PostMapping("/test") Object test(@AuthenticationPrincipal ApiSupport.Identity who){ApiSupport.require(who,"DASHBOARD_READ");return service.publish("test:"+UUID.randomUUID(),who.id(),"Prueba de notificaciones","Aviso de prueba de AlumVid.","/notificaciones");}
}
@Service
class Notifications {
 private final JdbcTemplate db;
 Notifications(JdbcTemplate d){db=d;}
 static String hash(String s){try{return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));}catch(Exception e){throw new IllegalStateException(e);}}
 Object list(ApiSupport.Identity who,int page,int size,boolean unread){ApiSupport.page(page,size);String where="user_id=?"+(unread?" AND read_at IS NULL":"");return Map.of("items",db.queryForList("SELECT id,title,body,link,created_at,read_at FROM notificaciones.inbox WHERE "+where+" ORDER BY created_at DESC,id LIMIT ? OFFSET ?",who.id(),size,(long)page*size),"total",db.queryForObject("SELECT count(*) FROM notificaciones.inbox WHERE "+where,Long.class,who.id()),"unread",db.queryForObject("SELECT count(*) FROM notificaciones.inbox WHERE user_id=? AND read_at IS NULL",Long.class,who.id()));}
 @Transactional public Object read(UUID id,ApiSupport.Identity who){if(db.update("UPDATE notificaciones.inbox SET read_at=coalesce(read_at,CURRENT_TIMESTAMP) WHERE id=? AND user_id=?",id,who.id())==0)throw new ApiSupport.Failure(404,"Aviso no encontrado");return Map.of("read",true);}
 @Transactional public Object bind(NotificationsApi.Device d,String bearer,ApiSupport.Identity who){
  if(!d.token().equals(d.token().trim())||d.token().chars().anyMatch(Character::isWhitespace))throw new ApiSupport.Failure(400,"Token de dispositivo invalido");
  // Token ownership is a capability supplied by the Firebase SDK, never an arbitrary user id.
  db.update("DELETE FROM notificaciones.device WHERE token=? AND id<>?",d.token(),d.installationId());
  db.update("DELETE FROM notificaciones.device WHERE id=? AND user_id<>?",d.installationId(),who.id());
  db.update("INSERT INTO notificaciones.device(id,user_id,session_hash,token,platform) VALUES (?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET user_id=EXCLUDED.user_id,session_hash=EXCLUDED.session_hash,token=EXCLUDED.token,platform=EXCLUDED.platform,updated_at=CURRENT_TIMESTAMP",d.installationId(),who.id(),hash(bearer.substring(7)),d.token(),d.platform());return Map.of("registered",true,"installationId",d.installationId());
 }
 void unbind(UUID id,ApiSupport.Identity who){db.update("DELETE FROM notificaciones.device WHERE id=? AND user_id=?",id,who.id());}
 @Transactional public UUID publish(String key,UUID user,String title,String body,String link){UUID id=UUID.randomUUID();db.update("INSERT INTO notificaciones.inbox(id,event_key,user_id,title,body,link) VALUES (?,?,?,?,?,?) ON CONFLICT(event_key,user_id) DO NOTHING",id,key,user,title,body,link);return db.queryForObject("SELECT id FROM notificaciones.inbox WHERE event_key=? AND user_id=?",UUID.class,key,user);}
}
