#!/usr/bin/env bash
#
# sgpt-explain.sh - OPTIONAL AI-assisted triage. Pipe a Wazuh alert (JSON) in and
# get a plain-English "what is this / how worried should I be / what next".
#
#   tail -f /var/ossec/logs/alerts/alerts.json | ./triage/sgpt-explain.sh
#   echo '<one alert json>' | ./triage/sgpt-explain.sh
#
# ⚠️  PRIVACY + COST - READ BEFORE USING ON ANYTHING REAL
# -------------------------------------------------------
# sgpt sends the text you pipe it to whatever LLM backend it's configured for.
# With the default (OpenAI) that means (a) it costs API credits per call, and
# (b) ALERT CONTENT - hostnames, usernames, IPs - LEAVES YOUR NETWORK. For a
# lab that's fine. For anything approaching real data, point sgpt at a LOCAL
# model so nothing leaves the box:
#     export OPENAI_BASE_URL=http://localhost:11434/v1   # ollama
#     export DEFAULT_MODEL=llama3.1
# This is a convenience for learning, NOT a detection control. Never let it
# auto-action anything - it explains, you decide.
#
set -euo pipefail

command -v sgpt >/dev/null || { echo "sgpt not installed: pipx install shell-gpt" >&2; exit 1; }
command -v jq   >/dev/null || { echo "jq not installed" >&2; exit 1; }

ROLE="You are a SOC analyst. Given one Wazuh alert JSON, reply in <=6 lines: \
(1) what fired in plain English, (2) the MITRE technique and why, \
(3) likelihood it's a real attack vs noise in a pentest lab, \
(4) the single best next verification step. No preamble."

while IFS= read -r line; do
  [[ -z "$line" ]] && continue
  # Only process lines that parse as JSON with a rule.id (skip partials).
  echo "$line" | jq -e '.rule.id' >/dev/null 2>&1 || continue
  summary="$(echo "$line" | jq -c '{rule: .rule, agent: .agent.name, data: (.data // {})}')"
  echo "──────── alert $(echo "$line" | jq -r '.rule.id') · $(echo "$line" | jq -r '.rule.description') ────────"
  printf '%s' "$summary" | sgpt --role-string "$ROLE" 2>/dev/null || \
    echo "(sgpt call failed - check backend/credits)"
  echo
done
