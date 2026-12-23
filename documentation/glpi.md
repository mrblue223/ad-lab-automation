# GLPI service desk (SPIDERMAN, Linux)

The IT-ops layer runs a real **GLPI** instance — the open-source IT service
desk + asset inventory that's common in Québec cégeps, municipalities and SMBs.
SPIDERMAN, formerly a second Windows workstation, is rebuilt as an Ubuntu VM
hosting it.

Everything is infrastructure-as-code: Terraform builds the VM, Ansible installs
and configures GLPI. No clicking through the web installer.

## What changed vs. the base lab

| | Before | After |
|---|---|---|
| SPIDERMAN (10.0.2.12) | Windows 11 workstation, domain-joined | Ubuntu 24.04 VM running GLPI |
| THEPUNISHER (10.0.2.11) | Windows workstation | unchanged — still the domain workstation |
| HYDRA-DC (10.0.2.10) | Domain controller | unchanged |
| vCPU | 2 + 1 + 1 = 4 | 2 + 1 + 1 = 4 (GLPI is 1 vCPU) |
| Cost | all Windows | **lower** — SPIDERMAN drops the Windows licence fee |

SPIDERMAN is **not** domain-joined and is **not** touched by `site.yml`. It's a
separate, optional scenario layer, exactly like the MakroNomad scenarios.

## Access & security

- **Private-only.** No public IP. Reached over your tailnet via HYDRA-DC (which
  advertises `10.0.2.0/24`), same as every other lab host. Designed for the
  default `access_mode = "tailscale"`.
- **SSH key, not password.** Terraform generates an RSA-4096 keypair, writes the
  private key to `ansible/inventory/glpi_ssh_key` (gitignored, `0600`), and the
  generated inventory's `glpi` group references it. Nothing to type, nothing to
  commit.

## Spin it up

```bash
# 1. Base lab (unchanged) — builds all three VMs incl. the Linux SPIDERMAN,
#    and configures the MARVEL.local domain on HYDRA-DC + THEPUNISHER.
make setup          # once
make azure

# 2. Collections (once) — needs community.general + community.mysql
make deps

# 3. Install GLPI on SPIDERMAN (the IT-ops scenario layer)
make scenario-glpi INV=azure_generated.yml
```

Then browse to **`http://10.0.2.12/`** over your tailnet.

Admin login is the AD account `glpiadmin`; the default demo accounts are disabled and `glpi`
becomes a strong break-glass account. See [Access control & logging in](#access-control--logging-in).

## Access control & logging in

GLPI is the **IT-ops layer**, out of scope of the deliberately-vulnerable domain, so it is
configured the way you would at a real MSP — identity in **Active Directory**, least privilege,
no weak defaults. The `glpi_server` role applies all of this on every run (identity values in
[`ansible/playbooks/vars/glpi-identity.yml`](../ansible/playbooks/vars/glpi-identity.yml)):

| Account | Type | Use |
|---|---|---|
| `glpiadmin` | **AD** account in the `GLPI Admins` group, Super-Admin in GLPI | your normal admin login |
| `glpi` | local **break-glass** super-admin, strong password, kept active | only when AD/LDAP is unreachable |
| `tech`, `normal`, `post-only` | default demo accounts | **disabled** |

- **Normal login:** `glpiadmin` / its password (set in `vars/glpi-identity.yml`), **Login source =
  MARVEL.local**. The account lives in AD; GLPI authenticates it over LDAP and the role grants it
  the Super-Admin profile.
- **Break-glass login:** `glpi` / the strong `glpi_breakglass_password`, **Login source = Internal
  database**. For when AD is down — not the default `glpi/glpi`.
- **Change a password or add an admin:** do it **in Active Directory** (new user -> add to the
  `GLPI Admins` group), or edit `vars/glpi-identity.yml`, then re-apply the layer:

  ```bash
  make scenario-glpi INV=azure_generated.yml
  ```

  No manual database edits — everything flows from AD and the role. Change the placeholder
  passwords in `vars/glpi-identity.yml` before any real exposure.

## Cost control

GLPI is a 1-vCPU Linux VM. As with the rest of the lab:

```bash
make azure-stop     # deallocate everything when you're done (stop paying compute)
make azure-start    # bring it back
make azure-down     # destroy entirely -> ~$0
```

GLPI's data lives on the VM's OS disk, so `azure-stop` keeps your tickets and
inventory; `azure-down` wipes them.

## Notes

- GLPI version is pinned in `ansible/roles/glpi_server/defaults/main.yml`
  (`glpi_version`). Bump it as new 10.x releases land.
- The VM pulls packages from Ubuntu's mirrors and GLPI from GitHub releases over
  the subnet's default outbound — no NAT gateway required.
- If `terraform validate` flags the Ubuntu image SKU for your region, list valid
  ones with: `az vm image list-skus -l <region> -p Canonical -f ubuntu-24_04-lts -o table`
  and set `glpi_image` in `terraform/terraform.tfvars`.
