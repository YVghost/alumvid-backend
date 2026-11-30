#!/usr/bin/env bash
set -euo pipefail
TASK_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
TASK_ENV="${PRODUCTION_ENV_FILE:-$TASK_ROOT/.env.production}"
[[ -f "$TASK_ENV" ]] || { echo "Missing production env file" >&2; exit 1; }
# Select the original Coolify project; backup/restore use the service, never a hardcoded volume.
compose() {
  local args=(--env-file "$TASK_ENV" -f "$TASK_ROOT/compose.prod.yaml")
  if [[ -n "${PRODUCTION_PROJECT_NAME:-}" ]]; then args+=(-p "$PRODUCTION_PROJECT_NAME"); fi
  docker compose "${args[@]}" "$@"
}
