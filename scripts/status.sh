#!/usr/bin/env bash
# =============================================================================
#  status.sh — concrete end-to-end health check for the lab.
#  Catches the usual "nothing works" causes in order: tailscaled down, DC
#  unreachable, AD not answering, GLPI not serving. Read-only; safe to re-run.
#  Usage: make status   (or: ./scripts/status.sh)
# =============================================================================
set -u
DC="${DC:-10.0.2.10}"
GLPI="${GLPI:-10.0.2.12}"
ok(){ printf '  \033[32mOK\033[0m   %s\n' "$1"; }
bad(){ printf '  \033[31mFAIL\033[0m %s\n' "$1"; [ -n "${2:-}" ] && printf '        -> %s\n' "$2"; }

echo "== Tailscale daemon =="
if tailscale status >/dev/null 2>&1; then ok "tailscaled is running"
else bad "tailscaled not running" "sudo systemctl enable --now tailscaled && sudo tailscale up --accept-routes"; fi

echo "== HYDRA-DC in the tailnet =="
if tailscale status 2>/dev/null | grep -qi 'hydra-dc'; then ok "marvel-hydra-dc seen (subnet router)"
else bad "HYDRA-DC not in tailnet" "start the lab (make azure-start) and give it ~3 min, or re-auth: sudo tailscale up --accept-routes"; fi

echo "== DC reachable ($DC) =="
if ping -c1 -W2 "$DC" >/dev/null 2>&1; then ok "ping $DC"
else bad "cannot reach $DC" "VMs started? (make azure-start). Route accepted? (sudo tailscale up --accept-routes)"; fi

echo "== Active Directory auth =="
if command -v nxc >/dev/null 2>&1; then
  if nxc smb "$DC" -u fcastle -p Password1 -d MARVEL.local 2>/dev/null | grep -q '\[+\]'; then ok "fcastle authenticates to MARVEL.local"
  else bad "AD auth failed" "DC still booting (wait ~3 min after azure-start) or domain not configured (make configure INV=azure_generated.yml)"; fi
else bad "nxc (netexec) not installed" "pipx install netexec"; fi

echo "== GLPI service desk (http://$GLPI/) =="
CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://$GLPI/" 2>/dev/null)"
case "$CODE" in
  200|30[12]) ok "GLPI responding (HTTP $CODE)";;
  000|'')     bad "GLPI not reachable" "SPIDERMAN up? run the IT-ops layer: make scenario-glpi INV=azure_generated.yml";;
  *)          bad "GLPI returned HTTP $CODE" "check Apache on SPIDERMAN (ssh in: sudo systemctl status apache2)";;
esac
echo
echo "Login: glpiadmin via AD (Login source = MARVEL.local), or break-glass glpi (Internal). See documentation/glpi.md."
