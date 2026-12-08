# MakroNomad Digital — Cybersecurity Risk Assessment Engagement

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

## Contents

| # | Document | What it is |
|---|---|---|
| 01 | [Risk Assessment Plan](01-risk-assessment-plan.md) | Scope, rules of engagement, methodology (NIST SP 800-30) |
| 02 | [Findings](02-findings/) | Six technical findings, each with evidence + remediation |
| 03 | [Risk Register](03-risk-register.md) | The six risks, scored and ranked, cross-linked to findings |
| 04 | [Executive Report](04-executive-report.md) | Business impact, prioritized roadmap, indicative costs |

## How to reproduce the whole thing

1. Deploy the base domain: `make azure` (or `make up-local`) — see the main [README](../README.md).
2. Layer the scenario pieces you want:
   - `make scenario-makronomad` — reframes the domain as MakroNomad + plants the laptop/data findings
   - `make scenario-wordpress` — stands up the vulnerable WordPress site
3. Run the attacks in [`../documentation/walkthroughs/`](../documentation/walkthroughs/) and the
   companion [ad-pentest-lab](https://github.com/mrblue223/ad-pentest-lab) write-ups.
4. Capture evidence as you go:
   - **Raw loot** (hashes, tickets, secretsdump) stays in the gitignored `evidence/` folder — it is
     deliberately never committed (see the repo's `.gitignore` and security model).
   - **Curated, redacted screenshots** for the write-ups go in
     [`screenshots/`](screenshots/) (committed, portfolio-safe) and are referenced from each finding.

---

*Scenario and company are fictional. All credentials are deliberately weak lab values and
must never be reused. Deploy only in an isolated environment you own.*
