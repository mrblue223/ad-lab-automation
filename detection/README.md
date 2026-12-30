# MARVEL.local — Wazuh Blue-Team Add-on

A detection + purple-team layer for the [`ad-lab-automation`](https://github.com/mrblue223/ad-lab-automation)
vulnerable AD lab. Drop this folder into that repo (or keep it beside it). It
adds everything the lab was missing: a hardened Wazuh SIEM, Sysmon + Windows
audit policy on the endpoints, and **finely-tuned detection rules mapped to
MITRE ATT&CK** for the exact attacks the lab enables.

> Build detection **before** you attack, so every technique you run shows up as
> telemetry. That dual attacker + defender story is the whole point — and it's
> the part that makes a résumé.

## What's here

```
wazuh-blue-team/
├── akv/                       # Azure Key Vault: generate + fetch Wazuh secrets
├── wazuh-server/              # hardened Wazuh (overlay on official wazuh-docker)
│   ├── hardening.override.yml #   loopback dashboard, mem limits, mounted rules, locked enroll
│   ├── setup-wazuh.sh         #   pin upstream, gen certs, sync indexer password hash
│   └── config/custom-rules/local_rules.xml   # the tuned detections
├── ansible/                   # wazuh_agent role: Sysmon + audit policy + agent enroll
├── detections/attack-matrix.md  # rule ↔ ATT&CK ↔ how-to-trigger ↔ tuning notes
└── triage/sgpt-explain.sh     # optional AI alert triage (read the privacy note)
```

## Architecture

```
          Rocky server (192.168.1.80, 16GB)
          ┌───────────────────────────────────────────┐
          │  Wazuh stack (docker, ~3.5GB)             │
          │   manager ── indexer ── dashboard(:443 lo)│
          └───────▲───────────────────────┬───────────┘
          1514/1515│ (agent + enroll)      │ Twingate / SSH tunnel
                   │  firewalled to lab    │ (you, viewing the dashboard)
   ┌───────────────┼───────────────────────┘
   │  MARVEL.local flat /24 (VirtualBox or Azure)
   │   HYDRA-DC      THEPUNISHER     SPIDERMAN
   │   (agent)       (agent)         (agent)   ← Sysmon + audit policy + Wazuh agent
   └──────────────────────────────────────────
```

Wazuh runs on the Rocky box; agents on the AD hosts ship Security/System/Sysmon/
Defender event channels to it. Secrets live in Azure Key Vault. The dashboard is
bound to loopback and reached over Twingate — never exposed.

## Order of operations

```bash
make help                         # prints this sequence any time

# 1–2. Secrets in Azure Key Vault  (needs: az login)
make akv-bootstrap                # creates vault + random secrets (idempotent)
make akv-fetch                    # writes wazuh-server/.env (0600), never prints values

# 3–4. Stand up the SIEM
make setup                        # clones wazuh-docker v4.11.1, gen certs, syncs admin hash
make wazuh-up                     # dashboard at https://127.0.0.1 via tunnel

# 5–6. Build the AD lab with your existing repo, THEN:
make deps                         # ansible collections
make deploy-agents                # Sysmon + audit policy + enrolled agent on all hosts

# Anytime: lint everything offline (no Azure, no network)
make validate
```

> Freeing the server of any prior stack (e.g. an old ICS lab) is a one-off
> prerequisite, done separately — it's intentionally not part of this detection
> stack.

## The purple-team loop

1. **Baseline** — with agents reporting and nothing attacking, confirm the
   dashboard is quiet. If a rule is chatty at idle, tune it now (see below).
2. **Attack** — run a technique from `detections/attack-matrix.md`
   (Kerberoast → AS-REP → DCSync → LSASS → lateral).
3. **Verify** — did the mapped rule fire? Check `make wazuh-logs` or the
   dashboard's MITRE ATT&CK view.
4. **Tune** — false positive? tighten the rule. Missed it? widen/add one.
5. **Harden** — fix the underlying weakness (SMB signing, tiering, LAPS…),
   re-attack, show the technique now fails *and* is detected.

Each loop is a write-up section: *attack → detection (rule + event ID + ATT&CK)
→ remediation*. That's the portfolio artifact.

## Why it won't blast you with alerts

The ruleset is two-tier. "Baseline" rules (level 3–4) silently tag raw events;
"signature" rules (level 10–14) fire only on the composite condition — e.g.
**6 RC4 tickets in 45s**, not every Kerberos ticket. Machine accounts, krbtgt,
DCs and known-good AV processes are excluded because they're the top
false-positive sources. Sysmon is **include-first** (logs nothing unless a rule
opts it in), which also keeps the indexer small on a 16GB box. Full rationale
per rule is in `detections/attack-matrix.md`.

## Security of the detection stack (it's off-scope for the pentest)

Because you don't attack Wazuh, it must be the solid part of the lab:

- **Secrets in Azure Key Vault**, fetched to a `0600` `.env`, never in the repo,
  never printed. Rotate with `make akv-bootstrap ROTATE=1 && make akv-fetch`.
- **Dashboard bound to 127.0.0.1** — reachable only via Twingate/SSH tunnel.
- **Locked agent enrollment** — the authd password (from Key Vault) is required
  to register, so a rogue host on the flat subnet can't join the manager.
- **Upstream pinned** to a known tag; TLS between all Wazuh components (upstream
  certs). `no-new-privileges`, per-service memory caps, `restart: unless-stopped`.
- **Firewall 1514/1515 to the lab subnet only** (example, run on the Rocky box):
  ```bash
  sudo firewall-cmd --permanent --new-zone=wazuhlab
  sudo firewall-cmd --permanent --zone=wazuhlab --add-source=10.0.2.0/24
  sudo firewall-cmd --permanent --zone=wazuhlab --add-port=1514/tcp --add-port=1515/tcp
  sudo firewall-cmd --reload
  ```

## Cost

Effectively **$0 recurring**. Wazuh runs on hardware you own. The AD lab is local
(VirtualBox) or Azure-deallocated when idle. Azure Key Vault secret storage is
~US$0.03 / 10,000 operations — pennies. No premium SKUs, no always-on cloud
compute added.

## Requirements

- Rocky server with Docker + Docker Compose v2, `git`, `python3`, `openssl`.
- `az` CLI logged in with rights to create a resource group + Key Vault.
- Ansible with `ansible.windows` + `community.windows` (`make deps`), WinRM to the hosts.
- For `make validate`: `xmllint` (libxml2), `python3`+`pyyaml`; `ansible-lint` optional.

## Notes / honest gaps

- **LLMNR/NBT-NS poisoning & mitm6** are strongest at the packet layer. These
  rules give an indirect view (NTLM burst); a Zeek/Suricata sensor would add
  full fidelity but needs RAM you don't have free right now — logged as a gap,
  not faked. See the matrix.
- **MITRE ATLAS** applies to the *AI-attacker* extension we discussed, not to
  these classic AD techniques. The matrix lists the ATLAS techniques to target
  when you add that phase.
- Everything here was **validated offline** (XML/YAML/shell lint). Live behaviour
  (agent enroll, rule firing) is verified on your server — this sandbox has no
  Docker/Windows/Azure.
