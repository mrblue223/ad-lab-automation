# Vault server config - MARVEL detection stack.
# TLS listener with MUTUAL TLS: every client must present a cert signed by our CA
# (tls_require_and_verify_client_cert). File storage on a mounted volume so the
# data (sealed/encrypted) survives restarts; `make destroy` drops the volume.
ui = false
disable_mlock = true

storage "file" {
  path = "/vault/data"
}

listener "tcp" {
  address                            = "0.0.0.0:8200"
  tls_cert_file                      = "/vault/tls/vault-server.crt"
  tls_key_file                       = "/vault/tls/vault-server.key"
  tls_client_ca_file                 = "/vault/tls/ca.crt"
  tls_require_and_verify_client_cert = true
  tls_min_version                    = "tls12"
}

# Published on loopback only (see docker-compose). The host-side fetch script
# reaches it at https://127.0.0.1:8200 with a client cert; secrets are then
# injected into the Wazuh containers as env at `up` time (they never call Vault).
api_addr = "https://127.0.0.1:8200"
