package com.alumvid.usuarios;
@org.springframework.context.annotation.Configuration
@org.springframework.context.annotation.Profile("prod")
public class ProductionSettings {
    public ProductionSettings(org.springframework.core.env.Environment env) {
        for (String key : java.util.List.of("DB_HOST","DB_NAME","DB_USER","DB_PASSWORD","CORS_ALLOWED_ORIGINS","JWT_SECRET","MASTER_IDENTIFICATION","MASTER_NAME","MASTER_PASSWORD")) {
            String value=env.getProperty(key);
            if(value==null || value.isBlank())throw new IllegalArgumentException("Missing production variable: "+key);
            if((key.equals("JWT_SECRET") && value.length()<32) || (key.endsWith("PASSWORD") && value.length()<12))throw new IllegalArgumentException("Production secret too short: "+key);
        }
        String cors=env.getProperty("CORS_ALLOWED_ORIGINS","");
        if(cors.contains("*") || java.util.Arrays.stream(cors.split(",")).anyMatch(o->!o.trim().startsWith("https://")))throw new IllegalArgumentException("Production CORS requires explicit HTTPS origins");
    }
}
