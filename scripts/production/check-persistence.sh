#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
compose ps
compose exec -T postgres-postgis sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -c "SELECT current_database(), postgis_version();" -c "SELECT schemaname, relname, n_live_tup FROM pg_stat_user_tables ORDER BY 1,2;"'
echo 'Record these results, take backup, restart the stack without deleting volumes, and run again.'
