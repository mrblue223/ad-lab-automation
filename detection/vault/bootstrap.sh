#!/usr/bin/env bash
#
# bootstrap.sh - initialise + unseal Vault, enable KV v2, create the Wazuh
# AppRole, and seed secret/wazuh with freshly generated secrets. Idempotent:
# safe to run on every `make up`. All Vault calls go over mTLS (client cert).
#
# Vault's CLI runs INSIDE the container (no vault binary needed on the host).
# init keys + AppRole creds are captured to vault/.secrets/ (0600, gitignored) -
# the ONE secret-zero on disk, which is what makes "1-click up" possible.
#
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEC="${DIR}/.secrets"; mkdir -p "$SEC"; chmod 700 "$SEC"
INIT_JSON="${SEC}/init.json"
APPROLE_ENV="${SEC}/approle.env"
C="det-vault"            # container name (matches docker-compose)

# vx = run the container's vault CLI with mTLS client cert
vx() {
  docker exec -i \
    -e VAULT_ADDR=https://127.0.0.1:8200 \
    -e VAULT_CACERT=/vault/tls/ca.crt \
    -e VAULT_CLIENT_CERT=/vault/tls/vault-client.crt \
    -e VAULT_CLIENT_KEY=/vault/tls/vault-client.key \
    ${VAULT_TOKEN:+-e VAULT_TOKEN=$VAULT_TOKEN} \
    "$C" vault "$@"
}
# tiny JSON reader (no jq dependency). Uses -c, NOT a heredoc: `python3 - <<PY`
# makes the heredoc python's stdin, so the piped JSON would never be read.
jget() { python3 -c '
import sys, json
d = json.load(sys.stdin)
for k in sys.argv[1:]:
    d = d[int(k)] if isinstance(d, list) else d[k]
print(str(d).lower() if isinstance(d, bool) else d)
' "$@"; }
# `vault status` exits 2 when sealed/uninitialised; under pipefail that would fail
# any pipeline it feeds. Swallow the code - callers judge by the JSON instead.
vstatus() { vx status -format=json 2>/dev/null || true; }
gen() { "${DIR}/genpass.sh"; }   # meets the Wazuh API password policy

# ---- wait for the Vault API to answer ---------------------------------------
echo "Waiting for Vault to respond ..."
# `vault status` exits 2 when sealed/uninitialised, so don't trust the exit code:
# wait until it returns parseable JSON (i.e. the TLS listener really answered).
for i in $(seq 1 30); do
  if vstatus | jget initialized >/dev/null 2>&1; then break; fi
  sleep 2
  [ "$i" = 30 ] && { echo "Vault did not come up" >&2; exit 1; }
done

# ---- initialise (once) -------------------------------------------------------
INITED="$(vstatus | jget initialized 2>/dev/null || true)"
if [[ "$INITED" != "true" ]]; then
  # Never clobber an existing unseal key: it is the only copy.
  [[ -s "$INIT_JSON" ]] && { echo "ERROR: Vault reports uninitialised but $INIT_JSON exists - refusing to overwrite. Inspect, or 'make destroy'." >&2; exit 1; }
  echo "Initialising Vault (1 key share - lab)..."
  umask 077
  # Write to a temp file and move only on success, so a failed init leaves no
  # empty/garbage init.json behind.
  vx operator init -key-shares=1 -key-threshold=1 -format=json > "${INIT_JSON}.tmp"
  mv "${INIT_JSON}.tmp" "$INIT_JSON"
  chmod 600 "$INIT_JSON"
else
  echo "Vault already initialised."
  [[ -f "$INIT_JSON" ]] || { echo "ERROR: Vault is initialised but $INIT_JSON is missing - cannot unseal." >&2; exit 1; }
fi

UNSEAL_KEY="$(jget unseal_keys_b64 0 < "$INIT_JSON")"
ROOT_TOKEN="$(jget root_token < "$INIT_JSON")"

# ---- unseal ------------------------------------------------------------------
SEALED="$(vstatus | jget sealed 2>/dev/null || true)"
if [[ "$SEALED" != "false" ]]; then
  echo "Unsealing ..."
  vx operator unseal "$UNSEAL_KEY" >/dev/null
fi
export VAULT_TOKEN="$ROOT_TOKEN"

# ---- KV v2 at secret/ --------------------------------------------------------
if ! vx secrets list -format=json | jget secret/ >/dev/null 2>&1; then
  echo "Enabling KV v2 at secret/ ..."
  vx secrets enable -path=secret kv-v2 >/dev/null
fi

# ---- policy + AppRole --------------------------------------------------------
printf 'path "secret/data/wazuh" { capabilities = ["read"] }\n' | vx policy write wazuh-read - >/dev/null
if ! vx auth list -format=json | jget approle/ >/dev/null 2>&1; then
  vx auth enable approle >/dev/null
fi
vx write auth/approle/role/wazuh token_policies=wazuh-read \
  token_ttl=10m token_max_ttl=30m secret_id_ttl=0 >/dev/null
ROLE_ID="$(vx read -format=json auth/approle/role/wazuh/role-id | jget data role_id)"
SECRET_ID="$(vx write -f -format=json auth/approle/role/wazuh/secret-id | jget data secret_id)"
umask 077
cat > "$APPROLE_ENV" <<EOF
WAZUH_VAULT_ROLE_ID=${ROLE_ID}
WAZUH_VAULT_SECRET_ID=${SECRET_ID}
EOF
chmod 600 "$APPROLE_ENV"

# ---- seed secret/wazuh (only if absent) --------------------------------------
if vx kv get secret/wazuh >/dev/null 2>&1; then
  echo "secret/wazuh already present - leaving it (use 'make rotate-secrets' to regenerate)."
else
  echo "Generating + storing Wazuh secrets in Vault ..."
  vx kv put secret/wazuh \
    indexer_password="$(gen)" \
    api_password="$(gen)" \
    dashboard_password="$(gen)" \
    enrollment_password="$(gen)" >/dev/null
fi

echo "Vault ready. Secrets live in Vault (secret/wazuh); nothing written to a plaintext .env."
