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

echo "== 1/6  TLS/mTLS material =="
./vault/gen-tls.sh

echo "== 2/6  Vault up =="
docker compose -f vault/docker-compose.yml up -d

echo "== 3/6  Vault bootstrap (init / unseal / seed secret/wazuh) =="
./vault/bootstrap.sh

echo "== 4/6  Fetch secrets from Vault into the environment (no .env written) =="
set -a
# shellcheck disable=SC1091
source wazuh-server/stack.conf          # non-secret: SERVER_LAN_IP, DASHBOARD_BIND
set +a
eval "$(./wazuh-server/fetch-secrets-vault.sh)"
export INDEXER_PASSWORD API_PASSWORD DASHBOARD_PASSWORD ENROLLMENT_PASSWORD \
       SERVER_LAN_IP DASHBOARD_BIND

echo "== 5/6  Wazuh setup + up =="
./wazuh-server/setup-wazuh.sh
wz() {
  BLUE_TEAM_DIR="$(cd wazuh-server && pwd)" docker compose \
    --project-directory wazuh-server/upstream/single-node \
    -f wazuh-server/upstream/single-node/docker-compose.yml \
    -f wazuh-server/hardening.override.yml "$@"
}
CHANGED="wazuh-server/upstream/single-node/config/.certs-changed"
if [[ -f "$CHANGED" ]]; then
  echo "Indexer/dashboard certs were (re)generated - force-recreating Wazuh containers."
  wz up -d --force-recreate && rm -f "$CHANGED"
else
  wz up -d
fi

echo "== 6/6  Apply Vault passwords to the live indexer (securityadmin) =="
# internal_users.yml is only read when the security index is first created, so
# push it explicitly: makes re-runs and 'make rotate-secrets' take effect.
# Idempotent; uses the indexer's admin client cert (no password involved).
echo "Waiting for the indexer API ..."
for i in $(seq 1 60); do
  code="$(curl -sk -o /dev/null -w '%{http_code}' https://127.0.0.1:9200 || true)"
  [[ "$code" == 401 || "$code" == 200 ]] && break
  sleep 5
  [[ "$i" == 60 ]] && { echo "indexer did not come up on 127.0.0.1:9200" >&2; exit 1; }
done
SA_OUT="$(wz exec -T wazuh.indexer bash -c '
  D=/usr/share/wazuh-indexer
  export JAVA_HOME=$D/jdk
  bash $D/plugins/opensearch-security/tools/securityadmin.sh \
    -f $D/opensearch-security/internal_users.yml -t internalusers \
    -nhnv -icl -p 9200 \
    -cacert $D/certs/root-ca.pem -cert $D/certs/admin.pem -key $D/certs/admin-key.pem' 2>&1 || true)"
if grep -q "Done with success" <<<"$SA_OUT"; then
  echo "Indexer users updated from Vault."
else
  echo "$SA_OUT" | tail -20 >&2; echo "ERROR: securityadmin failed" >&2; exit 1
fi

echo
echo "Stack is UP."
echo "  Dashboard : https://127.0.0.1  (reach via Twingate / SSH tunnel; user: admin)"
echo "  Manager   : 1514/1515 on ${SERVER_LAN_IP} (agents connect here over the tailnet)"
echo "  Secrets   : in Vault only (secret/wazuh); nothing sensitive on disk as plaintext."
