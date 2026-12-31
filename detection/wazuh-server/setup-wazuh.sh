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
# The generator leaves wazuh_indexer_ssl_certs/ root-owned and mode 0500, so we
# can't test for files inside it (that check was always false -> a NEW CA on
# every `make up`). Track success with a stamp we can see instead.
CERT_STAMP="${SINGLE}/config/.indexer-certs-generated"
if [[ ! -f "$CERT_STAMP" ]]; then
  echo "Generating indexer/dashboard TLS certs ..."
  ( cd "$SINGLE" && docker compose -f generate-indexer-certs.yml run --rm generator )
  touch "$CERT_STAMP"
  # New certs: running containers still hold the OLD files (file bind mounts pin
  # the inode), so tell up.sh to force-recreate or TLS won't chain (PKIX errors).
  touch "${SINGLE}/config/.certs-changed"
else
  echo "TLS certs already generated"
fi

# ---- 5. sync indexer user hashes to the Vault passwords ------------------------
# Upstream ships internal_users.yml with hashes of the demo passwords. Replace:
#   admin        <- INDEXER_PASSWORD   (manager/filebeat + dashboard admin login)
#   kibanaserver <- DASHBOARD_PASSWORD (the dashboard's own service account)
# NOTE: the indexer only reads this file when it FIRST creates its security
# index. up.sh pushes it to the live cluster with securityadmin.sh afterwards,
# so changes and `make rotate-secrets` actually take effect.
IU="${SINGLE}/config/wazuh_indexer/internal_users.yml"
hash_pw() {
  docker run --rm wazuh/wazuh-indexer:"${WAZUH_DOCKER_TAG#v}" \
    bash -c 'exec /usr/share/wazuh-indexer/plugins/opensearch-security/tools/hash.sh -p "$1"' _ "$1" \
    2>/dev/null | tail -n1 | tr -d '\r'
}
if [[ -f "$IU" ]]; then
  echo "Hashing Vault passwords for indexer users admin + kibanaserver ..."
  ADMIN_HASH="$(hash_pw "$INDEXER_PASSWORD")"
  KS_HASH="$(hash_pw "$DASHBOARD_PASSWORD")"
  if [[ "$ADMIN_HASH" == '$2'* && "$KS_HASH" == '$2'* ]]; then
    python3 - "$IU" "$ADMIN_HASH" "$KS_HASH" <<'PY'
import sys, re
path, admin_h, ks_h = sys.argv[1:4]
txt = open(path).read()
for user, h in (("admin", admin_h), ("kibanaserver", ks_h)):
    txt, n = re.subn(r'(^%s:\s*\n(?:[ \t]+.*\n)*?[ \t]+hash:\s*)"[^"]*"' % user,
                     lambda m: m.group(1) + '"%s"' % h, txt, count=1, flags=re.M)
    if n != 1:
        sys.exit("could not find %s hash in %s" % (user, path))
open(path, 'w').write(txt)
print("internal_users.yml: admin + kibanaserver hashes updated")
PY
  else
    echo "ERROR: could not compute bcrypt hashes (hash.sh failed)" >&2; exit 1
  fi
fi

echo
echo "Setup complete."
