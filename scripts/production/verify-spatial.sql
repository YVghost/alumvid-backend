-- Read-only checks; session-local search_path is not a global database/role change.
BEGIN READ ONLY;
SET LOCAL search_path TO logistica, public;
SELECT version(), postgis_full_version();
SELECT e.extname,e.extversion,n.nspname AS extension_schema,e.extrelocatable
FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='postgis';
SELECT current_setting('search_path') AS verification_session_path;
SELECT c.relname,a.attname,format_type(a.atttypid,a.atttypmod) AS physical_type,
       postgis_typmod_type(a.atttypmod) AS geometry_type,postgis_typmod_srid(a.atttypmod) AS srid,
       postgis_typmod_dims(a.atttypmod) AS dimensions
FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='logistica' AND a.attnum>0 AND NOT a.attisdropped
AND ((c.relname='despachos' AND a.attname='coordenada_entrega') OR (c.relname='pedidos' AND a.attname='coordenada_destino'));
SELECT count(*) AS deliveries, count(coordenada_entrega) AS located_deliveries,
       count(*) FILTER (WHERE coordenada_entrega IS NOT NULL AND (ST_SRID(coordenada_entrega)<>4326 OR GeometryType(coordenada_entrega)<>'POINT' OR ST_NDims(coordenada_entrega)<>2)) AS invalid_geometries
FROM logistica.despachos;
SELECT indexname,indexdef FROM pg_indexes WHERE schemaname='logistica' AND tablename IN ('despachos','pedidos');
SELECT conname,pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid IN ('logistica.despachos'::regclass,'logistica.pedidos'::regclass) ORDER BY conname;
SELECT ST_Distance(ST_SetSRID(ST_MakePoint(-78.5,-0.2),4326)::geography,
                   ST_SetSRID(ST_MakePoint(-78.5001,-0.2001),4326)::geography) AS sample_meters,
       ST_DWithin(ST_SetSRID(ST_MakePoint(-78.5,-0.2),4326)::geography,
                  ST_SetSRID(ST_MakePoint(-78.5001,-0.2001),4326)::geography,100) AS within_100_meters;
SELECT version,description,success FROM logistica.flyway_schema_history ORDER BY installed_rank;
ROLLBACK;
