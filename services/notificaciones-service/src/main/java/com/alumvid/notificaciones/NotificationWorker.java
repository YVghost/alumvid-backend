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
  if(!enabled)return;
  try{if(sender==null){try(var stream=new FileInputStream(credentials)){var options=FirebaseOptions.builder().setCredentials(GoogleCredentials.fromStream(stream)).setProjectId(project).build();sender=FirebaseMessaging.getInstance(FirebaseApp.initializeApp(options,"alumvid-notificaciones"));}}}
  catch(Exception ex){org.slf4j.LoggerFactory.getLogger(getClass()).warn("FCM no configurado; la bandeja interna sigue disponible");return;}
  // Only live authenticated sessions receive push; logout/revocation invalidates the binding automatically.
  if(!table("usuarios.auth_session"))return;
  db.update("INSERT INTO notificaciones.delivery(id,inbox_id,device_id) SELECT gen_random_uuid(),i.id,d.id FROM notificaciones.inbox i JOIN notificaciones.device d ON d.user_id=i.user_id JOIN usuarios.app_user u ON u.id=d.user_id AND u.active AND NOT u.must_change_password JOIN usuarios.auth_session s ON s.token_hash=d.session_hash AND s.user_id=d.user_id AND s.expires_at>CURRENT_TIMESTAMP WHERE i.created_at>d.updated_at-interval '1 minute' ON CONFLICT(inbox_id,device_id) DO NOTHING");
  for(int n=0;n<20;n++)if(!Boolean.TRUE.equals(tx.execute(status->sendOne())))break;
 }
 private static String label(String action){return switch(action){case "CONFIRMADO"->"Un pedido fue confirmado.";case "LISTO","PREPARADO"->"Hay material preparado para entrega.";case "VENCIDO"->"Un pedido alcanzo su fecha limite.";case "CANCELADO"->"Se cancelo un pedido.";default->"Un pedido tiene una nueva actualizacion.";};}
 boolean sendOne(){var jobs=db.queryForList("SELECT x.id,d.id AS device,d.token FROM notificaciones.delivery x JOIN notificaciones.device d ON d.id=x.device_id JOIN notificaciones.inbox own ON own.id=x.inbox_id AND own.user_id=d.user_id JOIN usuarios.app_user u ON u.id=d.user_id AND u.active AND NOT u.must_change_password JOIN usuarios.auth_session s ON s.token_hash=d.session_hash AND s.user_id=d.user_id AND s.expires_at>CURRENT_TIMESTAMP WHERE x.state='PENDIENTE' AND x.next_attempt<=CURRENT_TIMESTAMP AND x.attempts<8 ORDER BY x.next_attempt LIMIT 1 FOR UPDATE OF x SKIP LOCKED");if(jobs.isEmpty())return false;var job=jobs.getFirst();
  try{sender.send(Message.builder().setToken(job.get("token").toString()).setNotification(Notification.builder().setTitle("AlumVid").setBody("Tienes un nuevo aviso. Abre tu bandeja para consultar los detalles.").build()).setAndroidConfig(AndroidConfig.builder().setPriority(AndroidConfig.Priority.HIGH).setNotification(AndroidNotification.builder().setChannelId("alumvid_operaciones").build()).build()).putData("screen","notificaciones").build());db.update("UPDATE notificaciones.delivery SET state='ENVIADO',attempts=attempts+1,sent_at=CURRENT_TIMESTAMP,last_error=NULL WHERE id=?",job.get("id"));}
  catch(FirebaseMessagingException ex){var code=ex.getMessagingErrorCode();if(code==MessagingErrorCode.UNREGISTERED){db.update("DELETE FROM notificaciones.device WHERE id=?",job.get("device"));}else db.update("UPDATE notificaciones.delivery SET attempts=attempts+1,next_attempt=CURRENT_TIMESTAMP+interval '5 minutes',last_error=?,state=CASE WHEN attempts>=7 THEN 'FALLIDO' ELSE 'PENDIENTE' END WHERE id=?",code==null?"FCM_ERROR":code.name(),job.get("id"));}
  return true;
 }
}
