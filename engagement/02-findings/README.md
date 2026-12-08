# Findings

Six findings, each proven by a real exploit in the lab and mapped to a row in the
[risk register](../03-risk-register.md). Severity uses the engagement bands
(Critical 20-25 · High 13-19 · Moderate 5-12 · Low 1-4).

**Read the [Attack Chain](00-attack-chain.md) first** — it shows how these six findings link into a
single intrusion (public web / phishing → Domain Admin → cloud guest-data theft), with a kill-chain
diagram and MITRE ATT&CK mapping. The findings below are the individual steps of that path.

| ID | Finding | Risk | L×I | Score |
|---|---|---|---|---|
| [F-001](F-001-cloud-storage-exposure.md) | Public cloud storage exposes hotel guest data | 001 | 4×5 | **20 Critical** |
| [F-002](F-002-phishing-to-domain-compromise.md) | Phishing foothold → full domain compromise (ransomware-ready) | 002 | 4×5 | **20 Critical** |
| [F-004](F-004-contractor-supply-chain.md) | Over-privileged contractor account → Kerberoast to Domain Admin | 004 | 3×5 | **15 High** |
| [F-005](F-005-wordpress-plugin-rce.md) | Unpatched WordPress plugin → remote code execution | 005 | 5×3 | **15 High** |
| [F-003](F-003-lost-laptop-credentials.md) | Lost/stolen laptop: unencrypted disk + cached cloud creds | 003 | 3×4 | **12 Moderate** |
| [F-006](F-006-data-handling.md) | Accidental data exposure via personal cloud / email | 006 | 3×4 | **12 Moderate** |

Findings are numbered by discovery order (F-001…F-006); the register ranks them by score.

## Evidence

Screenshots for each finding live in [`../screenshots/F-00X/`](../screenshots/). Replace the
placeholders with your own capture from the lab as you run each attack.
