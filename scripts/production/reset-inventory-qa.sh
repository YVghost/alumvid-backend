#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
sql_file="${1:?Usage: reset-inventory-qa.sh inventory.local.sql [--apply]}"
[[ -f "$sql_file" ]] || { echo 'SQL file missing' >&2; exit 1; }
[[ -n "${PRODUCTION_PROJECT_NAME:-}" ]] || { echo 'Set original Coolify PRODUCTION_PROJECT_NAME' >&2; exit 1; }
sha256sum "$sql_file"
if [[ "${2:-}" != --apply ]]; then
  echo 'Plan only: preserves usuarios; resets inventory, scraps, orders, logistics and spaces.'
  echo 'No database change. Review the SQL, then use --apply with EXPECTED_SQL_SHA256.'
  exit 0
fi
[[ -n "${EXPECTED_SQL_SHA256:-}" ]] || { echo 'Missing EXPECTED_SQL_SHA256' >&2; exit 1; }
actual="$(sha256sum "$sql_file" | cut -d ' ' -f 1)"
[[ "$actual" == "$EXPECTED_SQL_SHA256" ]] || { echo 'SQL checksum mismatch' >&2; exit 1; }
compose config --quiet
mapfile -t writers < <(compose ps --status running --services | grep -v '^postgres-postgis$' || true)
resume() { if ((${#writers[@]})); then compose start "${writers[@]}"; fi; }
trap resume EXIT
if ((${#writers[@]})); then compose stop "${writers[@]}"; fi
# Backup after stopping writers, before the reset. Failure aborts without applying SQL.
bash "$TASK_ROOT/scripts/production/backup.sh" "${QA_BACKUP_DIR:-$TASK_ROOT/backups}"
compose exec -T postgres-postgis sh -c 'psql -X -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1' < "$sql_file"
echo 'Transactional QA reset completed. Validate users, products and piece totals before testing.'
