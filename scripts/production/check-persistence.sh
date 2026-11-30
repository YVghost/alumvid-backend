#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
compose ps
postgres_id="$(compose ps -q postgres-postgis)"
[[ -n "$postgres_id" ]] || { echo 'PostGIS is not running in the selected Compose project' >&2; exit 1; }
echo 'Actual PostgreSQL data mount (Coolify may prefix the volume name):'
docker inspect --format '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Type}} {{.Name}} {{.Source}}{{end}}{{end}}' "$postgres_id"
compose exec -T postgres-postgis sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -c "SELECT current_database(), postgis_version();" -c "SELECT schemaname, relname, n_live_tup FROM pg_stat_user_tables ORDER BY 1,2;"'
echo 'Record these results, take backup, restart the stack without deleting volumes, and run again.'
