#!/usr/bin/env bash
#
# gen-tls.sh - generate the CA + Vault server cert + client cert used for TLS and
# mTLS between the Wazuh stack and Vault. Idempotent: if the CA already exists it
# does nothing (so `make up` can call it every time). Nothing here is secret
# except the keys, which land 0600 in vault/tls/ (gitignored).
#
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TLS="${DIR}/tls"
DAYS="${TLS_DAYS:-3650}"
# SANs for the Vault server cert: loopback + the compose service name.
SRV_CN="vault"

# If dockerd ever bind-mounted ./tls before it existed, it left an EMPTY
# root-owned dir we can't write into. We own the parent, so drop it and recreate.
if [[ -d "$TLS" && ! -w "$TLS" ]]; then
  if rmdir "$TLS" 2>/dev/null; then
    echo "Removed stale root-owned empty $TLS (docker-created mount point)."
  else
    echo "ERROR: $TLS is not writable and not empty - fix ownership (sudo chown -R \$USER $TLS)." >&2
    exit 1
  fi
fi
mkdir -p "$TLS"; chmod 755 "$TLS"
if [[ -f "$TLS/ca.crt" && -f "$TLS/vault-server.crt" && -f "$TLS/vault-client.crt" ]]; then
  echo "TLS material already present in $TLS - leaving it."
  exit 0
fi

umask 077
echo "Generating CA + Vault server/client certs in $TLS ..."

# ---- CA ----------------------------------------------------------------------
openssl genrsa -out "$TLS/ca.key" 4096 2>/dev/null
openssl req -x509 -new -nodes -key "$TLS/ca.key" -sha256 -days "$DAYS" \
  -subj "/O=MARVEL-Lab/CN=MARVEL Detection Vault CA" -out "$TLS/ca.crt" 2>/dev/null

# ---- Vault server cert (TLS listener) ---------------------------------------
cat > "$TLS/server.ext" <<EOF
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:${SRV_CN},DNS:localhost,IP:127.0.0.1
EOF
openssl genrsa -out "$TLS/vault-server.key" 2048 2>/dev/null
openssl req -new -key "$TLS/vault-server.key" -subj "/O=MARVEL-Lab/CN=${SRV_CN}" \
  -out "$TLS/vault-server.csr" 2>/dev/null
openssl x509 -req -in "$TLS/vault-server.csr" -CA "$TLS/ca.crt" -CAkey "$TLS/ca.key" \
  -CAcreateserial -days "$DAYS" -sha256 -extfile "$TLS/server.ext" \
  -out "$TLS/vault-server.crt" 2>/dev/null

# ---- Client cert (mTLS: Wazuh fetch + bootstrap present this) ----------------
cat > "$TLS/client.ext" <<EOF
basicConstraints=CA:FALSE
keyUsage=digitalSignature
extendedKeyUsage=clientAuth
EOF
openssl genrsa -out "$TLS/vault-client.key" 2048 2>/dev/null
openssl req -new -key "$TLS/vault-client.key" -subj "/O=MARVEL-Lab/CN=wazuh-secrets-client" \
  -out "$TLS/vault-client.csr" 2>/dev/null
openssl x509 -req -in "$TLS/vault-client.csr" -CA "$TLS/ca.crt" -CAkey "$TLS/ca.key" \
  -CAcreateserial -days "$DAYS" -sha256 -extfile "$TLS/client.ext" \
  -out "$TLS/vault-client.crt" 2>/dev/null

rm -f "$TLS"/*.csr "$TLS"/*.ext "$TLS"/*.srl
# The Vault container (uid 100) and the mTLS client both read these. Keep the
# dir traversable and the server/client material readable; SELinux relabel is
# handled by the compose ':Z' mount flag. CA private key stays host-only.
chmod 755 "$TLS"
chmod 644 "$TLS"/*.crt "$TLS"/vault-server.key "$TLS"/vault-client.key
chmod 600 "$TLS"/ca.key
echo "Done. CA fingerprint:"
openssl x509 -in "$TLS/ca.crt" -noout -fingerprint -sha256 | sed 's/^/  /'
