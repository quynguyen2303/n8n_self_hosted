#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="$(cd "$(dirname "$0")/../backups" && pwd)"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/n8n_backup_${TIMESTAMP}.sql.gz"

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

echo "Backing up database ${DB_NAME} on ${DB_HOST}:${DB_PORT}..."

if [ "$DB_HOST" = "postgres" ] || [ "$DB_HOST" = "localhost" ]; then
  # Local Docker postgres
  docker compose exec -T postgres pg_dump -U "$DB_USER" "$DB_NAME" | gzip > "$BACKUP_FILE"
else
  # Remote postgres
  PGPASSWORD="${DB_POSTGRESDB_PASSWORD:-${POSTGRES_PASSWORD}}" \
    pg_dump -h "$DB_HOST" -p "$DB_PORT" -U "$DB_USER" "$DB_NAME" | gzip > "$BACKUP_FILE"
fi

echo "Backup saved to: ${BACKUP_FILE}"
echo "Size: $(du -h "$BACKUP_FILE" | cut -f1)"
