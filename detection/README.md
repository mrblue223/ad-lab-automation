# MARVEL.local: Wazuh detection stack

The detection + purple-team layer for this lab: a hardened **Wazuh** SIEM with secrets in
**HashiCorp Vault**, both in Docker on the home **Rocky Linux** host. It adds Sysmon and Windows
audit policy on the endpoints, plus **tuned detection rules mapped to MITRE ATT&CK** for the
attacks the lab enables.

> **Canonical doc:** [`documentation/detection.md`](../documentation/detection.md) covers the
> architecture, secrets model, operations, Twingate access model, and the current state / open
> items. Operator handoff and the host firewall change log: [`CLAUDE.md`](CLAUDE.md).

## What's here

```
detection/
├── Makefile, up.sh, down.sh   # make up / down / destroy / status / rotate-secrets / test-rules ...
├── vault/                     # Vault: TLS/mTLS certs, compose, bootstrap (init/unseal/KV/AppRole), genpass
├── wazuh-server/              # hardened Wazuh (overlay on pinned upstream wazuh-docker v4.11.1)
│   ├── stack.conf             #   non-secret: manager tailnet IP, dashboard bind
│   ├── hardening.override.yml #   port lock-down, mem limits, rules via /wazuh-config-mount
│   ├── setup-wazuh.sh         #   clone/pin upstream, gen certs once, hash indexer users
│   ├── fetch-secrets-vault.sh #   AppRole over mTLS -> export lines (nothing on disk)
│   └── config/custom-rules/local_rules.xml   # the tuned detections
├── ansible/                   # wazuh_agent role: Sysmon + audit policy + agent enroll
├── detections/attack-matrix.md  # rule <-> ATT&CK <-> how-to-trigger <-> tuning notes
├── triage/sgpt-explain.sh     # optional AI alert triage (read the privacy note)
└── akv/                       # LEGACY Azure Key Vault + .env variant: not used by anything
```

## Quick start (on the Rocky host)

```bash
cd ~/ad-lab-automation/detection
make up              # Vault (mTLS) -> bootstrap/unseal -> secrets into env -> Wazuh. Idempotent
make status          # containers + Vault Initialized/Sealed
make test-rules      # load custom rules with the real wazuh-analysisd -t
make down            # stop (keeps Vault data);  make destroy = full reset
```

The dashboard is at `https://192.168.1.80` **via Twingate only** (direct LAN hits are refused).
Log in as `admin` with `indexer_password` from Vault; see
[detection.md › Secrets model](../documentation/detection.md#secrets-model).

`make deploy-agents` (HYDRA-DC + THEPUNISHER) is **not yet runnable end to end**. Its
prerequisites (tailnet grant, inventory, where it runs) are listed under
[open items](../documentation/detection.md#current-state--open-items).

## The purple-team loop

1. **Baseline** — with agents reporting and nothing attacking, confirm the
   dashboard is quiet. If a rule is chatty at idle, tune it now (see below).
2. **Attack** — run a technique from `detections/attack-matrix.md`
   (Kerberoast → AS-REP → DCSync → LSASS → lateral).
3. **Verify** — did the mapped rule fire? Check the dashboard's MITRE ATT&CK view
   (or `docker logs single-node-wazuh.manager-1`).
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

## Security of the detection stack (out of scope for the pentest)

You don't attack Wazuh, so it has to be the solid part of the lab:

- **Secrets in Vault only** (KV v2, AppRole, mTLS). No `.env`, nothing in the repo, never printed.
  Rotation is **manual** (`make rotate-secrets` + `make up`); automatic rotation is 🚧 planned.
- **Minimal exposure:** manager 1514/1515 only on the tailnet IP; indexer, API and Vault on
  loopback; dashboard on `192.168.1.80:443`, reachable via the on-host Twingate connector, with
  LAN hits rejected by a `DOCKER-USER` rule (see the firewall change log in [`CLAUDE.md`](CLAUDE.md)).
- **Locked agent enrollment:** the authd password (from Vault) is required to register.
- **Upstream pinned** to v4.11.1; TLS between all Wazuh components; `no-new-privileges`,
  per-service memory caps, `restart: unless-stopped`.

## Requirements

- Rocky host with Docker + Docker Compose v2 (`!override` support), `git`, `python3`, `openssl`,
  `curl`. No `vault` CLI is needed; it runs inside the container.
- For agents: Ansible with `ansible.windows` + `community.windows` (`make deps`) and WinRM to the hosts.
- For `make validate`: `xmllint` (libxml2), `python3` + `pyyaml`; `ansible-lint` optional.

## Notes / honest gaps

- **LLMNR/NBT-NS poisoning & mitm6** are strongest at the packet layer. These
  rules give an indirect view (NTLM burst); a Zeek/Suricata sensor would add
  full fidelity but needs RAM you don't have free right now — logged as a gap,
  not faked. See the matrix.
- **MITRE ATLAS** applies to the *AI-attacker* extension we discussed, not to
  these classic AD techniques. The matrix lists the ATLAS techniques to target
  when you add that phase.
- The stack is **live** on the Rocky host and the rules **load** in the real parser, but **no rule
  has been seen firing yet**: that needs agents. Open items are in
  [`documentation/detection.md`](../documentation/detection.md#current-state--open-items).
