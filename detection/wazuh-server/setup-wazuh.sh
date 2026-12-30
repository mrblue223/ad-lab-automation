#!/usr/bin/env bash
#
# setup-wazuh.sh - prepare the official wazuh-docker single-node stack and sync
# the indexer password hash. Secrets come from the ENVIRONMENT (injected from
# Vault by up.sh); nothing is read from a plaintext .env. Idempotent.
#
# Steps:
#   1. require secrets in the environment (from Vault via up.sh)
#   2. clone upstream wazuh-docker at a pinned tag (if not already present)
#   3. ensure host vm.max_map_count (OpenSearch requirement)
#   4. generate the indexer/dashboard TLS certs via upstream's tool
#   5. sync the indexer 'admin' password hash to match INDEXER_PASSWORD
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

WAZUH_DOCKER_TAG="${WAZUH_DOCKER_TAG:-v4.11.1}"
UPSTREAM_DIR="upstream"
SINGLE="${UPSTREAM_DIR}/single-node"

# ---- 1. secrets present in the environment? ----------------------------------
# These are exported by up.sh after fetching them from Vault. Run via make up,
# not standalone.
: "${INDEXER_PASSWORD:?not in env - run make up, which fetches secrets from Vault}"
: "${API_PASSWORD:?API_PASSWORD not in env}"
: "${DASHBOARD_PASSWORD:?DASHBOARD_PASSWORD not in env}"
: "${ENROLLMENT_PASSWORD:?ENROLLMENT_PASSWORD not in env}"

command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }

# ---- 2. upstream (pinned) -----------------------------------------------------
if [[ ! -d "$SINGLE" ]]; then
  echo "Cloning wazuh-docker $WAZUH_DOCKER_TAG ..."
  git clone --depth 1 --branch "$WAZUH_DOCKER_TAG" \
    https://github.com/wazuh/wazuh-docker.git "$UPSTREAM_DIR"
else
  echo "Upstream already present ($SINGLE)"
fi

# ---- 3. kernel param for OpenSearch ------------------------------------------
CUR_MMC="$(sysctl -n vm.max_map_count 2>/dev/null || echo 0)"
if [[ "$CUR_MMC" -lt 262144 ]]; then
  echo "Setting vm.max_map_count=262144 (needs sudo; persists via sysctl.d)"
  echo 'vm.max_map_count=262144' | sudo tee /etc/sysctl.d/99-wazuh.conf >/dev/null
  sudo sysctl -p /etc/sysctl.d/99-wazuh.conf
fi

# ---- 4. TLS certs (upstream generator) ---------------------------------------
if [[ ! -f "${SINGLE}/config/wazuh_indexer_ssl_certs/root-ca.pem" ]]; then
  echo "Generating indexer/dashboard TLS certs ..."
  ( cd "$SINGLE" && docker compose -f generate-indexer-certs.yml run --rm generator )
else
  echo "TLS certs already generated"
fi

# ---- 5. sync indexer admin hash to INDEXER_PASSWORD --------------------------
# Upstream ships internal_users.yml with a hash for the default password. We
# replace the 'admin' hash with a bcrypt hash of OUR Vault password so the env
# password and the indexer security config agree.
IU="${SINGLE}/config/wazuh_indexer/internal_users.yml"
if [[ -f "$IU" ]]; then
  echo "Hashing INDEXER_PASSWORD for the indexer 'admin' user ..."
  HASH="$(docker run --rm -i wazuh/wazuh-indexer:"${WAZUH_DOCKER_TAG#v}" \
            bash -lc 'exec /usr/share/wazuh-indexer/plugins/opensearch-security/tools/hash.sh -p "$1"' _ "$INDEXER_PASSWORD" \
          2>/dev/null | tail -n1 | tr -d '\r')"
  if [[ -n "$HASH" ]]; then
    cp "$IU" "${IU}.bak.$(date +%s)"
    python3 - "$IU" "$HASH" <<'PY'
import sys, re
path, newhash = sys.argv[1], sys.argv[2]
txt = open(path).read()
txt = re.sub(r'(admin:\s*\n(?:\s+.*\n)*?\s*hash:\s*)"[^"]*"',
             r'\1"%s"' % newhash, txt, count=1)
open(path, 'w').write(txt)
print("internal_users.yml admin hash updated")
PY
  else
    echo "WARN: could not compute hash automatically; set it manually in $IU" >&2
  fi
fi

echo
echo "Setup complete."
