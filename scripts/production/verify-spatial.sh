#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
compose exec -T postgres-postgis sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1' < "$TASK_ROOT/scripts/production/verify-spatial.sql"
echo 'This verifies SQL, not the application connection. Confirm logistics health and Hibernate validate in its logs.'
