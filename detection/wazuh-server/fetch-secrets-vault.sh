#!/usr/bin/env bash
#
# fetch-secrets-vault.sh - log in to Vault with the Wazuh AppRole over mTLS,
# read secret/wazuh, and PRINT export lines. Nothing is written to disk.
# Usage (from the orchestrator):   eval "$(./wazuh-server/fetch-secrets-vault.sh)"
#
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APPROLE_ENV="${ROOT}/vault/.secrets/approle.env"
C="det-vault"

[[ -f "$APPROLE_ENV" ]] || { echo "# approle.env missing - run vault bootstrap first" >&2; exit 1; }
# shellcheck disable=SC1090
source "$APPROLE_ENV"

vx() {
  docker exec -i \
    -e VAULT_ADDR=https://127.0.0.1:8200 \
    -e VAULT_CACERT=/vault/tls/ca.crt \
    -e VAULT_CLIENT_CERT=/vault/tls/vault-client.crt \
    -e VAULT_CLIENT_KEY=/vault/tls/vault-client.key \
    ${VAULT_TOKEN:+-e VAULT_TOKEN=$VAULT_TOKEN} \
    "$C" vault "$@"
}
# -c, NOT a heredoc: `python3 - <<PY` makes the heredoc stdin, so piped JSON is lost.
jget() { python3 -c '
import sys, json
d = json.load(sys.stdin)
for k in sys.argv[1:]:
    d = d[int(k)] if isinstance(d, list) else d[k]
print(d)
' "$@"; }

# AppRole login (mTLS carries the client cert; AppRole carries the app identity)
TOKEN="$(vx write -format=json auth/approle/login \
          role_id="$WAZUH_VAULT_ROLE_ID" secret_id="$WAZUH_VAULT_SECRET_ID" | jget auth client_token)"
export VAULT_TOKEN="$TOKEN"

DATA="$(vx kv get -format=json secret/wazuh)"
INDEXER="$(printf '%s' "$DATA" | jget data data indexer_password)"
API="$(printf '%s' "$DATA" | jget data data api_password)"
DASH="$(printf '%s' "$DATA" | jget data data dashboard_password)"
ENROLL="$(printf '%s' "$DATA" | jget data data enrollment_password)"

# Emit export lines for the orchestrator to eval into the compose environment.
printf "export INDEXER_PASSWORD=%q\n"    "$INDEXER"
printf "export API_PASSWORD=%q\n"        "$API"
printf "export DASHBOARD_PASSWORD=%q\n"  "$DASH"
printf "export ENROLLMENT_PASSWORD=%q\n" "$ENROLL"
