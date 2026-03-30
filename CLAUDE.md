# n8n Local Server

Local n8n instance designed to run as a worker alongside a main n8n instance on Google Cloud VM using queue mode.

## Architecture

```
LOCAL (this project)              GOOGLE CLOUD VM
├── n8n worker (queue mode)  <──> PostgreSQL
├── Redis (local dev only)   <──> Redis
└── PostgreSQL (local dev)   <──> n8n main instance (UI + webhooks)
```

Two modes:
- **Local dev**: Fully self-contained with local Postgres + Redis via Docker Compose
- **Production worker**: Connects to GCP-hosted Postgres + Redis over SSH tunnel / VPN

## Commands

- Start all services: `docker compose up -d`
- Start local dev mode: `docker compose --profile local up -d`
- Start as remote worker only: `docker compose --profile worker up -d`
- Stop: `docker compose down`
- View logs: `docker compose logs -f n8n`
- Scale workers: `docker compose up -d --scale n8n-worker=3`
- Backup DB: `./scripts/backup.sh`
- Backup cloud n8n workflows: `./scripts/backup_cloud.sh`
- Restore DB: `./scripts/restore.sh <backup-file>`
- Migrate from GCP: `./scripts/migrate.sh`

## Environment

- Copy `.env.example` to `.env` and fill in values before starting
- IMPORTANT: `N8N_ENCRYPTION_KEY` must match the GCP instance exactly -- credentials will be unreadable otherwise
- Never commit `.env` -- it contains secrets

## Code Conventions

- Shell scripts use `#!/usr/bin/env bash` and `set -euo pipefail`
- Docker Compose uses YAML anchors (`x-shared`) to reduce duplication
- Environment variables use `_FILE` suffix pattern for Docker secrets when possible

## Gotchas

- Queue mode requires PostgreSQL -- SQLite is not supported
- Binary data storage must use S3/MinIO in queue mode, not filesystem
- `N8N_SECURE_COOKIE=false` is required when accessing via `localhost` without HTTPS
- The `--tunnel` flag is for development only, never use in production
- All n8n instances sharing a database MUST use the same `N8N_ENCRYPTION_KEY`
