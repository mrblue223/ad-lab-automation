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
- `make deploy-agents` — Sysmon + audit + agent on HYDRA-DC + THEPUNISHER (enrollment
  password pulled from Vault). **Not runnable end to end yet:** needs the Azure lab up, a
  tailnet grant `tag:adlab`/`10.0.2.0/24` -> this node tcp:1514,1515, a route from here to
  10.0.2.0/24 (this host doesn't accept tailnet subnet routes), and a real
  `ansible/inventory/hosts.ini`. See documentation/detection.md open items 5-7.
- `make validate` — offline lint (XML/YAML/shell).
- `make test-rules` — load custom rules/decoders with the real `wazuh-analysisd -t`.

## Key files
- `vault/docker-compose.yml` — Vault (TLS/mTLS, `:Z` + `create_host_path: false` binds),
  `config/vault.hcl`, `gen-tls.sh`, `bootstrap.sh`, `genpass.sh`. Secret-zero (unseal key +
  AppRole) in `vault/.secrets/` (0600, gitignored).
- `wazuh-server/hardening.override.yml` — overlay on upstream wazuh-docker (dashboard
  on loopback, mem limits, mounted custom rules, env passthrough for secrets).
- `wazuh-server/config/custom-rules/local_rules.xml` — tuned ATT&CK-mapped detections.
- `ansible/` — `wazuh_agent` role (Sysmon/audit/enroll) + `wazuh-agents.yml`.

## Environment gotchas (Rocky Linux)
- **SELinux is enforcing on the host, but Docker's SELinux integration is OFF**
  (`docker info` SecurityOptions has no `selinux`; `daemon.json` doesn't enable
  it), so containers aren't SELinux-confined. `:Z` on bind mounts is kept as
  defence-in-depth (correct if it's ever enabled) but is not what fixed Vault.
  The original Vault "permission denied" was **ownership**: see below.
- **Never let dockerd create a bind-mount source.** If `vault/tls` doesn't exist
  when the container starts, Docker makes it as an empty root-owned dir and
  `gen-tls.sh` can't write into it. Vault binds now use `create_host_path: false`
  and `gen-tls.sh` removes a stale empty root-owned `tls/`.
- Vault data lives at **`/vault/file`** (the image entrypoint chowns it to uid 100);
  a volume at `/vault/data` stays root-owned -> `mkdir /vault/data/core: permission denied`.
- Vault `mem_limit` is 512m. At 256m the server + `vault` CLI execs (healthcheck,
  bootstrap) thrashed the cgroup, piled up in D-state and drove host load to 40+.
- **setroubleshootd burns CPU** analysing a flood of host-level AVC denials
  (firewalld->iptables, dockerd->iptables on every port publish, its own rpmdb
  reads). Not caused by the containers; left alone because it's firewalld/host
  policy next to the Twingate/Tailscale path. Human decision.
- Compose **appends** `ports:` across files: the override uses `ports: !override`
  (1514/1515 on the tailnet IP only; 9200/55000 loopback; dashboard 443 on
  `DASHBOARD_BIND`=192.168.1.80; 514/udp not published).
- **Never bind-mount into `/var/ossec/etc`** on the manager: the image only seeds
  the `wazuh_etc` volume when that dir is empty. Custom rules/decoders go under
  `/wazuh-config-mount/etc/...` (copied at start). After editing rules:
  `make test-rules` then `docker restart single-node-wazuh.manager-1`.
- Custom rules: `<field>` defaults to OS_Regex (no `(a|b)` groups, `[classes]`,
  `{n}`). Use `type="pcre2"`. `make validate` = xmllint only; `make test-rules`
  runs the real `wazuh-analysisd -t`.
- Wazuh API passwords need upper+lower+digit+symbol (`vault/genpass.sh`),
  otherwise the manager crash-loops with `Error 5007`.
- Dashboard -> manager API password: upstream's bind-mounted
  `config/wazuh_dashboard/wazuh.yml` hard-codes the DEMO password, and the image
  only renders the API host from `API_PASSWORD` when host id 1513629884013 is
  absent, so the UI showed the API "Offline" (401). The override's dashboard
  `volumes: !override` drops that file and the `wazuh-dashboard-config` volume;
  each recreate renders the host from the Vault env (rotation-safe). The old
  `single-node_wazuh-dashboard-config` volume is now unused (it holds only the demo pw).
- Indexer `internal_users.yml` is only read on first security-index init;
  `up.sh` step 6 pushes it with `securityadmin.sh` so rotations take effect.
- Upstream Wazuh images have no Docker healthcheck: "healthy" = 0 restarts +
  `wazuh-control status` daemons running + API login 200 + indexer `green`.
- `vm.max_map_count` must be >= 262144 for the Wazuh indexer (already set).
- **No `vault` CLI on the host**: run Vault commands via
  `docker exec det-vault vault ...` with the mTLS client-cert env
  (`VAULT_ADDR=https://127.0.0.1:8200`, `VAULT_CACERT=/vault/tls/ca.crt`,
  `VAULT_CLIENT_CERT=/vault/tls/vault-client.crt`, `VAULT_CLIENT_KEY=/vault/tls/vault-client.key`).

## Current state (handoff point, 2026-12-30)
- `make up` completes and is idempotent. Vault: `Initialized true`, `Sealed false`,
  container healthy. Wazuh indexer (green), manager (all core daemons running,
  API 200, 1514/1515 on 100.71.229.86), dashboard (admin login 200). 0 restarts.
- Dashboard is bound to **192.168.1.80:443** only (not loopback, not 100.x), for
  the Twingate connector. The connector is a systemd unit on THIS host, in the
  host netns, with no IP filtering, so it reaches 192.168.1.80 locally via `lo`
  (trusted zone).

## Host firewall change log (Rocky, firewalld nftables backend)
### 2026-12-30: LAN access to the Wazuh dashboard closed (human-approved)
- **Before:** `drop` zone (LAN NIC `wlp0s21f0u1u1`) had `443/tcp` open to ANY
  source, so any LAN host could reach the dashboard login page.
- **Pre-check:** the only :443 listener was the dashboard (dockerd on
  192.168.1.80); no web/podman units, no other container on 443, no LAN :443
  connections in conntrack; ICS stack gone.
- **Removed:** `firewall-cmd --permanent --zone=drop --remove-port=443/tcp`.
- **That alone does NOT block the dashboard** (verified: LAN still got 200).
  Docker DNATs 192.168.1.80:443 -> container:5601, so traffic is *forwarded*,
  not input, and firewalld's `filter_FORWARD` does `ct status dnat accept`
  before any zone/policy. **A firewalld policy can't block a Docker-published
  port** (tried `drop`->`docker` reject policy: no effect; deleted).
- **Added:** a permanent direct rule in Docker's `DOCKER-USER` chain:
  ```
  firewall-cmd --permanent --direct --add-chain ipv4 filter DOCKER-USER
  firewall-cmd --permanent --direct --add-rule ipv4 filter DOCKER-USER 0 \
    -i wlp0s21f0u1u1 -p tcp -m conntrack --ctstate DNAT \
    --ctorigdst 192.168.1.80 --ctorigdstport 443 \
    -m comment --comment "LAN->wazuh dashboard: Twingate connector only" \
    -j REJECT --reject-with tcp-reset
  ```
  Scoped to the LAN NIC only, so `lo` (Twingate connector) and `tailscale0`
  (agents, 1514/1515) are untouched. Survives `--reload` and reboot.
- **Verified:** direct LAN hit from Kali (`curl --interface wlan0`) is refused
  (SYN -> RST, curl rc=7); Twingate path returns 200, end-to-end from Kali's
  Twingate client (`sdwan0`) and on-host as `twingate-connector`; SSH over the
  LAN, tailnet 1514/1515 and Vault/Wazuh unaffected.
- **Testing gotcha:** Kali's Twingate client routes 192.168.1.80 via `sdwan0`,
  so a plain `curl https://192.168.1.80` from Kali tests the TWINGATE path, not
  the LAN. Use `curl --interface wlan0` for a real LAN hit.
- **Coupling:** the rule hard-codes 192.168.1.80 and `wlp0s21f0u1u1`. If
  `DASHBOARD_BIND` or the NIC changes, update the rule.
- **Rollback:** `firewall-cmd --permanent --direct --remove-rule ipv4 filter
  DOCKER-USER 0 <same args>` (+ `--permanent --zone=drop --add-port=443/tcp` to
  fully restore), then `firewall-cmd --reload`.
- Not in `engagement/03-risk-register.md`: that is the MakroNomad client
  deliverable (business risks F-001..F-006), not the lab-infrastructure log.
- `secret/wazuh` was rotated once to policy-compliant passwords.
- Custom rules load cleanly (`make test-rules`); not yet confirmed to FIRE on
  real events: needs agents.
- Tailscale and Twingate untouched.
- **Next:** bring up the Azure lab -> `make deploy-agents` -> purple-team loop
  (attack a technique -> confirm the mapped rule fires -> tune).
- Open hygiene item: upstream demo users (kibanaro, logstash, readall,
  snapshotrestore) still have their published default passwords in
  `internal_users.yml`. Remove or rotate before trusting the indexer.

## Goal
Get `make up` to finish with Vault `Sealed: false` and all `wazuh.*` containers
healthy (`make status`). Done 2026-12-30. Then `make deploy-agents` once the Azure lab
is up, and run the purple-team loop. Don't mark done while any container is crash-looping.
