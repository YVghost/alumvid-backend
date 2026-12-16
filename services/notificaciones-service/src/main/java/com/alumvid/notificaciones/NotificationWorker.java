package com.alumvid.notificaciones;
import java.util.*;
import java.io.*;
import java.time.*;
import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.*;
import com.google.firebase.messaging.*;
import org.springframework.stereotype.Component;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.PlatformTransactionManager;

@Component
class NotificationWorker {
 private final JdbcTemplate db;private final Notifications inbox;private final boolean enabled;private final String credentials,project;
 private final OperationalProjection projection;
 private final TransactionTemplate tx;private FirebaseMessaging sender;
 NotificationWorker(JdbcTemplate d,Notifications i,PlatformTransactionManager tm,OperationalProjection projection,@Value("${app.fcm-enabled:false}")boolean e,@Value("${app.firebase-credentials:}")String c,@Value("${app.firebase-project:alumvid-967f7}")String p){db=d;inbox=i;this.projection=projection;enabled=e;credentials=c;project=p;tx=new TransactionTemplate(tm);}
 boolean table(String name){return db.queryForObject("SELECT to_regclass(?) IS NOT NULL",Boolean.class,name);}
 @Scheduled(fixedDelayString="${app.notification-poll-ms:15000}") public void poll(){
  try{projection.run();}catch(org.springframework.dao.DataAccessException ex){org.slf4j.LoggerFactory.getLogger(getClass()).warn("Proyeccion de avisos pendiente; se reintentara sin duplicar");}
  // Tray clean-up orders are only useful for a short while; never let them pile up.
  db.update("DELETE FROM notificaciones.dismissal WHERE created_at<CURRENT_TIMESTAMP-interval '1 day'");
  if(!enabled)return;
  try{if(sender==null){try(var stream=new FileInputStream(credentials)){var options=FirebaseOptions.builder().setCredentials(GoogleCredentials.fromStream(stream)).setProjectId(project).build();sender=FirebaseMessaging.getInstance(FirebaseApp.initializeApp(options,"alumvid-notificaciones"));}}}
  catch(Exception ex){org.slf4j.LoggerFactory.getLogger(getClass()).warn("FCM no configurado; la bandeja interna sigue disponible");return;}
  // Only live authenticated sessions receive push; logout/revocation invalidates the binding automatically.
  if(!table("usuarios.auth_session"))return;
  db.update("INSERT INTO notificaciones.delivery(id,inbox_id,device_id) SELECT gen_random_uuid(),i.id,d.id FROM notificaciones.inbox i JOIN notificaciones.device d ON d.user_id=i.user_id JOIN usuarios.app_user u ON u.id=d.user_id AND u.active AND NOT u.must_change_password JOIN usuarios.auth_session s ON s.token_hash=d.session_hash AND s.user_id=d.user_id AND s.expires_at>CURRENT_TIMESTAMP WHERE i.created_at>d.updated_at-interval '1 minute' ON CONFLICT(inbox_id,device_id) DO NOTHING");
  for(int n=0;n<20;n++)if(!Boolean.TRUE.equals(tx.execute(status->sendOne())))break;
  for(int n=0;n<50;n++)if(!Boolean.TRUE.equals(tx.execute(status->sendDismissal())))break;
 }

 static String tag(Map<String,Object> job){String kind=String.valueOf(job.get("kind"));if("SEGUIMIENTO".equals(kind)&&job.get("subject")!=null)return job.get("subject").toString();if("ACCION".equals(kind)&&job.get("subject")!=null)return job.get("action")+":"+job.get("subject");return job.get("inbox_id").toString();}
 /**
  * Builds the push from the inbox row itself so the phone shows exactly what happened, and the tap can open it.
  * Android actions travel as data only: the app draws them with buttons (approve, reject, apply) and a reason field.
  */
 static Message message(String token,Map<String,Object> job){
  String id=job.get("inbox_id").toString(),title=OperationalProjection.cut(String.valueOf(job.get("title")),120),body=OperationalProjection.cut(String.valueOf(job.get("body")),240),link=job.get("link")==null?"":job.get("link").toString();
  String section=link.startsWith("/")&&link.length()>1?link.substring(1).split("/")[0]:"notificaciones",kind=job.get("kind")==null?"INFO":job.get("kind").toString(),tag=tag(job);
  boolean appDrawn="ACCION".equals(kind)&&"ANDROID".equals(job.get("platform"));
  int unread=job.get("unread") instanceof Number n?n.intValue():0;
  var android=AndroidConfig.builder().setPriority(AndroidConfig.Priority.HIGH);
  if(!appDrawn)android.setCollapseKey(section).setNotification(AndroidNotification.builder().setChannelId("alumvid_operaciones").setTag(tag).setNotificationCount(unread).build());
  var b=Message.builder().setToken(token).setAndroidConfig(android.build())
   .setWebpushConfig(WebpushConfig.builder().setNotification(WebpushNotification.builder().setTitle(title).setBody(body).setTag(tag).setIcon("/icons/Icon-192.png").build()).putData("link",link).build())
   .putData("type","notice").putData("notificationId",id).putData("link",link).putData("section",section).putData("title",title).putData("body",body).putData("screen",section)
   .putData("kind",kind).putData("tag",tag).putData("unread",String.valueOf(unread));
  if(job.get("action")!=null)b.putData("action",job.get("action").toString());
  if(job.get("subject")!=null)b.putData("subject",job.get("subject").toString());
  if(!appDrawn)b.setNotification(Notification.builder().setTitle(title).setBody(body).build());
  return b.build();
 }
 /** Clears a notice from a phone's tray once it was resolved or reviewed elsewhere. */
 static Message dismiss(String token,String tag){return Message.builder().setToken(token).setAndroidConfig(AndroidConfig.builder().setPriority(AndroidConfig.Priority.HIGH).build()).putData("type","dismiss").putData("tag",tag).build();}
 boolean sendDismissal(){var jobs=db.queryForList("SELECT x.id,x.tag,d.id AS device,d.token,d.platform FROM notificaciones.dismissal x JOIN notificaciones.device d ON d.id=x.device_id ORDER BY x.created_at LIMIT 1 FOR UPDATE OF x SKIP LOCKED");if(jobs.isEmpty())return false;var job=jobs.getFirst();
  try{if("ANDROID".equals(job.get("platform")))sender.send(dismiss(job.get("token").toString(),job.get("tag").toString()));db.update("DELETE FROM notificaciones.dismissal WHERE id=?",job.get("id"));}
  catch(FirebaseMessagingException ex){if(ex.getMessagingErrorCode()==MessagingErrorCode.UNREGISTERED)db.update("DELETE FROM notificaciones.device WHERE id=?",job.get("device"));else{db.update("DELETE FROM notificaciones.dismissal WHERE id=? AND attempts>=4",job.get("id"));db.update("UPDATE notificaciones.dismissal SET attempts=attempts+1 WHERE id=?",job.get("id"));}}
  return true;
 }
 boolean sendOne(){var jobs=db.queryForList("SELECT x.id,d.id AS device,d.token,d.platform,own.id AS inbox_id,own.title,own.body,own.link,own.kind,own.subject,own.action,(SELECT count(*) FROM notificaciones.inbox u WHERE u.user_id=own.user_id AND u.read_at IS NULL) AS unread FROM notificaciones.delivery x JOIN notificaciones.device d ON d.id=x.device_id JOIN notificaciones.inbox own ON own.id=x.inbox_id AND own.user_id=d.user_id JOIN usuarios.app_user u ON u.id=d.user_id AND u.active AND NOT u.must_change_password JOIN usuarios.auth_session s ON s.token_hash=d.session_hash AND s.user_id=d.user_id AND s.expires_at>CURRENT_TIMESTAMP WHERE x.state='PENDIENTE' AND x.next_attempt<=CURRENT_TIMESTAMP AND x.attempts<8 ORDER BY x.next_attempt LIMIT 1 FOR UPDATE OF x SKIP LOCKED");if(jobs.isEmpty())return false;var job=jobs.getFirst();
  try{sender.send(message(job.get("token").toString(),job));db.update("UPDATE notificaciones.delivery SET state='ENVIADO',attempts=attempts+1,sent_at=CURRENT_TIMESTAMP,last_error=NULL WHERE id=?",job.get("id"));}
  catch(FirebaseMessagingException ex){var code=ex.getMessagingErrorCode();if(code==MessagingErrorCode.UNREGISTERED){db.update("DELETE FROM notificaciones.device WHERE id=?",job.get("device"));}else db.update("UPDATE notificaciones.delivery SET attempts=attempts+1,next_attempt=CURRENT_TIMESTAMP+interval '5 minutes',last_error=?,state=CASE WHEN attempts>=7 THEN 'FALLIDO' ELSE 'PENDIENTE' END WHERE id=?",code==null?"FCM_ERROR":code.name(),job.get("id"));}
  return true;
 }
}
