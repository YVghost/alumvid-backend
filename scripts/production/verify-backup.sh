#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "$0")/common.sh"
backup_file="${1:?Usage: verify-backup.sh file.dump}"
(cd -- "$(dirname -- "$backup_file")" && sha256sum --check "$(basename -- "$backup_file").sha256")
compose exec -T postgres-postgis pg_restore --list < "$backup_file" >/dev/null
echo 'Checksum and archive structure valid. A full recovery test requires an isolated database; see docs/DEPLOYMENT.md.'
