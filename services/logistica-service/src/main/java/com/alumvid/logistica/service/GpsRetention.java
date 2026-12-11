package com.alumvid.logistica.service;
import org.springframework.stereotype.Component;import org.springframework.scheduling.annotation.Scheduled;import org.springframework.jdbc.core.JdbcTemplate;
@Component public class GpsRetention {
 final JdbcTemplate db;GpsRetention(JdbcTemplate d){db=d;}
 @Scheduled(fixedDelay=3600000)public void purge(){db.update("DELETE FROM logistica.gps_observation WHERE id IN (SELECT id FROM logistica.gps_observation WHERE observed_at<CURRENT_TIMESTAMP-interval '365 days' LIMIT 10000)");}
}
