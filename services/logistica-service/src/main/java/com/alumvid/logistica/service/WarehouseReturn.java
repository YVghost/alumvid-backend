package com.alumvid.logistica.service;
import java.util.*;import org.springframework.stereotype.Component;import org.springframework.jdbc.core.JdbcTemplate;import org.springframework.beans.factory.annotation.Value;
@Component
public class WarehouseReturn {
 final JdbcTemplate db;final boolean required;
 public WarehouseReturn(JdbcTemplate d,@Value("${app.require-warehouse-return:false}")boolean r){db=d;required=r;}
 public boolean allows(UUID route){
  if(!required)return true;
  if(!Boolean.TRUE.equals(db.queryForObject("SELECT to_regclass('ubicaciones.warehouse_settings') IS NOT NULL",Boolean.class)))return false;
  var rows=db.queryForList("SELECT w.latitude AS target_lat,w.longitude AS target_lon,w.return_radius_m,g.latitude,g.longitude,g.accuracy_m FROM ubicaciones.warehouse_settings w JOIN LATERAL(SELECT latitude,longitude,accuracy_m FROM logistica.gps_observation WHERE route_id=? AND observed_at>=CURRENT_TIMESTAMP-interval '60 seconds' AND observed_at<=CURRENT_TIMESTAMP+interval '5 seconds' ORDER BY observed_at DESC LIMIT 1) g ON true WHERE w.id=1 AND w.latitude IS NOT NULL AND w.longitude IS NOT NULL",route);
  if(rows.isEmpty())return false;var r=rows.getFirst();double distance=distance(n(r,"target_lat"),n(r,"target_lon"),n(r,"latitude"),n(r,"longitude"));return distance+n(r,"accuracy_m")<=n(r,"return_radius_m");
 }
 static double n(Map<String,Object> m,String k){return ((Number)m.get(k)).doubleValue();}
 public static double distance(double a,double b,double c,double d){double lat=Math.toRadians(c-a),lon=Math.toRadians(d-b);double h=Math.sin(lat/2)*Math.sin(lat/2)+Math.cos(Math.toRadians(a))*Math.cos(Math.toRadians(c))*Math.sin(lon/2)*Math.sin(lon/2);return 6371000*2*Math.atan2(Math.sqrt(h),Math.sqrt(Math.max(0,1-h)));}
}
