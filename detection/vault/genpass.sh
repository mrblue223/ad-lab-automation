#!/usr/bin/env bash
#
# genpass.sh - print one random password that satisfies the Wazuh API policy
# (8-64 chars, >=1 upper, lower, digit AND symbol; otherwise the manager fails
# with "Error 5007 - Insecure user password provided" and crash-loops).
# Symbols are limited to . - _ : safe unquoted in env vars, YAML, and argv.
#
set -euo pipefail
exec python3 -c '
import secrets, string
sym = ".-_"
alphabet = string.ascii_letters + string.digits + sym
while True:
    p = "".join(secrets.choice(alphabet) for _ in range(28))
    if (any(c.isupper() for c in p) and any(c.islower() for c in p)
            and any(c.isdigit() for c in p) and any(c in sym for c in p)):
        print(p)
        break
'
