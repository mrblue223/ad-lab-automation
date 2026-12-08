# F-003 — Lost/stolen laptop: unencrypted disk + cached cloud credentials

| | |
|---|---|
| **Risk (register)** | 003 — Lost or stolen laptop with client data and cloud credentials |
| **Severity** | **Moderate** — Likelihood 3 × Impact 4 = **12** |
| **Affected asset** | Staff laptop: cached client files and stored cloud (AWS) credentials |
| **Threat type** | Accidental (loss/theft) with adversarial follow-on |
| **Status** | Confirmed in lab (`makronomad-internal` scenario plants the artifacts) |
| **MITRE ATT&CK** | T1552.001 Credentials in Files · T1078 Valid Accounts |

## Summary

Staff work remotely and travel. A laptop with no full-disk encryption and no MDM (assumption A3)
is lost or stolen; whoever finds it reads the cached client data directly and, worse, finds
**cloud credentials stored in a plaintext file**, giving them a path straight to the cloud guest
data in F-001. The `makronomad-internal` scenario plants a realistic
`C:\Users\...\Desktop\aws_credentials.txt` and a cached client file so you can demonstrate the
exposure.

## Attack narrative (lab)

1. Run `make scenario-makronomad` to seed the artifacts on a workstation.
2. Simulate offline access to the unencrypted volume (mount the VDI / browse the disk) and recover
   the cached client file.
3. Show the plaintext cloud credential file and demonstrate it authenticating to the F-001 cloud
   storage — chaining a "lost laptop" into a data breach.

> Evidence: [`../screenshots/F-003/`](../screenshots/F-003/) — synthetic credentials only.

## Business impact

- **Maintain Trust / Reduce Costs (4):** client data exposed; breach-notification obligations.
- Chaining into F-001 can escalate impact to 5 if the stored credentials grant broad cloud access
  — note this in the register justification.

## Endpoint scope note

MakroNomad uses macOS; the lab workstations are Windows. The *control gap* being demonstrated —
no full-disk encryption, no MDM, plaintext creds on disk — is platform-independent. The macOS
equivalents are **FileVault** and an MDM (e.g., Jamf/Intune).

## Remediation

1. **Full-disk encryption everywhere** (FileVault on macOS; BitLocker on Windows).
2. **MDM** with remote lock/wipe and encryption enforcement.
3. **No plaintext credentials on disk** — use a secrets manager / SSO; short-lived cloud creds.
4. Minimize local caching of client data.
