# Runbook

## Admin workstation & the ADUC unlock workflow

A help desk does **not** RDP into a domain controller to manage users — that is
over-privileged. THEPUNISHER is set up as the **admin bench**: Remote Desktop is
enabled on it (the DC keeps RDP **off**), and RSAT installs **Active Directory
Users and Computers (ADUC)** + the AD PowerShell module there. Enabled by
`enable_rdp` / `install_rsat_tools` in `group_vars/all.yml`; apply with
`make configure INV=azure_generated.yml`.

Unlock a user the real-world way:

```bash
# RDP to the WORKSTATION (not the DC) — e.g. from Kali:
xfreerdp /v:10.0.2.11 /u:tstark /d:MARVEL /p:'<tstark pw>' /cert:ignore +clipboard
```

Then on THEPUNISHER: **Start -> Windows Tools -> Active Directory Users and
Computers** -> find the user -> right-click -> **Unlock Account** (and, if they
truly forgot it, **Reset Password**). ADUC talks to the DC over LDAP/RPC in the
background; you never log into the DC. The AD PowerShell module is there too, so
`Unlock-ADAccount <user>` works from the workstation as well.

---

## Daily resume (an already-built lab)

Most days you are **resuming**, not building. Do **not** run `make azure` to resume - its
pre-flight dies if Tailscale is not up, and it is for a first build or a config change. The
resume flow is:

```bash
sudo systemctl enable --now tailscaled      # Tailscale must be running FIRST
sudo tailscale up --accept-routes           # accept HYDRA-DC's 10.0.2.0/24 route
make azure-start                            # boot the deallocated VMs
# give AD DS ~3 minutes, then:
make status                                 # one concrete health check (below)
```

## `make status` - one concrete health check

Checks, in the order things usually break: tailscaled running, HYDRA-DC in the tailnet, the DC
reachable (ping), AD auth (fcastle), and GLPI serving. Every FAIL prints the fix. Run it whenever
"nothing works" so you fix the layer that is actually down instead of guessing.

## Common gotchas

- **`make azure` fails with "Fix Tailscale on this machine".** tailscaled is not running. Start it
  (`sudo systemctl enable --now tailscaled && sudo tailscale up --accept-routes`). To *resume* a
  built lab, use `make azure-start`, not `make azure`.
- **The GLPI scenario looks stuck on "Install LAMP stack".** It is not - apt is pulling Apache +
  MariaDB + PHP, which takes a few minutes. Do not Ctrl+C; let it reach `sync rc=0` near the end.
- **The lab is unreachable even though a DC node is online.** Rebuilds pile up duplicate Tailscale
  nodes (`marvel-hydra-dc`, `-1`, `-2`, ...) all still approved for `10.0.2.0/24`; if the primary
  route lands on a dead one, traffic fails. Delete the offline duplicates on the Machines page,
  keeping only the Connected one - see [tailscale.md](tailscale.md).
- **Cannot log into GLPI.** See [glpi.md](glpi.md) -> Logging in & resetting the password.

---

## Deploy

Before the **first** deploy, in tailscale mode (the default), do the one-time steps in
[tailscale.md](tailscale.md): Tailscale on your Kali with `--accept-routes`, the **tailnet
policy**, and an auth key.

```bash
make setup                 # once: access mode, region/RG, IP, VM password, Tailscale key
./deploy-azure.sh          # refuses to run until setup is done
```

Later runs don't need the Tailscale key. Re-run `make setup` whenever you want to change a value.

Expect about 10 minutes for Terraform and 20–30 minutes for Ansible. DC promotion, AD CS and
the workstation joins each involve a reboot. Every step is idempotent, so if something fails
partway, fix the cause and **simply re-run the script**.

Environment overrides:

| Variable | Use |
|---|---|
| `TS_AUTHKEY=tskey-auth-...` | Use this key for one run instead of the one stored by `make setup` |
| `ALLOWED_IP=203.0.113.45` | public mode: skip IP auto-detection |
| `WINRM_TIMEOUT=1800` | Wait longer for the tunnel and WinRM (default 1200 s) |

To re-run only the configuration step:

```bash
make configure INV=azure_generated.yml
```

## Verify from Kali

In tailscale mode the addresses are the course's own. In public mode, use the public IPs from
`ATTACK_FROM_KALI.txt`.

```bash
make azure-tailnet                                   # tunnel healthy? (tailscale mode)
DC=10.0.2.10; PUN=10.0.2.11; SPI=10.0.2.12
echo "$DC hydra-dc.marvel.local hydra-dc marvel.local" | sudo tee -a /etc/hosts
```

| Check | Command | Expected |
|---|---|---|
| Domain is up, fcastle authenticates | `nxc smb $DC -u fcastle -p Password1 -d MARVEL.local` | `[+] MARVEL.local\fcastle:Password1`, `(name:HYDRA-DC) (domain:MARVEL.local)` |
| Workstations joined, fcastle is local admin | `nxc smb $PUN $SPI -u fcastle -p Password1 -d MARVEL.local` | `(Pwn3d!)` on both |
| SMB signing not required on workstations | `nxc smb $PUN $SPI` | `(signing:False)` (the DC shows `signing:True`, as in the course) |
| Users + Description finding | `nxc ldap $DC -u fcastle -p Password1 -d MARVEL.local --users` | 4 lab users; SQL_Service description shows its password |
| SPN present (Kerberoastable) | `impacket-GetUserSPNs -dc-ip $DC MARVEL.local/fcastle:Password1` | `HYDRA-DC/SQL_Service.MARVEL.local:60111   SQL_Service` |
| Share | `nxc smb $DC -u fcastle -p Password1 -d MARVEL.local --shares` | `hackme` listed |
| AD CS | `nxc ldap $DC -u fcastle -p Password1 -d MARVEL.local -M adcs` | `MARVEL-HYDRA-DC-CA` found |
| tstark is DA | `nxc smb $DC -u tstark -p 'P@$$w0rd' -d MARVEL.local` | `(Pwn3d!)` |

If the Kerberos-based checks fail with `KRB_AP_ERR_SKEW`, see
[clock skew](troubleshooting.md#clock-skew-krb_ap_err_skew).

## Pause to save credits

A deallocated VM stops billing for compute. You keep paying for the disks (a few dollars a
month). Public mode also bills for its 3 Standard static IPs; tailscale mode has none.

```bash
make azure-stop            # az vm deallocate on every VM in rg-adlab-marvel
make azure-start           # resume
```

After `azure-start`, give it 2–3 minutes: HYDRA-DC rejoins your tailnet by itself and the DC
services start. You don't need to re-run Ansible.

**Your home IP changed?**
- *tailscale mode:* nothing to do. The tunnel doesn't depend on your IP.
- *public mode:* run `make azure-myip` (or `make setup`). It updates `allowed_source_ip` in the
  gitignored tfvars (keeping a gitignored `.bak`), then shows the NSG plan and asks you to
  confirm.

## Detection stack (Rocky host)

The Vault + Wazuh stack runs on the home Rocky host, not in Azure, and has its **own Makefile** in
`detection/`. Its `make status` is a different target from the lab's `make status` above. Run it
on the Rocky host:

```bash
ssh rocky 'cd ~/ad-lab-automation/detection && make status'   # containers + Vault Initialized/Sealed
ssh rocky 'cd ~/ad-lab-automation/detection && make up'       # (re)start everything; idempotent
```

The dashboard is at `https://192.168.1.80`, **via Twingate only**. Stopping the Azure lab
(`make azure-stop`) doesn't affect it. Agents aren't deployed yet (`make deploy-agents` is blocked
on three prerequisites). Operations, secrets, access and open items:
[detection.md](detection.md).

## Before pushing to GitHub

```bash
make audit                 # every commit on every ref + the working tree; exit 1 on any finding
```

It loads your real IP, VM password, Tailscale key and git identity **by value** from the
gitignored files and your git config, and checks they appear nowhere. It also looks for
key/token patterns, emails and non-documentation public IPs, and never prints a value. To check
extra personal strings (your handle, your email), list them one per line in
`.secrets/audit-strings`, which is gitignored.

## Destroy

```bash
./destroy-azure.sh         # asks you to type the RG name;  ./destroy-azure.sh -y  to skip
```

This deletes every resource in the lab RG and removes the generated inventory and
`ATTACK_FROM_KALI.txt`. In tailscale mode, also remove `marvel-hydra-dc` from your tailnet's
**Machines** page (the script reminds you). If the Terraform state is lost, delete the RG directly with
`az group delete -n rg-adlab-marvel`.
