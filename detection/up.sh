#!/usr/bin/env bash
#
# up.sh - ONE-CLICK bring-up of the whole detection stack:
#   Vault (TLS/mTLS) -> bootstrap/seed secrets -> Wazuh (secrets injected from
#   Vault at runtime, no .env). Idempotent: safe to re-run.
#
set -euo pipefail
DET="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DET"

command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }

echo "== 1/5  TLS/mTLS material =="
./vault/gen-tls.sh

echo "== 2/5  Vault up =="
docker compose -f vault/docker-compose.yml up -d

echo "== 3/5  Vault bootstrap (init / unseal / seed secret/wazuh) =="
./vault/bootstrap.sh

echo "== 4/5  Fetch secrets from Vault into the environment (no .env written) =="
set -a
# shellcheck disable=SC1091
source wazuh-server/stack.conf          # non-secret: SERVER_LAN_IP, DASHBOARD_BIND
set +a
eval "$(./wazuh-server/fetch-secrets-vault.sh)"
export INDEXER_PASSWORD API_PASSWORD DASHBOARD_PASSWORD ENROLLMENT_PASSWORD \
       SERVER_LAN_IP DASHBOARD_BIND

echo "== 5/5  Wazuh setup + up =="
./wazuh-server/setup-wazuh.sh
BLUE_TEAM_DIR="$(cd wazuh-server && pwd)" docker compose \
  --project-directory wazuh-server/upstream/single-node \
  -f wazuh-server/upstream/single-node/docker-compose.yml \
  -f wazuh-server/hardening.override.yml up -d

echo
echo "Stack is UP."
echo "  Dashboard : https://127.0.0.1  (reach via Twingate / SSH tunnel; user: admin)"
echo "  Manager   : 1514/1515 on ${SERVER_LAN_IP} (agents connect here over the tailnet)"
echo "  Secrets   : in Vault only (secret/wazuh); nothing sensitive on disk as plaintext."
