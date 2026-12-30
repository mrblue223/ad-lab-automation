#!/usr/bin/env bash
#
# bootstrap-secrets.sh - create the Azure Key Vault and generate/store the
# Wazuh secrets. Run ONCE (or with --rotate to regenerate). You run this; it
# does touch real Azure (creates a resource group + Key Vault), so it only acts
# when YOU invoke it.
#
# Cost: a Key Vault + a handful of secrets is effectively free - standard-tier
# secret operations are ~US$0.03 per 10,000 ops. No always-on compute.
#
# Requires: az CLI, logged in (az login), and permission to create an RG + KV.
#
set -euo pipefail

# ---- config (override via env) ------------------------------------------------
RG="${WAZUH_AKV_RG:-rg-wazuh-secrets}"
VAULT="${WAZUH_AKV_VAULT:-}"                      # must be globally unique; see below
LOCATION="${WAZUH_AKV_LOCATION:-canadacentral}"  # close to QC, cheap
ROTATE="no"

for arg in "$@"; do
  case "$arg" in
    --rotate) ROTATE="yes" ;;
    --help|-h) grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown arg: $arg" >&2; exit 2 ;;
  esac
done

if [[ -z "$VAULT" ]]; then
  # Key Vault names are globally unique, 3-24 alnum+hyphen. Derive a stable one.
  suffix="$(az account show --query id -o tsv 2>/dev/null | cut -c1-6 || echo lab)"
  VAULT="kv-wazuh-${suffix}"
  echo "No WAZUH_AKV_VAULT set; using derived name: $VAULT"
fi

command -v az >/dev/null || { echo "az CLI not found" >&2; exit 1; }
az account show >/dev/null 2>&1 || { echo "Run 'az login' first" >&2; exit 1; }

# ---- resource group + vault (idempotent) -------------------------------------
if ! az group show -n "$RG" >/dev/null 2>&1; then
  echo "Creating resource group $RG in $LOCATION ..."
  az group create -n "$RG" -l "$LOCATION" -o none
fi

if ! az keyvault show -n "$VAULT" >/dev/null 2>&1; then
  echo "Creating Key Vault $VAULT ..."
  # RBAC auth (not legacy access policies), soft-delete + purge protection on.
  az keyvault create -n "$VAULT" -g "$RG" -l "$LOCATION" \
    --enable-rbac-authorization true \
    --enable-purge-protection true \
    --retention-days 7 \
    --public-network-access Enabled \
    -o none
fi

# Grant the caller rights to write secrets (RBAC). Scoped to THIS vault only.
echo "Ensuring you have 'Key Vault Secrets Officer' on $VAULT ..."
CALLER_OID="$(az ad signed-in-user show --query id -o tsv)"
VAULT_ID="$(az keyvault show -n "$VAULT" --query id -o tsv)"
az role assignment create \
  --assignee-object-id "$CALLER_OID" \
  --assignee-principal-type User \
  --role "Key Vault Secrets Officer" \
  --scope "$VAULT_ID" -o none 2>/dev/null || true
echo "(RBAC can take ~1-2 min to propagate before secret writes succeed.)"

# ---- secret generation --------------------------------------------------------
# Strong, URL/shell-safe passwords. Never printed.
gen() { openssl rand -base64 24 | tr -d '/+=' | cut -c1-28; }

set_secret() {
  local name="$1" value="$2"
  if [[ "$ROTATE" == "no" ]] && az keyvault secret show --vault-name "$VAULT" -n "$name" >/dev/null 2>&1; then
    echo "  = $name already exists (use --rotate to regenerate), skipping"
    return
  fi
  az keyvault secret set --vault-name "$VAULT" -n "$name" --value "$value" -o none
  echo "  + $name stored"
}

echo "Writing Wazuh secrets to $VAULT ..."
set_secret "wazuh-indexer-password"   "$(gen)"
set_secret "wazuh-api-password"       "$(gen)"
set_secret "wazuh-dashboard-password" "$(gen)"
set_secret "wazuh-agent-enroll-pass"  "$(gen)"   # authd enrollment password

echo
echo "Done. Vault: $VAULT  RG: $RG"
echo "Next: ./akv/fetch-secrets.sh   (pulls these into wazuh-server/.env)"
echo "Secret VALUES were never printed. Retrieve one manually if ever needed with:"
echo "  az keyvault secret show --vault-name $VAULT -n wazuh-indexer-password --query value -o tsv"
