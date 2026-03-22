#!/usr/bin/env bash
set -euo pipefail

if [ $# -eq 0 ]; then
  echo "Usage: $0 <backup-file.sql.gz>"
  exit 1
fi

BACKUP_FILE="$1"

if [ ! -f "$BACKUP_FILE" ]; then
  echo "Error: Backup file not found: $BACKUP_FILE"
  exit 1
fi

# Load env
if [ -f "$(dirname "$0")/../.env" ]; then
  set -a
  source "$(dirname "$0")/../.env"
  set +a
fi

DB_HOST="${DB_POSTGRESDB_HOST:-localhost}"
DB_PORT="${DB_POSTGRESDB_PORT:-5432}"
DB_USER="${DB_POSTGRESDB_USER:-${POSTGRES_USER:-n8n}}"
DB_NAME="${POSTGRES_DB:-n8n}"

echo "WARNING: This will overwrite the database ${DB_NAME} on ${DB_HOST}:${DB_PORT}"
read -rp "Continue? (y/N): " confirm
if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
  echo "Aborted."
  exit 0
fi

echo "Restoring from: ${BACKUP_FILE}..."

if [ "$DB_HOST" = "postgres" ] || [ "$DB_HOST" = "localhost" ]; then
  gunzip -c "$BACKUP_FILE" | docker compose exec -T postgres psql -U "$DB_USER" -d "$DB_NAME"
else
  PGPASSWORD="${DB_POSTGRESDB_PASSWORD:-${POSTGRES_PASSWORD}}" \
    gunzip -c "$BACKUP_FILE" | psql -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" -d "$DB_NAME"
fi

echo "Restore complete."
