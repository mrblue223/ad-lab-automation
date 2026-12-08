# Risk Assessment Plan — MakroNomad Digital

**Prepared by:** Security Consultant (portfolio author)
**Date:** 2026-12-08  **Version:** 1.0
**Framework:** NIST SP 800-30 Rev. 1, within the NIST RMF (SP 800-37 Rev. 2)

---

## 1. Organizational context

- **Organization:** MakroNomad Digital — digital marketing & web development agency
- **Size / location:** 15 employees, Montreal, Quebec
- **Key function:** builds and hosts websites and booking systems for boutique hotels; manages
  hotel **guest data** (names, contact details, stay dates) and internal business data.
- **Key information asset:** client hotel guest data — regulated under PIPEDA and Quebec Law 25.

## 2. Purpose & scope

**Purpose.** Identify, analyze, and prioritize the cybersecurity risks to MakroNomad's
operations, client data, and reputation, and deliver a ranked risk register that supports its
first formal security program and budget decisions.

**In scope**

- Internal Active Directory domain, file server, and staff workstations (modeled as `MARVEL.local`)
- Hotel guest data wherever MakroNomad stores it (cloud object storage, booking databases)
- Cloud-hosted client websites and underlying databases, including test/staging copies
- Corporate public WordPress website
- Third-party contractor access to development and production systems

**Out of scope**

- Hotel clients' own internal networks and systems (not owned by MakroNomad)
- The cloud provider's own infrastructure (shared-responsibility model)
- Physical/destructive testing and denial-of-service
- Social engineering of real staff (phishing is modeled, not executed against people)

**Endpoint note.** MakroNomad runs macOS endpoints; the lab models the Windows **domain,
server, and identity tier**, which is where privilege escalation and lateral movement occur.
Endpoint-specific findings (F-003) are written against that difference honestly.

## 3. Rules of engagement

- Testing is performed only against lab systems the author owns and controls.
- No testing of any real third-party, cloud-provider, or client asset.
- Lab is isolated to the author's private network / a locked-down `/32` (see
  [`../documentation/security-model.md`](../documentation/security-model.md)).
- All credentials used are public lab values; none are reused anywhere real.

## 4. Key assumptions

| # | Assumption | Verify by |
|---|---|---|
| A1 | Client/guest data is stored in cloud object storage with default/loose access | cloud config review |
| A2 | No security awareness training; no email filtering or endpoint protection | staff interview, tooling inventory |
| A3 | Laptops lack full-disk encryption and MDM; some cache client data + cloud creds | device review |
| A4 | AWS/cloud configs use defaults; not reviewed by a cloud-security specialist | config review |
| A5 | Third-party contractors hold standing access to production systems | account/permission review |
| A6 | WordPress plugins are not patched on a routine | plugin/version review |
| A7 | No data-handling policy or data-loss-prevention tooling | policy review |

*Scores in the register stay provisional until these are confirmed.*

## 5. Methodology (semi-quantitative, A-T-V)

1. **Asset identification** — catalog critical data, systems, infrastructure.
2. **Threat analysis** — adversarial, accidental, structural, environmental.
3. **Vulnerability assessment** — technical, human, organizational.
4. **Exploitation (lab)** — prove each vulnerability with a real attack; capture evidence.
5. **Scoring** — Likelihood (1-5) × Impact (1-5) = Risk Score (1-25).
6. **Prioritization** — rank by score; ties go to the risk whose harm reaches clients.

**Scoring anchors** (per the course scale, aligned to NIST SP 800-30 App. G/H):

- **Likelihood** — how plausible in the next year: 1 very low … 4 likely within a year if
  nothing changes … 5 being attempted constantly.
- **Impact** — worst realistic outcome: 3 noticeable cost/embarrassment … 4 client data
  exposed or days of downtime … 5 lost clients, legal action, survival threat.
- **Bands:** Critical 20-25 · High 13-19 · Moderate 5-12 · Low 1-4.

## 6. Roles

| Role | Holder | Responsibility |
|---|---|---|
| Risk Assessor | Consultant | Executes the plan, scores risks, presents findings. Advises only. |
| Business Owner | MakroNomad leadership | Approves scope/budget; decides treat/transfer/avoid/accept. |
| Technical Contact | IT lead (if any) | Provides access to systems and records. |

## 7. Timeline

| Phase | Output |
|---|---|
| Week 1 | Information gathering, asset inventory, assumption verification |
| Week 2 | Exploitation, scoring, risk register |
| End of week 2 | Risk register + executive briefing |
