#!/usr/bin/env bash
#
# down.sh - tear the stack down. Default keeps the Vault data volume (secrets
# survive). Pass --destroy to also drop Vault's volume + the generated certs/
# init material (full reset; next up starts fresh).
#
set -euo pipefail
DET="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DET"
DESTROY="no"; [[ "${1:-}" == "--destroy" ]] && DESTROY="yes"

echo "Stopping Wazuh ..."
if [[ -d wazuh-server/upstream/single-node ]]; then
  BLUE_TEAM_DIR="$(cd wazuh-server && pwd)" docker compose \
    --project-directory wazuh-server/upstream/single-node \
    -f wazuh-server/upstream/single-node/docker-compose.yml \
    -f wazuh-server/hardening.override.yml down $([[ "$DESTROY" == yes ]] && echo --volumes) || true
fi

echo "Stopping Vault ..."
docker compose -f vault/docker-compose.yml down $([[ "$DESTROY" == yes ]] && echo --volumes) || true

if [[ "$DESTROY" == "yes" ]]; then
  echo "Destroy: removing generated TLS + Vault init/approle material ..."
  rm -rf vault/tls vault/.secrets
  echo "Full reset done. Next 'make up' re-initialises Vault with fresh secrets."
else
  echo "Stack down. Vault data volume kept (secrets preserved). Use 'make destroy' for a full reset."
fi
