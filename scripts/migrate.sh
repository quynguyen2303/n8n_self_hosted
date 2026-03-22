#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
EXPORT_DIR="${PROJECT_DIR}/local-files"

# Load env
if [ -f "${PROJECT_DIR}/.env" ]; then
  set -a
  source "${PROJECT_DIR}/.env"
  set +a
fi

# Config from env or args
GCP_URL="${GCP_N8N_URL:-${1:-}}"
GCP_KEY="${GCP_N8N_API_KEY:-${2:-}}"
LOCAL_URL="${LOCAL_N8N_URL:-http://localhost:${N8N_PORT:-5678}}"
LOCAL_KEY="${LOCAL_N8N_API_KEY:-${3:-}}"

if [ -z "$GCP_URL" ] || [ -z "$GCP_KEY" ] || [ -z "$LOCAL_KEY" ]; then
  echo "Usage: $0 [gcp-url] [gcp-api-key] [local-api-key]"
  echo ""
  echo "Or set in .env:"
  echo "  GCP_N8N_URL=https://your-gcp-n8n-url"
  echo "  GCP_N8N_API_KEY=your-gcp-api-key"
  echo "  LOCAL_N8N_API_KEY=your-local-api-key"
  exit 1
fi

# Remove trailing slash from URLs
GCP_URL="${GCP_URL%/}"
LOCAL_URL="${LOCAL_URL%/}"

# Check dependencies
if ! command -v jq &> /dev/null; then
  echo "Error: jq is required. Install with: brew install jq"
  exit 1
fi

echo "=== n8n Migration: GCP -> Local ==="
echo "Source: ${GCP_URL}"
echo "Target: ${LOCAL_URL}"
echo ""

# --- Export from GCP ---

echo ">> Exporting tags from GCP..."
curl -sf -H "X-N8N-API-KEY: ${GCP_KEY}" \
  "${GCP_URL}/api/v1/tags?limit=250" \
  -o "${EXPORT_DIR}/export_tags.json"
TAG_COUNT=$(jq '.data | length' "${EXPORT_DIR}/export_tags.json")
echo "   Found ${TAG_COUNT} tags"

echo ">> Exporting credentials from GCP..."
curl -sf -H "X-N8N-API-KEY: ${GCP_KEY}" \
  "${GCP_URL}/api/v1/credentials?limit=250" \
  -o "${EXPORT_DIR}/export_credentials.json"
CRED_COUNT=$(jq '.data | length' "${EXPORT_DIR}/export_credentials.json")
echo "   Found ${CRED_COUNT} credentials"

echo ">> Exporting workflows from GCP..."
# Handle pagination
CURSOR=""
WORKFLOW_FILE="${EXPORT_DIR}/export_workflows.json"
echo '{"data":[]}' > "$WORKFLOW_FILE"
PAGE=0

while true; do
  PAGE=$((PAGE + 1))
  URL="${GCP_URL}/api/v1/workflows?limit=250"
  if [ -n "$CURSOR" ]; then
    URL="${URL}&cursor=${CURSOR}"
  fi

  RESPONSE=$(curl -sf -H "X-N8N-API-KEY: ${GCP_KEY}" "$URL")
  BATCH_COUNT=$(echo "$RESPONSE" | jq '.data | length')

  if [ "$BATCH_COUNT" -eq 0 ]; then
    break
  fi

  # Merge into main file
  EXISTING=$(cat "$WORKFLOW_FILE")
  echo "$EXISTING" | jq --argjson new "$(echo "$RESPONSE" | jq '.data')" \
    '.data += $new' > "$WORKFLOW_FILE"

  echo "   Page ${PAGE}: fetched ${BATCH_COUNT} workflows"

  # Check for next cursor
  CURSOR=$(echo "$RESPONSE" | jq -r '.nextCursor // empty')
  if [ -z "$CURSOR" ]; then
    break
  fi
done

WF_COUNT=$(jq '.data | length' "$WORKFLOW_FILE")
echo "   Total: ${WF_COUNT} workflows"
echo ""

# --- Import into Local ---

echo ">> Importing tags into local..."
TAGS_IMPORTED=0
for row in $(jq -c '.data[]' "${EXPORT_DIR}/export_tags.json"); do
  NAME=$(echo "$row" | jq -r '.name')
  PAYLOAD=$(echo "$row" | jq '{name}')
  HTTP_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
    -X POST -H "X-N8N-API-KEY: ${LOCAL_KEY}" \
    -H "Content-Type: application/json" \
    -d "$PAYLOAD" \
    "${LOCAL_URL}/api/v1/tags" 2>/dev/null || echo "000")
  if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "201" ]; then
    TAGS_IMPORTED=$((TAGS_IMPORTED + 1))
  else
    echo "   Warning: Failed to import tag '${NAME}' (HTTP ${HTTP_CODE})"
  fi
done
echo "   Imported ${TAGS_IMPORTED}/${TAG_COUNT} tags"

echo ">> Importing workflows into local..."
WF_IMPORTED=0
for row in $(jq -c '.data[]' "$WORKFLOW_FILE"); do
  NAME=$(echo "$row" | jq -r '.name')
  # Remove id and use the rest as payload
  PAYLOAD=$(echo "$row" | jq 'del(.id, .createdAt, .updatedAt)')
  HTTP_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
    -X POST -H "X-N8N-API-KEY: ${LOCAL_KEY}" \
    -H "Content-Type: application/json" \
    -d "$PAYLOAD" \
    "${LOCAL_URL}/api/v1/workflows" 2>/dev/null || echo "000")
  if [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "201" ]; then
    WF_IMPORTED=$((WF_IMPORTED + 1))
  else
    echo "   Warning: Failed to import workflow '${NAME}' (HTTP ${HTTP_CODE})"
  fi
done
echo "   Imported ${WF_IMPORTED}/${WF_COUNT} workflows"

echo ""
echo "=== Migration Complete ==="
echo "Tags:        ${TAGS_IMPORTED}/${TAG_COUNT}"
echo "Workflows:   ${WF_IMPORTED}/${WF_COUNT}"
echo "Credentials: Exported to ${EXPORT_DIR}/export_credentials.json (manual import may be needed)"
echo ""
echo "Note: Credentials require the same N8N_ENCRYPTION_KEY on both instances."
echo "      Check your workflows at ${LOCAL_URL}"
