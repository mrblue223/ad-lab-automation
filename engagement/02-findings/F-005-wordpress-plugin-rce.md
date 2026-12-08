# F-005 — Unpatched WordPress plugin → remote code execution

| | |
|---|---|
| **Risk (register)** | 005 — Public WordPress site exploited via a known plugin flaw |
| **Severity** | **High** — Likelihood 5 × Impact 3 = **15** |
| **Affected asset** | Corporate public-facing WordPress website and the brand it carries |
| **Threat type** | Adversarial (automated, opportunistic) |
| **Status** | Confirmed in lab (`wordpress-vuln` scenario) |
| **MITRE ATT&CK** | T1190 Exploit Public-Facing Application · T1505.003 Web Shell |

## Summary

MakroNomad's marketing WordPress site is public, always online, and owned by marketing rather
than IT, so plugins are not patched on a routine (assumption A6). Automated bots constantly scan
for known-vulnerable plugins and exploit them within days of disclosure. The lab stands up a
WordPress instance with a deliberately outdated, known-vulnerable plugin to demonstrate the path
from scan to code execution.

## Attack narrative (lab)

1. Deploy the target: `make scenario-wordpress` (Docker) or the `wordpress-vuln` Ansible role on a
   Linux host — see [`../../scenarios/wordpress/`](../../scenarios/wordpress/).
2. Fingerprint WordPress and enumerate plugins/versions (e.g., `wpscan`).
3. Exploit the outdated plugin's known CVE to obtain a web shell / RCE.
4. Show impact options: defacement, malware to visitors, or using the host as a pivot.

> Evidence: [`../screenshots/F-005/`](../screenshots/F-005/)

## Business impact

- **Maintain Trust (3):** defacement or malware served to visitors embarrasses the brand and can
  get the domain blacklisted; cleanup cost. No client guest data is on this host (assumption).
- **If the site stores contact-form submissions or shares credentials with client systems,**
  Impact rises to 4 (score 20) — note this in scope.

## Remediation

1. **Routine patching** of WordPress core, themes, and plugins (the real fix is cadence, not the
   one plugin). Enable auto-updates for plugins where feasible.
2. Remove unused plugins/themes; a WAF in front of the site.
3. After any late patch, **check for indicators of compromise** — patching does not remove a
   backdoor already planted (the WP Rocket case: exploited six days after the fix).
4. Isolate the marketing site from internal/client systems.

## References

- In-class news tie-in: WP Rocket critical RCE, exploited days after patch (SecurityWeek / Patchstack).
