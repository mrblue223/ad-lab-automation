# Vulnerable WordPress — MakroNomad corporate site (F-005)

Stands up MakroNomad's public marketing site with an outdated core and a known-vulnerable
plugin, so you can demonstrate the scan → exploit path for **finding F-005** (and risk 005 in the
register).

> ⚠️ Deliberately insecure. Run only on an isolated host you own. Not internet-facing.

## Option A — Docker (easiest, runs anywhere)

```bash
cd scenarios/wordpress
docker compose up -d          # site on http://localhost:8080
```

Finish setup in the browser (or with wp-cli below), then **install a specific vulnerable plugin**
so there is a real CVE to exploit. Pick a plugin + version with a public PoC from
[WPScan](https://wpscan.com/) or Exploit-DB, place its zip in `./plugins/`, and activate it:

```bash
# example with wp-cli inside the container (replace with your chosen plugin/version)
docker compose exec wordpress bash -lc '
  cd /var/www/html &&
  curl -L -o /tmp/p.zip "https://downloads.wordpress.org/plugin/<plugin>.<version>.zip" &&
  wp plugin install /tmp/p.zip --activate --allow-root'
```

Tear down: `docker compose down -v`.

## Option B — Ansible on a Linux VM (fits the IaC story)

If you'd rather provision a host (e.g., a small Ubuntu VM — a cheap cloud instance, or add one to
your Terraform), use the role:

```bash
cd ansible
ansible-playbook -i inventory/<your-linux-inventory> playbooks/wordpress-vuln.yml
# or: make scenario-wordpress-vm INV=<your-linux-inventory>
```

The role (`ansible/roles/wordpress_vuln`) installs Apache/PHP/MariaDB + WordPress and leaves it
unpatched. You still choose and activate the specific vulnerable plugin (same reason as above:
the exploit should map to a real CVE you cite in the finding).

## Attack it (both options)

```bash
wpscan --url http://<target>:8080 --enumerate vp,u      # find the vulnerable plugin + users
# then run the public exploit / Metasploit module for the plugin+version you installed
```

Capture screenshots into `evidence/F-005/` at the repo root (gitignored, local only) and reference them from
[`../../engagement/02-findings/F-005-wordpress-plugin-rce.md`](../../engagement/02-findings/F-005-wordpress-plugin-rce.md).

## Honesty note

This scenario was authored but **not deployed/tested in the build environment** (no Docker/Linux
target there). The compose file and role are standard and should run as-is, but validate on first
deploy and adjust the plugin/version to a current PoC.
