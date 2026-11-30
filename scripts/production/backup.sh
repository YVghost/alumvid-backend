#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
umask 077
backup_dir="${1:-$TASK_ROOT/backups}"
mkdir -p -- "$backup_dir"
backup_file="$backup_dir/alumvid-$(date -u +%Y%m%dT%H%M%SZ).dump"
compose exec -T postgres-postgis sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --format=custom' > "$backup_file.partial"
mv -- "$backup_file.partial" "$backup_file"
(cd -- "$backup_dir" && sha256sum "$(basename -- "$backup_file")" > "$(basename -- "$backup_file").sha256")
compose exec -T postgres-postgis pg_restore --list < "$backup_file" >/dev/null
echo "Backup verified structurally: $backup_file. Copy it encrypted outside the VPS."
