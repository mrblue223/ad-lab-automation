#!/usr/bin/env bash
# IaC: Wazuh host tailnet identity + prerequisites. Run on the Rocky box. Idempotent.
set -euo pipefail
TS_HOSTNAME="${TS_HOSTNAME:-wazuh}"
sudo systemctl unmask tailscaled 2>/dev/null || true
sudo systemctl enable --now tailscaled
# Sets the tailnet machine name AND completes auth (opens a login URL if logged out).
sudo tailscale up --hostname="$TS_HOSTNAME" ${TS_AUTHKEY:+--authkey="$TS_AUTHKEY"}
echo "Tailnet name: $TS_HOSTNAME   IP: $(tailscale ip -4 2>/dev/null)"
