-- Runs before immutable V1 on new databases; IF NOT EXISTS preserves existing extension objects.
-- Never relocate an installed PostGIS extension: 3.4 is not relocatable.
CREATE SCHEMA IF NOT EXISTS public;
CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA public;
-- Flyway sets its own default schema; keep spatial types/functions visible for historical SQL.
SET search_path TO logistica, public;
