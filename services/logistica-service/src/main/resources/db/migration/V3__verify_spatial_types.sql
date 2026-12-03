-- Non-destructive adoption: retain all types, rows, constraints, indexes and extension OIDs.
-- Hibernate connections use currentSchema=logistica,public; this migration verifies physical types.
DO $spatial$
DECLARE
    extension_schema text;
    geometry_oid oid;
    spatial_column record;
    srid integer;
    geometry_type text;
    dimensions integer;
BEGIN
    SELECT n.nspname INTO STRICT extension_schema
    FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='postgis';
    IF extension_schema NOT IN ('public','logistica') THEN
        RAISE EXCEPTION 'Unsupported PostGIS schema %. Review JDBC currentSchema without relocating extension.', extension_schema;
    END IF;
    SELECT t.oid INTO STRICT geometry_oid FROM pg_type t
    JOIN pg_namespace n ON n.oid=t.typnamespace
    WHERE n.nspname=extension_schema AND t.typname='geometry';
    FOR spatial_column IN
        SELECT c.relname,a.attname,a.atttypid,a.atttypmod
        FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
        JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='logistica' AND a.attnum>0 AND NOT a.attisdropped
          AND ((c.relname='despachos' AND a.attname='coordenada_entrega')
            OR (c.relname='pedidos' AND a.attname='coordenada_destino'))
    LOOP
        IF spatial_column.atttypid<>geometry_oid THEN
            RAISE EXCEPTION 'Expected PostGIS geometry for logistica.%.%', spatial_column.relname,spatial_column.attname;
        END IF;
        EXECUTE format('SELECT %I.postgis_typmod_srid($1),%I.postgis_typmod_type($1),%I.postgis_typmod_dims($1)',extension_schema,extension_schema,extension_schema)
            INTO srid,geometry_type,dimensions USING spatial_column.atttypmod;
        IF srid<>4326 OR geometry_type<>'Point' OR dimensions<>2 THEN
            RAISE EXCEPTION 'Expected Point XY SRID 4326 for logistica.%.%; found type %, SRID %, dimensions %. No data was changed.',
                spatial_column.relname,spatial_column.attname,geometry_type,srid,dimensions;
        END IF;
    END LOOP;
    IF (SELECT count(*) FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid
        JOIN pg_namespace n ON n.oid=c.relnamespace
        WHERE n.nspname='logistica' AND a.attnum>0 AND NOT a.attisdropped
          AND ((c.relname='despachos' AND a.attname='coordenada_entrega') OR
               (c.relname='pedidos' AND a.attname='coordenada_destino')))<>2 THEN
        RAISE EXCEPTION 'Missing logistics spatial columns; restore/review schema before deployment.';
    END IF;
END
$spatial$;
