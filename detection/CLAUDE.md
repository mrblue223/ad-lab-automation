# CLAUDE.md — MARVEL.local Detection Stack (`detection/`)

Context + rules for Claude Code driving this build on the Rocky server (`node`).

## What this is
A one-click purple-team detection layer for the MARVEL.local AD lab: **HashiCorp
Vault** (secrets) + **Wazuh** (SIEM), both containerized on this Rocky box.
Brought up with `make up`.

## Architecture (understand before changing anything)
- The AD lab (HYDRA-DC, THEPUNISHER, SPIDERMAN) runs in **Azure**, no public IPs,
  reached over **Tailscale** — HYDRA-DC is the subnet router for `10.0.2.0/24`.
- This detection stack runs on the **Rocky server** (tailnet name `wazuh`,
  tailnet IP `100.71.229.86`).
- **Wazuh agents** on the Azure Windows hosts connect back to the manager over the
  **tailnet** (`100.71.229.86:1514/1515`). THEPUNISHER reaches it via HYDRA-DC's
  subnet route + the UDR. The manager binds to the tailnet IP (`SERVER_LAN_IP` in
  `wazuh-server/stack.conf`).
- SPIDERMAN is a **Linux GLPI server**, not Windows — the Windows agent play
  targets **HYDRA-DC + THEPUNISHER only**.

## HARD RULES — do not violate
1. **NEVER touch Twingate** (a systemd service, not a container). It's how the
   human reaches this server over SSH and the Wazuh dashboard. Stopping or
   restarting it locks everyone out.
2. **NEVER run `tailscale down` / `logout` / disable tailscaled on this box.**
   It's the agents' path from Azure, and re-auth churns the node's tailnet IP
   (which is hard-coded as the manager address). If Tailscale genuinely must
   change, warn the human and stop.
3. **Secrets live in Vault only.** Never write passwords to a plaintext `.env`,
   never commit a secret. The stack fetches from Vault into the process env at
   `up` time (`wazuh-server/fetch-secrets-vault.sh`).
4. **Runtime is Docker** for this stack. Podman hosted the old ICS lab (now
   decommissioned); don't revive it.
5. Commit working changes via git. The box tree is `~/ad-lab-automation`; Kali
   pushes here via the `rocky` remote (`receive.denyCurrentBranch=updateInstead`).

## Commands
- `make up` — gen TLS/mTLS → Vault up → bootstrap (init/unseal/seed `secret/wazuh`)
  → fetch secrets → Wazuh up. Idempotent, safe to re-run.
- `make down` — stop all (keep Vault data). `make destroy` — wipe Vault volume + certs.
- `make status` — containers + Vault seal state.
- `make deploy-agents` — Sysmon + audit + agent on HYDRA-DC + THEPUNISHER (needs
  the Azure lab up and Kali on the tailnet; enrollment password pulled from Vault).
- `make validate` — offline lint (XML/YAML/shell).

## Key files
- `vault/docker-compose.yml` — Vault (TLS/mTLS, **`:Z` SELinux mounts**),
  `config/vault.hcl`, `gen-tls.sh`, `bootstrap.sh`. Secret-zero (unseal key +
  AppRole) in `vault/.secrets/` (0600, gitignored).
- `wazuh-server/hardening.override.yml` — overlay on upstream wazuh-docker (dashboard
  on loopback, mem limits, mounted custom rules, env passthrough for secrets).
- `wazuh-server/config/custom-rules/local_rules.xml` — tuned ATT&CK-mapped detections.
- `ansible/` — `wazuh_agent` role (Sysmon/audit/enroll) + `wazuh-agents.yml`.

## Environment gotchas (Rocky Linux)
- **SELinux is enforcing.** Any Docker bind-mount of host files needs `:Z` (or
  `:z`) or the container gets `permission denied` regardless of chmod. Applied to
  the Vault mounts; apply the same to any new bind mount (Wazuh custom-rules mount
  in `hardening.override.yml` may need `:Z` too).
- `vm.max_map_count` must be ≥ 262144 for the Wazuh indexer (`setup-wazuh.sh` sets
  it via sudo — it may prompt for the sudo password).
- **No `vault` CLI on the host** — run Vault commands via
  `docker exec det-vault vault ...` with the mTLS client-cert env
  (`VAULT_ADDR=https://127.0.0.1:8200`, `VAULT_CACERT=/vault/tls/ca.crt`,
  `VAULT_CLIENT_CERT=/vault/tls/vault-client.crt`, `VAULT_CLIENT_KEY=/vault/tls/vault-client.key`).

## Current state (handoff point)
- ICS lab decommissioned (was Podman; backed up to `~/ics-lab-backup-*.tar.gz`).
- Tailscale back up; node `wazuh` @ `100.71.229.86`, online. Twingate fine.
- `make up` reached the Vault bootstrap, but Vault failed to start:
  `error loading TLS cert: ... permission denied` — **SELinux** on the bind mount.
  Fix applied in `vault/docker-compose.yml` (added `:Z`).
- **Immediate next step:** recreate the Vault container so the `:Z` mount applies,
  then re-run:
  ```bash
  cd ~/ad-lab-automation/detection
  docker compose -f vault/docker-compose.yml up -d --force-recreate
  docker logs det-vault --tail 20     # expect NO permission-denied; listener binds
  make up
  ```
  If it still fails: `getenforce` (Enforcing?), `ls -laZ vault/tls` (contexts),
  and `docker logs det-vault`.

## Goal
Get `make up` to finish with Vault `Sealed: false` and all `wazuh.*` containers
healthy (`make status`). Then `make deploy-agents` once the Azure lab is up, and
run the purple-team loop: attack a technique → confirm the mapped rule fires →
tune. Don't mark done while any container is crash-looping.
