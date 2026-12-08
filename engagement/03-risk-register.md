# Risk Register — MakroNomad Digital

**Version 1.0 (preliminary — scores provisional until assumptions A1-A7 are verified)**
Ranked highest to lowest score. Ties go to the risk whose harm reaches MakroNomad's clients.
Bands: **Critical 20-25 · High 13-19 · Moderate 5-12 · Low 1-4.**

| Rank | ID | Asset | Threat (source & event) | Vulnerability | L | I | Score | Finding |
|---|---|---|---|---|---|---|---|---|
| 1 | 001 | Hotel guest data in cloud storage | Adversarial: attacker finds a misconfigured bucket and steals guest data | Public/over-broad cloud storage; no cloud-security expertise (A4) | 4 | 5 | **20 Critical** | [F-001](02-findings/F-001-cloud-storage-exposure.md) |
| 2 | 002 | Internal domain, file server, all hosts | Adversarial: phishing foothold → domain compromise → ransomware | LLMNR + no SMB signing + flat admin + Defender-off; untrained staff (A2) | 4 | 5 | **20 Critical** | [F-002](02-findings/F-002-phishing-to-domain-compromise.md) |
| 3 | 004 | Client sites + contractor-reachable systems | Adversarial: compromised/malicious contractor credential | Over-privileged contractor account, Kerberoastable/RC4/DA (A5) | 3 | 5 | **15 High** | [F-004](02-findings/F-004-contractor-supply-chain.md) |
| 4 | 005 | Corporate WordPress website | Adversarial: bots exploit a known plugin flaw | Outdated plugins; no patching routine (A6) | 5 | 3 | **15 High** | [F-005](02-findings/F-005-wordpress-plugin-rce.md) |
| 5 | 003 | Staff laptop (client data + cloud creds) | Accidental: laptop lost/stolen, then abused | No full-disk encryption / MDM; plaintext creds on disk (A3) | 3 | 4 | **12 Moderate** | [F-003](02-findings/F-003-lost-laptop-credentials.md) |
| 6 | 006 | Client files handled off-site | Accidental: employee copies files to personal cloud/email | No data-handling policy or DLP (A7) | 3 | 4 | **12 Moderate** | [F-006](02-findings/F-006-data-handling.md) |

## Heat map

```
 I →      1     2     3     4     5
 L 5                  005
 L 4                        001 002
 L 3                  (006,003 at I4)   004
 L 2
 L 1
```
(001 & 002 at L4/I5 = 20; 004 at L3/I5 = 15; 005 at L5/I3 = 15; 003 & 006 at L3/I4 = 12.)

## Tie-break rationale

- **001 over 002:** the data belongs to clients and their guests, so the harm reaches beyond
  MakroNomad.
- **004 over 005:** its impact spreads to *every* client.
- **003 over 006:** the stored cloud credentials can open the wider client environment, not just a
  few files.

## Scoring note

Every score is backed by a proven exploit in the lab (see each linked finding) and uses the
Likelihood/Impact anchors in the [risk assessment plan](01-risk-assessment-plan.md). Scores stay
provisional until the assumptions are confirmed with the client; each finding records the what-if
that would move its score.
