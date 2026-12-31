# Detection stack: Vault + Wazuh on the Rocky host

The purple-team layer for `MARVEL.local`: a **Wazuh** SIEM whose secrets live in **HashiCorp
Vault**, both in Docker on a home **Rocky Linux** server. Agents on the Azure lab hosts report back
over the tailnet. The code is in [`detection/`](../detection/); the operator handoff with every
root cause and the host firewall change log is [`detection/CLAUDE.md`](../detection/CLAUDE.md).

This page describes what **exists today**. Anything not built yet is marked **🚧 planned**.

## Status at a glance

| Piece | State | How it was checked |
|---|---|---|
| `make up` (Vault + Wazuh, one command) | ✅ works, idempotent | Re-runs recreate nothing and regenerate nothing |
| Vault | ✅ initialised, **unsealed**, healthy | `make status` |
| Wazuh indexer / manager / dashboard | ✅ running, 0 restarts | Indexer `green`; manager daemons up and API login 200; dashboard login 200 and manager API **Online** |
| Secrets only in Vault, no `.env` | ✅ | Passwords are fetched into the process env at `up` time |
| Dashboard reachable only via Twingate | ✅ | Direct LAN hit is refused (TCP RST); Twingate path returns 200 |
| Custom ATT&CK rules | ✅ **load** cleanly · ❌ **not yet seen firing** | `make test-rules` passes; 0 agents, so 0 custom-rule hits |
| Agents on HYDRA-DC + THEPUNISHER | ❌ not deployed | Blocked on prerequisites (see [open items](#current-state--open-items)) |
| Secret rotation | 🚧 **manual only**; automatic rotation **planned** | `make rotate-secrets`, then `make up` |

> The dashboard currently shows ~180 alerts with **0 agents registered**. They all come from the
> manager watching itself (`agent.name = wazuh.manager`, SCA/CIS checks, rules 19007–19009). None
> are custom lab detections.

## Architecture

```
 Kali (home LAN 192.168.1.75)
   Twingate client (sdwan0) ──────────────┐   admin + dashboard access (ZTNA)
   tailscale0 ───────────┐                │
                         │ tailnet        │ Twingate
                         │ (WireGuard)    ▼
                         │   Rocky Linux host  "wazuh"  ── LAN 192.168.1.80 · tailnet 100.71.229.86
                         │   ┌─────────────────────────────────────────────────────────────────┐
                         │   │ twingate-connector (systemd, host netns) ──► 192.168.1.80:22/443 │
                         │   │                                                                  │
                         │   │ Docker                                                           │
                         │   │  det-vault          127.0.0.1:8200   TLS + mTLS, KV v2, AppRole │
                         │   │  wazuh.indexer      127.0.0.1:9200                               │
                         │   │  wazuh.manager      100.71.229.86:1514/1515  (agents, tailnet)   │
                         │   │                     127.0.0.1:55000  (API)                       │
                         │   │  wazuh.dashboard    192.168.1.80:443 (LAN NIC: DOCKER-USER       │
                         │   │                                       rejects; Twingate only)    │
                         │   └──────────────────────────────▲──────────────────────────────────┘
                         │                                  │ 1514/1515 over the tailnet
                         ▼                                  │ (agent events + enrollment)
 Azure  rg-adlab-marvel · vnet-adlab 10.0.2.0/24 ───────────┘
   ┌──────────────────────┬──────────────────────┬────────────────────────┐
   │ HYDRA-DC 10.0.2.10   │ THEPUNISHER 10.0.2.11│ SPIDERMAN 10.0.2.12    │
   │ Tailscale subnet     │ reaches the tailnet  │ Linux GLPI server:     │
   │ router (tag:adlab)   │ via the DC + UDR     │ NOT a Windows agent    │
   │ Wazuh agent+Sysmon   │ Wazuh agent+Sysmon   │ target                 │
   │ (🚧 not deployed)    │ (🚧 not deployed)    │                        │
   └──────────────────────┴──────────────────────┴────────────────────────┘
```

- **Agents → manager over the tailnet.** The manager binds 1514 (events) and 1515 (enrollment)
  **only** on the Rocky host's tailnet IP, `100.71.229.86` (`SERVER_LAN_IP` in
  [`stack.conf`](../detection/wazuh-server/stack.conf)). HYDRA-DC reaches it directly; THEPUNISHER
  goes through HYDRA-DC's subnet route and the `rt-adlab` UDR (`100.64.0.0/10 → 10.0.2.10`). See
  [overview.md](overview.md#cloud-architecture) and [tailscale.md](tailscale.md).
- **The tailnet IP is hard-coded.** Re-authenticating the node changes it, so the box's Tailscale
  is never logged out or restarted.
- **Everything else is loopback.** The indexer (9200), manager API (55000) and Vault (8200) are not
  reachable from the LAN or the tailnet.
- **Compose layout.** Upstream `wazuh-docker` v4.11.1 is cloned and pinned (gitignored), with
  [`hardening.override.yml`](../detection/wazuh-server/hardening.override.yml) layered on top. It
  uses `ports: !override` (compose otherwise *appends* upstream's `0.0.0.0` ports), memory limits,
  locked enrollment, and custom rules mounted via `/wazuh-config-mount`.

## Secrets model

**Every Wazuh password lives only in Vault.** None are in the repo, and there's no `.env` or other
plaintext file. Old `akv/` scripts (an Azure Key Vault variant that wrote a `.env`) are **not used**
by anything.

| Item | Where |
|---|---|
| Wazuh secrets | Vault **KV v2** at `secret/wazuh`: `indexer_password`, `api_password`, `dashboard_password`, `enrollment_password` |
| Transport | Vault listens on **TLS with mandatory client certs (mTLS)** at `127.0.0.1:8200`. CA, server and client certs come from [`vault/gen-tls.sh`](../detection/vault/gen-tls.sh) into `vault/tls/` (gitignored) |
| Wazuh's identity | **AppRole** `wazuh` with policy `wazuh-read` (read-only on `secret/data/wazuh`). Token TTL is 10 min |
| How Wazuh gets them | `up.sh` runs [`fetch-secrets-vault.sh`](../detection/wazuh-server/fetch-secrets-vault.sh): AppRole login over mTLS, read `secret/wazuh`, print `export` lines, and `eval` them into the shell that runs `docker compose`. Nothing is written to disk |
| Indexer users | `admin` and `kibanaserver` are bcrypt-hashed from the Vault values into `internal_users.yml` (upstream tree, gitignored). `up.sh` step 6 pushes them to the live cluster with `securityadmin.sh` |
| Dashboard → manager API | The dashboard builds its API host entry from the Vault `API_PASSWORD` each time its container is created. Upstream's demo-password `wazuh.yml` is no longer mounted |
| **Secret-zero** | `vault/.secrets/init.json` (unseal key + root token) and `approle.env`, mode `0600`, gitignored. This is the one deliberate on-disk secret that makes a one-command `make up` (auto-unseal) possible. Lab trade-off: anyone with the `mrblue` account can unseal |
| Password policy | [`vault/genpass.sh`](../detection/vault/genpass.sh): 28 characters, always upper + lower + digit + one of `.-_`. The Wazuh API rejects weaker passwords (`Error 5007`) |

**Read a password** (on the Rocky host; there's no `vault` CLI on the host itself):

```bash
cd ~/ad-lab-automation/detection
VAULT_TOKEN=$(python3 -c 'import json;print(json.load(open("vault/.secrets/init.json"))["root_token"])')
docker exec -e VAULT_TOKEN="$VAULT_TOKEN" \
  -e VAULT_ADDR=https://127.0.0.1:8200 -e VAULT_CACERT=/vault/tls/ca.crt \
  -e VAULT_CLIENT_CERT=/vault/tls/vault-client.crt -e VAULT_CLIENT_KEY=/vault/tls/vault-client.key \
  det-vault vault kv get -field=indexer_password secret/wazuh     # dashboard 'admin' login
```

Swap `-field=` for `api_password`, `dashboard_password` or `enrollment_password`.

**Rotation (🚧 automatic rotation planned, not built).** Today it is a manual, two-step operation:

```bash
make rotate-secrets   # writes new values to secret/wazuh (root token from init.json)
make up               # recreates the Wazuh containers with them; securityadmin re-applies indexer users
```

This has been run once, end to end. Nothing rotates on a schedule, the AppRole `secret_id` doesn't
expire (`secret_id_ttl=0`), and the unseal key and root token are never rotated.

## Operations

All commands run on the Rocky host from `~/ad-lab-automation/detection`, e.g.
`ssh rocky 'cd ~/ad-lab-automation/detection && make status'`.

| Command | What it does |
|---|---|
| `make up` | **The one-command lifecycle.** (1) generate TLS/mTLS certs if missing → (2) start Vault → (3) bootstrap: init once, unseal, enable KV v2, set the AppRole/policy, seed `secret/wazuh` if absent → (4) fetch secrets into the env → (5) clone/pin upstream, generate indexer certs once, hash the indexer users, `docker compose up` → (6) `securityadmin` applies the indexer users. Idempotent: a re-run changes nothing |
| `make status` | Vault + Wazuh container status, plus Vault `Initialized` / `Sealed` |
| `make down` | Stops everything; **keeps** the Vault data volume, so secrets survive |
| `make destroy` | Stops everything and **wipes** the Vault volume, `vault/tls` and `vault/.secrets`. The next `up` starts with fresh secrets |
| `make rotate-secrets` | Manual rotation (see above). Follow with `make up` |
| `make validate` | Offline lint: xmllint on rules/decoders/Sysmon config, `bash -n` on scripts. **Doesn't** catch Wazuh regex errors |
| `make test-rules` | Loads the custom rules/decoders with the real `wazuh-analysisd -t` in a throwaway container. Run it before restarting the manager |
| `make deploy-agents` | Sysmon + audit policy + Wazuh agent on HYDRA-DC + THEPUNISHER via Ansible. The enrollment password comes from Vault. **❌ Not yet runnable end to end**: see [open items](#current-state--open-items) |

After editing [`local_rules.xml`](../detection/wazuh-server/config/custom-rules/local_rules.xml):
`make test-rules`, then `docker restart single-node-wazuh.manager-1`.

## Access model

| Path | How | Notes |
|---|---|---|
| **Twingate resource: admin → `192.168.1.80:22`** | SSH (`ssh rocky` → `mrblue@192.168.1.80`) | The `twingate-connector` systemd unit runs on the Rocky host itself. SSH is also allowed from `192.168.1.0/24` by the firewalld `drop` zone |
| **Twingate resource: dashboards → `192.168.1.80:443`** | `https://192.168.1.80` in a browser, with the Twingate client on | Log in as `admin` with `indexer_password` from Vault |
| Direct LAN → `192.168.1.80:443` | **Refused** (TCP RST) | See below |
| Tailnet → dashboard | Not possible | The dashboard isn't bound on `100.71.229.86` |

The Twingate resources live in the Twingate admin console, not in this repo.

**Why a direct LAN hit is refused.** Removing `443/tcp` from the firewalld `drop` zone wasn't
enough on its own. Docker DNATs `192.168.1.80:443` to the container, so the traffic is *forwarded*,
and firewalld accepts DNAT'd traffic (`ct status dnat accept`) before any zone or policy runs.
**A firewalld zone or policy can't block a Docker-published port.** The block is therefore a
permanent firewalld direct rule in Docker's `DOCKER-USER` chain. It rejects connections that arrive
on the LAN NIC (`wlp0s21f0u1u1`) with original destination `192.168.1.80:443`. The connector's
traffic stays on the host (`lo`) and agents use `tailscale0`, so neither is affected. The full
before/after, exact commands, verification and rollback are in the **Host firewall change log** in
[`detection/CLAUDE.md`](../detection/CLAUDE.md).

> **Testing gotcha:** Kali's Twingate client routes `192.168.1.80` through `sdwan0`, so a plain
> `curl https://192.168.1.80` from Kali tests the *Twingate* path. Use `curl --interface wlan0` for
> a real LAN hit.

**Hard rules for this host:** never stop or restart Twingate (it's the only remote admin path), and
never `tailscale down`/`logout` (it's the agents' path, and re-auth changes the hard-coded IP).

## Detections

The rule ↔ ATT&CK ↔ trigger ↔ tuning matrix is
[`detection/detections/attack-matrix.md`](../detection/detections/attack-matrix.md). It covers
rules 100100–100112: Kerberoasting, AS-REP roasting, DCSync, LSASS access, PsExec-style services,
Defender tampering, NTLM relay bursts, password spraying, and privileged-group changes. The rules
are in [`local_rules.xml`](../detection/wazuh-server/config/custom-rules/local_rules.xml).

- ✅ **The rules load cleanly** in the real parser (`make test-rules`). Two of them (100105, 100107)
  used regex syntax Wazuh's default OS_Regex can't parse, which stopped the manager loading
  *any* rules. They now use `type="pcre2"`.
- ❌ **No rule has been seen firing yet.** That needs agents (`make deploy-agents`) and then the
  purple-team loop: run the technique from Kali → confirm the mapped rule fires → tune.

## Current state / open items

Last updated **2026-12-30**.

| # | Item | Status |
|---|---|---|
| 1 | **Indexer demo users** `kibanaro`, `logstash`, `readall`, `snapshotrestore` | ⚠️ Still present, with upstream's **published default password hashes**. Only `admin` and `kibanaserver` were moved to Vault passwords. Remove them or move them to Vault before trusting the indexer |
| 2 | **`setroubleshootd` CPU** | ⚠️ Often 50–80% of a core. It analyses a flood of *host-level* SELinux denials (firewalld→iptables, dockerd→iptables on every port publish, its own rpmdb reads), not container denials. Left alone because the fix is in host policy or firewalld near the Twingate/Tailscale path. Needs a human decision |
| 3 | **Reboot persistence of the `DOCKER-USER` LAN-reject rule** | ⚠️ Survives `firewall-cmd --reload` (tested). **Reboot and Docker restart are untested.** After the first one, re-check with `curl --interface wlan0 https://192.168.1.80` from Kali (expect refused) |
| 4 | **Automatic secret rotation** | 🚧 Planned. Today `make rotate-secrets` + `make up` is manual, and the AppRole `secret_id`, unseal key and root token never rotate |
| 5 | **Tailnet policy for agents** | ❌ Unverified, and probably blocking. [tailscale.md](tailscale.md) says there is *"deliberately NO grant with `tag:adlab` (or 10.0.2.0/24) as the source"*. Agents need one to reach the manager: `{"src": ["tag:adlab", "10.0.2.0/24"], "dst": ["<wazuh node>"], "ip": ["tcp:1514", "tcp:1515"]}` |
| 6 | **Where `make deploy-agents` runs** | ❌ It reads the enrollment password with `docker exec det-vault`, so it must run on the Rocky host. That host **doesn't accept tailnet subnet routes**, so `10.0.2.0/24` is unreachable from it. Either run the playbook from Kali with the password passed in, or accept routes on the host (a Tailscale change, so a human decision) |
| 7 | **Agent inventory** | ❌ `detection/ansible/inventory/hosts.ini` doesn't exist, only `hosts.ini.example`. The example wrongly lists **SPIDERMAN** under `[windows]` (it's the Linux GLPI server) and uses WinRM **5985**; the lab uses 5986/HTTPS |
| 8 | Docker SELinux integration | ℹ️ Off on this host (`daemon.json` doesn't enable it). `:Z` on bind mounts is kept for defence in depth but has no effect today |
| 9 | Unused volume `single-node_wazuh-dashboard-config` | ℹ️ Left behind after the dashboard fix. It holds only the demo password. Safe to `docker volume rm` |
| 10 | "Error checking updates" in the dashboard | ℹ️ The manager can't reach Wazuh's update service. Cosmetic |

Root causes of everything fixed to get here (Vault cert-dir ownership, `/vault/data` permissions,
JSON helper, `pipefail`, appended ports, Vault memory, password policy, indexer and dashboard
passwords, cert regeneration, manager `etc/` seeding, rule regex): see
[`detection/CLAUDE.md`](../detection/CLAUDE.md) and `git log -- detection/`.
