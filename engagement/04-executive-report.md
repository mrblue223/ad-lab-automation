# Executive Report — MakroNomad Digital

**Cybersecurity Risk Assessment · Version 1.0 · 2026-12-08**
Prepared for: MakroNomad Digital leadership · Prepared by: Security Consultant

---

## Bottom line

We assessed MakroNomad's cloud, internal network, endpoints, web presence, and contractor
access, and **proved each risk with a real attack** in a replica environment. We found **six
risks: two Critical, two High, two Moderate.** The two Critical risks — exposure of hotel guest
data in the cloud, and a ransomware path through the internal network — could each, on their own,
end client relationships and halt the business. Both are fixable with standard, low-cost controls.

MakroNomad's core asset is its **reputation for reliable, secure service**. Every risk below is
framed by what it does to that reputation and to the client relationships that depend on it.

## What we found

| Priority | Risk | Why it matters to the business |
|---|---|---|
| **1 (Critical)** | Guest data exposed in cloud storage (F-001) | A single misconfiguration leaks hotel guests' personal data; clients must notify, and they leave. |
| **1 (Critical)** | Ransomware via the internal network (F-002) | One phishing click can become total encryption of every system and client site at once. |
| **2 (High)** | Contractor access → full control (F-004) | A compromised contractor turns MakroNomad into the attack vehicle against *every* client. |
| **2 (High)** | WordPress site exploited (F-005) | The public site is attacked constantly; a defacement or malware incident is a visible brand hit. |
| **3 (Moderate)** | Lost laptop with cached data + creds (F-003) | A stolen, unencrypted laptop exposes client data and a path into the cloud. |
| **3 (Moderate)** | Accidental data leakage (F-006) | Everyday "work from home" habits move client data to unmanaged personal accounts. |

## Recommended roadmap

The sequence is deliberate: the first phase removes the two Critical risks with changes that are
mostly configuration, not spend.

**Phase 1 — now (days, low cost)**
- Lock down cloud storage: block public access, least-privilege IAM, encryption, alerting. (F-001)
- Kill the domain-compromise chain: disable LLMNR/NBT-NS, enforce SMB signing, **keep Defender
  on**, remove standing Domain Admin from service/contractor accounts. (F-002, F-004)
- Turn on phishing-resistant MFA for cloud, email, and remote access.

**Phase 2 — weeks (moderate)**
- Tested, offline/immutable backups so ransomware is recoverable. (F-002)
- Vendor security assessment + least-privilege, monitored contractor access. (F-004)
- Full-disk encryption + MDM on all laptops; move secrets out of files into SSO/secrets manager.
  (F-003)
- Routine WordPress patching + a WAF; isolate the marketing site. (F-005)

**Phase 3 — ongoing (program)**
- Security-awareness training; a data-handling policy + an easy approved sharing tool + DLP.
  (F-006)
- Quarterly review of this register and after any significant change.

## Indicative treatment economics

Risk treatment is not only "fix everything." For the ransomware exposure, a blended approach is
typical: implement the Phase 1/2 controls (which cyber-insurers increasingly require anyway), then
**transfer** residual risk via a cyber-insurance policy. Example trade-off for a ~$500k ransomware
loss scenario: ~$75k up-front + $15k/yr for EDR and backups (mitigate) vs. ~$10k/yr premium with a
$50k deductible (transfer). Most SMBs do both. Exact figures to be scoped with the owner.

## Assumptions and next step

These results rest on assumptions A1-A7 in the [risk assessment plan](01-risk-assessment-plan.md)
(e.g., no security training, default cloud configs, standing contractor access). The immediate
next step is a one-week verification to confirm them, after which scores are finalized and Phase 1
begins.

---

*Methodology: NIST SP 800-30 Rev. 1, semi-quantitative (Likelihood × Impact). Full technical
detail and evidence in the [findings](02-findings/) and [risk register](03-risk-register.md).
Engagement conducted against an isolated replica lab; no real client or third-party system was
tested.*
