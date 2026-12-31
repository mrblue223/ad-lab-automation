# AD Lab Automation — MARVEL.local (Vagrant + Terraform)

One-command deployment of a deliberately-vulnerable Active Directory lab, **locally** with
Vagrant/VirtualBox **or** in the **cloud** with Terraform/Azure. Both paths share the same
Ansible configuration, so the domain comes out identical either way.

Companion to my [AD pentest write-ups](https://github.com/mrblue223/ad-pentest-lab) — this repo *builds* the lab those
attacks run against.

> ⚠️ Deliberately insecure by design (weak passwords, no SMB signing, Defender/firewall off,
> creds in a Description field). Deploy only in an isolated environment you own.
>
> ⚠️ **Everything here is fictional/synthetic.** The example client in the [engagement](engagement/)
> ("MakroNomad Digital"), its data, and all credentials are made up for training — not a real
> company, not real data, unaffiliated with any similarly-named real business. No real system or
> person was tested.

---

## Three ways to use this repo

1. **A vulnerable AD lab** — one command builds `MARVEL.local` locally or in Azure, attack-ready
   out of the box. Start at [Quick start](#quick-start).
2. **A full security engagement** — an optional scenario layer turns the lab into a client-style
   consulting deliverable for a fictional agency (*MakroNomad Digital*): a penetration test written
   up as a risk assessment plan, a prioritized **risk register**, and an **executive report**, with
   every risk backed by a real exploit here. Start at [`engagement/`](engagement/) or the
   [MakroNomad section](#makronomad-engagement-optional-scenario-layer) below.
3. **IT operations, remediation and monitoring (🚧 IN PROGRESS)** — MakroNomad hires us as its IT
   admin after the pentest: day-to-day IT (a **GLPI service desk + asset inventory**,
   onboarding/offboarding, department shares, GPO), remediation of every finding, and **Wazuh**
   monitoring that proves the fixes work. **Shipped so far:** SPIDERMAN rebuilt as a Linux GLPI
   server with the Windows hosts auto-inventoried and AD users synced over LDAP, and the
   **Vault + Wazuh server stack** running on a home Rocky host. Wazuh **agents and confirmed
   detections are not done yet.** See
   [What's new](#-completed--the-it-ops-layer-begins-glpi-service-desk), the
   [detection stack](#-built--the-detection-stack-vault--wazuh-server) and the
   [roadmap](#roadmap--it-operations-and-monitoring--in-progress) below.

The engagement pieces are **pick-and-choose** and never alter the base lab.

---

## What it builds

| Host | Role | OS | IP |
|------|------|----|----|
| HYDRA-DC | Domain Controller + AD CS | Windows Server 2022 | 10.0.2.10 |
| THEPUNISHER | Workstation | Windows 11 (Azure) / 10 (Vagrant) | 10.0.2.11 |
| SPIDERMAN | IT service desk + asset inventory (GLPI) | Ubuntu 24.04 (Azure) | 10.0.2.12 |

Fully configured: forest `MARVEL.local`, four users (incl. `tstark` as Domain Admin and
`SQL_Service` — a **Kerberoastable, RC4-forced, Domain-Admin** service account with its password
in its AD Description), the `hackme` share, an SPN, Defender + firewall off on the Windows hosts,
and THEPUNISHER domain-joined with `fcastle` seeded as local admin. (SPIDERMAN has been
decommissioned as a workstation and rebuilt as the Linux GLPI server — see the
[IT-ops layer](#-completed--the-it-ops-layer-begins-glpi-service-desk).)

**Every weakness is baked into the Ansible roles — a fresh `./deploy-azure.sh` is attack-ready
out of the box, no manual patching.** Full catalogue (intended attack + real-world mitigation per
item) in [documentation/vulnerabilities.md](documentation/vulnerabilities.md); step-by-step attack
write-ups under [documentation/walkthroughs/](documentation/walkthroughs/kerberoasting.md).

---

## Architecture

```
                    ┌─────────────────────────────┐
                    │   ansible/  (shared config) │
                    │  roles: domain_controller,  │
                    │         domain_member       │
                    │  group_vars/all.yml ← truth │
                    └──────────────┬──────────────┘
                                   │ WinRM
              ┌────────────────────┴──────────────-──────┐
              │                                          │
     ┌────────▼─────────┐                      ┌─────────▼────────┐
     │  vagrant/        │                      │  terraform/      │
     │  VirtualBox VMs  │                      │  Azure VMs       │
     │  (local)         │                      │  (cloud)         │
     └──────────────────┘                      └──────────────────┘
```

The **single source of truth** is [`ansible/group_vars/all.yml`](ansible/group_vars/all.yml) —
domain name, users, IPs, SPN, share, and which weakenings to apply. Change the lab there once and
both deploy paths follow.

---

## Quick start

### Cloud (Azure) — the one button ⭐

From your Kali (needs `az`, `terraform`, `ansible` + `pywinrm`, and **Tailscale**; run `az login`
first. See [the setup guide](documentation/setup/setup-guide.md), and do the one-time
[Tailscale steps](documentation/tailscale.md), including the tailnet policy):
```bash
make setup           # prompts for your values; writes ONLY gitignored files
./deploy-azure.sh
```
> **No secrets in this repo.** Your public IP, VM password, Tailscale key and region are entered
> at runtime and never committed. `make audit` checks the tree and full git history before you push.

The deploy script:
1. pre-flights image SKU, VM sizes, vCPU quota, and your Kali's Tailscale
2. `terraform apply` → VNet + DC + 2 workstations, **no public IPs, no inbound internet rules**
3. HYDRA-DC joins your tailnet as a subnet router for `10.0.2.0/24`, so you reach every host at its course IP
4. **auto-generates** the Ansible inventory (no copy/paste)
5. waits for WinRM, then Ansible builds the whole domain
6. prints `ATTACK_FROM_KALI.txt` (gitignored) with the lab addresses and verification commands

Then work straight from your home Kali, over the tunnel:
```bash
nxc smb 10.0.2.10 -u fcastle -p Password1 -d MARVEL.local
```
Fallback without Tailscale: `access_mode = "public"` in tfvars gives public IPs locked to your
/32, and `make azure-myip` keeps that rule following you.

**Stop paying when idle** (keeps the disks, stops compute billing):
```bash
make azure-stop      # az vm deallocate on all lab VMs
make azure-start     # resume
```
**Nuke it:** `./destroy-azure.sh`

> **Routed vs broadcast attacks:** from home over the tunnel you can run
> everything that's *routed* — LDAP enum, BloodHound, Kerberoasting, DCSync,
> pass-the-hash, psexec. The *broadcast* attacks (LLMNR/NBT-NS poisoning,
> NTLM relay, mitm6) need layer-2 adjacency and won't cross the internet — and
> Azure VNets drop broadcast/multicast entirely, so practise those on the local
> Vagrant path (see [security model](documentation/security-model.md)).

### Local (VirtualBox)
```bash
make up-local        # vagrant up (3 VMs) + ansible (the domain)
make destroy-local
```
Tight on disk? `cd vagrant && vagrant up hydra-dc` brings them up one at a time.

Prerequisites: `make deps` once to install the Ansible collections. `make help` lists all targets.

---

## Repo layout

```
ansible/
  group_vars/all.yml          # ← the entire lab definition
  site.yml                    # master playbook (DC first, then workstations)
  roles/
    domain_controller/        # promote forest, AD CS, users, SPN, share, GPO
    domain_member/            # static IP+DNS, domain join, local admin, weakenings
    glpi_server/              # LAMP + GLPI 10 on SPIDERMAN; native inventory + AD LDAP import
    glpi_agent/               # GLPI Agent on the Windows hosts (asset inventory)
  playbooks/itops-glpi.yml    # IT-ops layer: make scenario-glpi
  inventory/vagrant.ini       # (azure_generated.yml is written by Terraform)
vagrant/Vagrantfile           # local VirtualBox path
terraform/*.tf                # Azure path (RG, VNet, NSG, DC + workstation + GLPI VM, WinRM)
terraform/scripts/            # per-VM bootstrap (WinRM/HTTPS; Tailscale subnet router on the DC)
scripts/azure-preflight.py    # size / disk-controller / quota checks
scripts/tailnet-check.py      # Kali + subnet-router tunnel checks (make azure-tailnet)
scripts/azure-myip.sh         # make azure-myip (public-mode fallback)
documentation/                # setup, runbook, troubleshooting, security model,
                              #   vulnerabilities.md + walkthroughs/ (the attack docs)
Makefile                      # one-command entrypoints (make help)
engagement/                   # MakroNomad consulting deliverable (plan, findings, register, exec report)
scenarios/wordpress/          # optional vulnerable WordPress target (Docker or VM)
ansible/playbooks/            # optional, pick-and-choose scenario playbooks
itops/                        # 🚧 planned: IT ops runbooks, KB, remediation status (#6)
detection/                    # Vault + Wazuh detection stack on the Rocky host (documentation/detection.md)
```

---

## MakroNomad engagement (optional scenario layer)

On top of the base lab, this repo includes a full **client-style security engagement** that
turns the lab into a portfolio piece: a penetration test of a fictional agency, written up as a
risk assessment plan, a prioritized **risk register**, and an **executive report** — with every
risk score backed by a real exploit in this lab. See [`engagement/`](engagement/).

The scenario pieces are **pick-and-choose**. Deploy the base domain first, then layer only what
you want:

```bash
make azure                      # (or make up-local) — base MARVEL.local domain
make engagement-up INV=azure_generated.yml   # the WHOLE estate, chained: domain + client-data + WordPress
# or layer pieces individually:
make scenario-makronomad INV=azure_generated.yml   # client-data + lost-laptop findings on the workstations
make scenario-wordpress         # vulnerable WordPress on THIS host via Docker (port 8080)
```

The findings are not six separate issues — they form **one intrusion**: public WordPress (or a
phishing email) → first domain creds → Kerberoast the over-privileged contractor account → Domain
Admin → ransomware, then plaintext cloud creds on a workstation → a misconfigured bucket →
hotel-guest-data theft. The full narrative, with a kill-chain diagram and MITRE ATT&CK mapping, is
[`engagement/02-findings/00-attack-chain.md`](engagement/02-findings/00-attack-chain.md).

| Scenario | Backs finding | Deploys |
|---|---|---|
| `scenario-makronomad` | F-003 / F-006 (+ F-001 chain) | synthetic guest data, plaintext cloud creds, loose share on existing workstations |
| `scenario-wordpress` / `-vm` | F-005 | deliberately outdated WordPress + a vulnerable plugin you pick |
| base lab (`site.yml`) | F-002 / F-004 | the AD compromise chain (Kerberoast → DCSync → DA) |

Cloud storage exposure (F-001) is reproduced in your own AWS/Azure account — see
[`engagement/02-findings/F-001-cloud-storage-exposure.md`](engagement/02-findings/F-001-cloud-storage-exposure.md).

---

## Roadmap — IT operations and monitoring (🚧 IN PROGRESS)

### ✅ Completed — the IT-ops layer begins: GLPI service desk

*Shipped Dec 14, 2026.* The first IT-ops chapter is built and merged — an optional layer, run with
one command (`make scenario-glpi INV=azure_generated.yml`), that never touches the attack surface:

- **SPIDERMAN decommissioned as a Windows workstation and rebuilt as an Ubuntu 24.04 VM** running
  **GLPI 10.0.18** (IT service desk + CMDB) on a LAMP stack — installed **headless via GLPI's
  console**, entirely as code. No public IP; reached over the tailnet like the rest of the lab.
- **Native asset inventory:** **GLPI Agent 1.21** deployed to HYDRA-DC and THEPUNISHER over WinRM.
  Both Windows hosts auto-report full hardware + software inventory (OS, CPU, serials, ~66 software
  entries) into **Assets → Computers**. GLPI's native inventory is enabled as part of the role
  (it ships *off* by default).
- **Active Directory integration:** GLPI wired to `MARVEL.local` over **LDAP**, binding
  least-privilege as `fcastle@MARVEL.local` (UPN — GLPI mangles `DOMAIN\user` binds). The domain
  users (`tstark`, `fcastle`, `pparker`, `SQL_Service`, …) sync into **Administration → Users** via
  `glpi:ldap:synchronize_users`, carrying their names from AD.
- **Fully reproducible:** tearing the lab down resets GLPI's data; `make scenario-glpi` restores the
  whole service desk — server, agents and AD sync — from nothing. Details in
  [documentation/glpi.md](documentation/glpi.md).

### ✅ Built — the detection stack (Vault + Wazuh server)

The SIEM **server side** is built and running on a home Rocky Linux host (tailnet `wazuh`,
`100.71.229.86`), from [`detection/`](detection/). Full doc:
**[documentation/detection.md](documentation/detection.md)**.

- **One command:** `make up` (in `detection/`, on the Rocky host) brings up Vault, bootstraps it,
  and starts Wazuh (indexer, manager, dashboard). It is idempotent: a re-run changes nothing.
- **Vault-backed secrets over mTLS:** every Wazuh password lives only in Vault (KV v2), read
  by an AppRole over mutual TLS and injected into the environment at start-up. No `.env`, nothing
  in the repo. Rotation is **manual** (`make rotate-secrets`); automatic rotation is 🚧 planned.
- **Locked-down exposure:** the manager listens on 1514/1515 **only** on the tailnet IP. The
  indexer, API and Vault are loopback-only. The dashboard is reachable **only via Twingate**; a
  direct LAN hit is refused by a `DOCKER-USER` firewall rule.
- **Verified live:** Vault unsealed, indexer `green`, manager API and dashboard logins succeed,
  0 container restarts. The custom ATT&CK rules **load** in the real parser (`make test-rules`).

**Not done yet (🚧):** no agents report, so no detection has been **seen firing**. Agent rollout
(`make deploy-agents`, HYDRA-DC + THEPUNISHER) is blocked on three prerequisites, recorded in
[detection.md › open items](documentation/detection.md#current-state--open-items):

1. a **tailnet grant** from `tag:adlab` / `10.0.2.0/24` to the manager on TCP 1514/1515 (the
   [documented policy](documentation/tailscale.md) deliberately grants nothing with the lab as the
   source);
2. the **Rocky host doesn't accept the tailnet subnet route** to `10.0.2.0/24`, so the playbook
   can't reach the Windows hosts from there;
3. **no real `hosts.ini`** for the agent play, only an example.

> 🚧 **Still in progress.** The remaining pieces below are tracked in
> [#6 — IT ops layer](https://github.com/mrblue223/ad-lab-automation/issues/6) and
> [#7 — Wazuh SIEM](https://github.com/mrblue223/ad-lab-automation/issues/7). Like the engagement,
> every piece is an **optional layer**: the base lab stays vulnerable and PNPT-ready.

The engagement becomes a three-chapter story — **assess → remediate → verify**:

1. **Assess (done):** the pentest and business deliverables in [`engagement/`](engagement/).
2. **Remediate and operate (🚧 — GLPI service desk ✅ done):** MakroNomad hires us as its IT admin.
   We run day-to-day IT (the GLPI service desk + asset inventory is live) and fix every finding.
3. **Verify (🚧):** Wazuh shows the attacks being detected, then failing once the domain is hardened.

| Piece | What it does | Fixes / proves | Status |
|---|---|---|---|
| `make scenario-itops` | Department OUs and groups, ~15 synthetic MakroNomad staff, onboarding/offboarding PowerShell, expiring contractor accounts, least-privilege department shares, GPO drive mappings | F-004, F-006 | 🚧 In progress |
| `make scenario-hardened` | De-privileged AES-only service account, SMB signing, LLMNR off, Defender and firewall on, LAPS, BitLocker, tested backup and restore | F-002, F-003, F-004, F-006 | 🚧 In progress |
| `make scenario-glpi` | **GLPI 10 service desk + CMDB** on SPIDERMAN (Linux); GLPI Agent inventory on the Windows hosts; AD users synced over LDAP | Day-to-day IT, asset mgmt | ✅ **Done** |
| Wazuh server stack (`detection/`, `make up`) | Self-hosted Vault + Wazuh (indexer, manager, dashboard) on the Rocky host; Vault-backed secrets over mTLS; manager on the tailnet only (1514/1515); dashboard Twingate-only | Monitoring platform | ✅ **Built** — running and verified ([detection.md](documentation/detection.md)) |
| Wazuh agents (`make deploy-agents`) | Sysmon + audit policy + Wazuh agent on **HYDRA-DC and THEPUNISHER**, reporting to the manager over the tailnet. SPIDERMAN (Linux) has no agent yet. There is no `make scenario-wazuh` target; the entrypoints live in `detection/` | Monitoring | 🚧 **Blocked**: tailnet grant, tailnet subnet route on the Rocky host, real `hosts.ini` (see above) |
| Wazuh detections | Custom ATT&CK-mapped rules 100100–100112 (Kerberoasting, AS-REP roasting, DCSync, LSASS access, PsExec-style services, Defender tampering, NTLM relay / pass-the-hash bursts, password spraying, privileged-group changes); [rule ↔ ATT&CK ↔ trigger matrix](detection/detections/attack-matrix.md). Later: inventory, AD change audit trail, FIM, CIS/SCA before/after | Before/after evidence | 🚧 Rules **written and loading** (`make test-rules`); **not yet seen firing**, which needs agents |
| `itops/` docs | Runbooks, knowledge-base articles, and a remediation status table linking each finding to its fix and evidence | All findings | 🚧 In progress |

**IT-ops architecture** (GLPI ✅ live · Wazuh server ✅ running · Wazuh agents 🚧 not deployed)

```
 Azure lab (10.0.2.0/24)                        Home: Rocky Linux host "wazuh"
 ┌────────────────────────────────┐             ┌───────────────────────────────────┐
 │ HYDRA-DC     AD + file shares  │── Wazuh ───▶│ Wazuh manager 100.71.229.86:1514/5│
 │ THEPUNISHER  workstation       │   agents    │ Wazuh indexer + dashboard         │
 │ SPIDERMAN    GLPI service desk │  (planned,  │ Vault (secrets, mTLS)             │
 └────────────────────────────────┘  tailnet    │ dashboard 192.168.1.80:443        │
               ▲                     only)      └─────────────────▲─────────────────┘
               │ RDP / WinRM / attacks                            │ Twingate only
               │ over the tailnet                                 │ (admin :22, dashboard :443)
 Kali ─────────┴──────────────────────────────────────────────────┘
   + Terraform / Ansible

 GLPI (self-hosted on SPIDERMAN): service desk + asset inventory, AD users synced over LDAP
 Detection stack details, access model and open items: documentation/detection.md
```

> The 4-vCPU quota leaves no room for a dedicated file server, so department shares live on
> HYDRA-DC (MakroNomad's "file server" in the engagement). Findings F-001 (cloud storage) and
> F-005 (WordPress) sit outside the AD lab and will get remediation runbooks.

---

## Cost note (Azure)

Defaults are sized for a 4-vCPU (Free Trial / Student) quota: DC `Standard_D2als_v7`
(2 vCPU) + 2 × `Standard_F1as_v7` (1 vCPU). Compute bills only while running — **deallocate when
idle** and stopped VMs cost just disk. By default nothing is reachable from the internet: access
is only through your tailnet, and the tailnet policy confines the lab. See
[security model](documentation/security-model.md).

---

## Design notes

- **Why Ansible as the shared layer?** It configures Windows over WinRM identically whether the VM
  is local (Vagrant) or in Azure (Terraform). Write the AD logic once, deploy anywhere.
- **Idempotent:** re-running the playbook converges to the same state rather than erroring.
- **Order enforced:** the DC play fully completes (promotion + reboot) before workstations attempt
  to join — the `microsoft.ad.domain`/`membership` modules handle the reboots.
- **Same subnet on purpose:** both paths put all hosts in `10.0.2.0/24`. Locally that gives
  LLMNR/NBT-NS poisoning and relay the layer-2 adjacency they need (Azure can't carry broadcast).
- **One privileged credential:** domain joins + AD CS run as `lab_admin_user` (`MARVEL\tstark`)
  from `group_vars/all.yml`, so nothing depends on the platform's built-in Administrator.

Full docs: [`documentation/`](documentation/README.md).

---

*Built as IaC practice alongside PNPT prep. Teardown-and-rebuild in minutes, local or cloud.*
