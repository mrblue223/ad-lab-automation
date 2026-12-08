# F-001 — Public cloud storage exposes hotel guest data

| | |
|---|---|
| **Risk (register)** | 001 — Cloud misconfiguration exposes hotel guest data |
| **Severity** | **Critical** — Likelihood 4 × Impact 5 = **20** |
| **Affected asset** | Hotel guest data (names, contact details, stay dates) in cloud object storage |
| **Threat type** | Adversarial (opportunistic data theft) |
| **Status** | Confirmed in lab (cloud scenario) |
| **MITRE ATT&CK** | T1530 Data from Cloud Storage · T1552 Unsecured Credentials |

## Summary

MakroNomad stores client guest data in cloud object storage. With no in-house cloud-security
expertise (assumption A4), a storage bucket is left with public access or overly broad
permissions — the most common cloud breach cause for SMBs. An attacker enumerating buckets
retrieves the guest data directly, with no exploitation of any application required.

## Attack narrative (lab)

Reproduce with either path, both of which you already have tooling for:

- **AWS:** create one S3 bucket, place a fake `guests.csv`, apply a public-read bucket policy;
  then enumerate and download anonymously. (Keep strictly within your own account — AWS permits
  testing your own resources; see the main README's cloud note.)
- **Azure:** reuse your [`azuregoat-engagement`](https://github.com/mrblue223/azuregoat-engagement)
  storage-exposure path.

Steps: enumerate → confirm anonymous/over-broad access → list objects → download the synthetic
guest dataset → show the exposed records (redacted/synthetic only).

> Evidence: [`../screenshots/F-001/`](../screenshots/F-001/) — use **synthetic** data only.

## Business impact

- **Maintain Trust / Enable Business (5):** exposure of hotel guests' personal data; clients lose
  confidence and may terminate.
- **Reduce Costs:** PIPEDA / Quebec Law 25 obligations. Under Law 25 and PIPEDA the hotels are
  generally accountable to notify affected guests — but they can only do so if MakroNomad detects
  the breach and tells them quickly. Fines, legal exposure, and class-action risk follow.

## Remediation

1. **Block public access** at the account level; default-deny bucket/container policies.
2. **Least-privilege IAM**; scoped, short-lived credentials; no wildcard permissions.
3. **Encrypt at rest and in transit**; enable access logging and misconfiguration alerting
   (e.g., AWS Config / Defender for Cloud).
4. Periodic cloud configuration review by someone with cloud-security skills.

## References

- CCCS baseline controls for small/medium orgs; cloud shared-responsibility model.
