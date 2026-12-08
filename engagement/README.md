# MakroNomad Digital — Cybersecurity Risk Assessment Engagement

> ## ⚠️ This is entirely fictional
> **MakroNomad Digital is a made-up company invented for a cybersecurity training exercise.** It is
> not a real business, and it is **not affiliated with, and should not be confused with, any real
> organization of a similar name** (for example, the unrelated real "Makro" brand or "Makro
> Agency"). Everything here is fictional or synthetic:
> - the company, its staff, clients, and "hotel guest data" (all fake records — no real personal data)
> - every credential, API key, and password (deliberately weak lab values — never reused anywhere real)
> - the findings, scores, and incident narrative (produced against a self-owned, isolated lab)
>
> No real system, person, client, or third party was tested. This repository is an educational
> portfolio project only.

---

A full, client-style security engagement built on top of this lab. It takes the
deliberately-vulnerable environment this repo deploys, runs a real penetration test
against it, and turns the technical findings into the business deliverables a consultant
actually hands a client: a risk assessment plan, a prioritized risk register, and an
executive report.

> **Why this exists.** Most lab portfolios stop at "I broke into the box." This one
> continues to the part employers pay for: *translating technical findings into business
> risk a non-technical owner can act on.* Every risk score in the register is backed by a
> real exploit in this lab, not a hypothetical.

---

## The client (scenario)

**MakroNomad Digital** — a fictional 15-person marketing agency in Montreal that builds and
hosts websites and booking systems for boutique hotels, and manages hotel **guest data**
(names, contact details, stay dates) on its clients' behalf. It has grown fast with no
formal security program and has hired us to produce its first risk register.

This mirrors a real SMB threat profile: cloud-hosted client data, an internal Windows
domain, remote staff on laptops, a public WordPress site, and third-party contractors with
too much access.

## How the lab maps to the client

| MakroNomad asset (scenario) | Lab component (this repo) |
|---|---|
| Internal Windows domain, file server, staff workstations | `MARVEL.local` — DC + 2 workstations (base lab) |
| Over-privileged contractor / service account | `SQL_Service` (Kerberoastable, Domain Admin) |
| Staff laptop with cached client data + cloud creds | planted by the `makronomad-internal` scenario |
| Cloud-hosted client/guest data | AWS S3 / Azure blob (see finding F-001) |
| Public corporate WordPress site | `wordpress-vuln` scenario (Docker or VM) |

> The base lab is Windows AD. MakroNomad uses macOS endpoints; that difference is noted in
> scope (F-002/F-003). The directory, server, and identity tier — where the serious
> compromise happens — is modeled faithfully.

---

## Contents — read it like a report

A real engagement is read top-down: the executive gets the outcome, the technical reader follows
the intrusion, the owner gets a plan. Follow that order:

| # | Document | Audience | What it is |
|---|---|---|---|
| 00 | [Executive Report](04-executive-report.md) | Leadership | The outcome: what we found, what it costs, what to do first |
| 01 | [Risk Assessment Plan](01-risk-assessment-plan.md) | All | Scope, rules of engagement, methodology (NIST SP 800-30) |
| 02 | [**Attack Chain**](02-findings/00-attack-chain.md) | Technical | The single intrusion that chains all six findings, with kill-chain diagram + MITRE ATT&CK |
| 03 | [Findings](02-findings/) | Technical | The six findings in detail, each with evidence, ATT&CK, remediation |
| 04 | [Risk Register](03-risk-register.md) | All | The six risks scored and ranked, cross-linked to findings |

**One-line summary of the result:** a single attacker can go from the public WordPress site (or one
phishing email) to **full domain compromise and theft of hotel guest data** — two Critical, two
High, two Moderate risks, all chained, all fixable by breaking the path early.

## How to reproduce the whole thing

1. Deploy the base domain: `make azure` (or `make up-local`) — see the main [README](../README.md).
2. **Stand up the whole estate in one command:**
   ```bash
   make engagement-up INV=azure_generated.yml    # domain + client-data + WordPress, chained
   ```
   or layer pieces individually (`make scenario-makronomad`, `make scenario-wordpress`).
3. Run the intrusion **in order** following [`02-findings/00-attack-chain.md`](02-findings/00-attack-chain.md):
   web/phish → first creds → Kerberoast the contractor account → Domain Admin → ransomware, then the
   laptop creds → cloud bucket → guest-data exfil. Step-by-step attacks are in
   [`../documentation/walkthroughs/`](../documentation/walkthroughs/) and the companion
   [ad-pentest-lab](https://github.com/mrblue223/ad-pentest-lab) write-ups.
4. Capture evidence as you go:
   - **Raw loot** (hashes, tickets, secretsdump) stays in the gitignored `evidence/` folder — it is
     deliberately never committed (see the repo's `.gitignore` and security model).
   - **Curated, redacted screenshots** for the write-ups go in
     [`screenshots/`](screenshots/) (committed, portfolio-safe) and are referenced from each finding.

---

*Scenario and company are fictional. All credentials are deliberately weak lab values and
must never be reused. Deploy only in an isolated environment you own.*
