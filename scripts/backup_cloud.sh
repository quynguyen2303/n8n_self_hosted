#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKUP_DIR="${SCRIPT_DIR}/../backups"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_PATH="${BACKUP_DIR}/cloud_${TIMESTAMP}"

# Load env
if [ -f "${SCRIPT_DIR}/../.env" ]; then
  set -a
  source "${SCRIPT_DIR}/../.env"
  set +a
fi

GCP_URL="${GCP_N8N_URL:-}"
API_KEY="${GCP_N8N_API_KEY:-}"

if [ -z "$GCP_URL" ] || [ -z "$API_KEY" ]; then
  echo "Error: GCP_N8N_URL and GCP_N8N_API_KEY must be set in .env"
  exit 1
fi

mkdir -p "$BACKUP_PATH"

echo "Backing up workflows from ${GCP_URL}..."

# Export workflows (with pagination)
CURSOR=""
ALL_WORKFLOWS="[]"
PAGE=1

while true; do
  URL="${GCP_URL}/api/v1/workflows?limit=250"
  if [ -n "$CURSOR" ]; then
    URL="${URL}&cursor=${CURSOR}"
  fi

  RESPONSE=$(curl -sf -H "X-N8N-API-KEY: ${API_KEY}" "$URL")
  PAGE_DATA=$(echo "$RESPONSE" | jq '.data')
  ALL_WORKFLOWS=$(echo "$ALL_WORKFLOWS $PAGE_DATA" | jq -s '.[0] + .[1]')

  NEXT_CURSOR=$(echo "$RESPONSE" | jq -r '.nextCursor // empty')
  if [ -z "$NEXT_CURSOR" ]; then
    break
  fi
  CURSOR="$NEXT_CURSOR"
  PAGE=$((PAGE + 1))
done

echo "$ALL_WORKFLOWS" > "${BACKUP_PATH}/workflows.json"
WORKFLOW_COUNT=$(echo "$ALL_WORKFLOWS" | jq 'length')

# Export tags
TAGS=$(curl -sf -H "X-N8N-API-KEY: ${API_KEY}" "${GCP_URL}/api/v1/tags" | jq '.data // []')
echo "$TAGS" > "${BACKUP_PATH}/tags.json"
TAG_COUNT=$(echo "$TAGS" | jq 'length')

echo "Backup complete:"
echo "  Workflows : ${WORKFLOW_COUNT}"
echo "  Tags      : ${TAG_COUNT}"
echo "  Location  : ${BACKUP_PATH}"
