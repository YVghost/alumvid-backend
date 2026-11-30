#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
backup_file="${1:?Usage: restore.sh file.dump}"
[[ -f "$backup_file" ]] || { echo "Backup not found" >&2; exit 1; }
[[ -f "$backup_file.sha256" ]] && (cd -- "$(dirname -- "$backup_file")" && sha256sum --check "$(basename -- "$backup_file").sha256")
compose exec -T postgres-postgis pg_restore --list < "$backup_file" >/dev/null
read -r -p 'This overwrites database objects. Stop writers and confirm a fresh backup exists. Type RESTORE ALUMVID: ' confirm
[[ "$confirm" == 'RESTORE ALUMVID' ]] || { echo 'Cancelled'; exit 1; }
compose exec -T postgres-postgis sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner --exit-on-error --single-transaction' < "$backup_file"
echo 'Restore completed. Validate migrations and application before resuming writes.'
