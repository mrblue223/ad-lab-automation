# F-004 — Over-privileged contractor account (supply-chain / Kerberoast)

| | |
|---|---|
| **Risk (register)** | 004 — Third-party contractor access compromises client systems |
| **Severity** | **High** — Likelihood 3 × Impact 5 = **15** |
| **Affected asset** | Client websites and any system reachable by third-party contractors; modeled by `SQL_Service` |
| **Threat type** | Adversarial (compromised contractor credential / supply chain) |
| **Status** | Confirmed by exploitation in lab |
| **MITRE ATT&CK** | T1558.003 Kerberoasting · T1078.002 Domain Accounts · T1195 Supply Chain Compromise |

## Summary

MakroNomad grants third-party contractors standing access to development and production
systems (assumption A5). In the lab this is modeled by **`SQL_Service`** — a service/contractor
account that is Kerberoastable, forced to RC4, over-privileged to **Domain Admin**, and even has
its password in its AD *Description* field. A single compromised or malicious contractor
credential becomes full domain control, which in a real agency means the attacker can plant
malicious code into **every client's** website.

## Attack narrative (proven in lab)

1. As any authenticated user, request a service ticket for the account's SPN (Kerberoasting);
   the RC4-forced setting makes the hash crackable offline. →
   [`05-kerberoasting`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/05-kerberoasting.md)
2. Because the account is Domain Admin, cracking it yields domain dominance directly — no further
   escalation needed. Confirm reach with BloodHound. →
   [`09-bloodhound`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/09-bloodhound.md)
3. **Supply-chain impact:** with that access an attacker modifies the sites MakroNomad builds and
   hosts, turning the agency into the delivery vehicle for attacks on its hotel clients.

> Evidence: [`../screenshots/F-004/`](../screenshots/F-004/)

## Business impact

- **Enable Business / Maintain Trust (5):** malicious code reaches every client site; MakroNomad
  becomes the breach source its clients must notify about — the fastest way to lose contracts.
- **Protect Revenue:** contract termination and liability.

## Remediation

1. **Least privilege:** service/contractor accounts must never be Domain Admin. Scope access to
   exactly the systems the work needs.
2. **Managed service accounts (gMSA)** or strong 25+ char passwords; never store passwords in the
   Description field.
3. **Vendor security assessment** before granting access; **MFA** and activity monitoring for all
   contractor accounts; time-box access and review it.
4. Detect Kerberoasting (event 4769 patterns); disable RC4 where possible.

## Assumption / what-if

If contractors already use MFA and least-privilege access, Likelihood drops to 2 (score 10). The
register score of 15 reflects the unverified standing-access assumption (A5).

## References

- Vulnerability catalogue V1 (Kerberoastable/RC4/DA/Description): [`../../documentation/vulnerabilities.md`](../../documentation/vulnerabilities.md)
- In-class news tie-in: Bazaarvoice third-party breach (clients notify, not the vendor).
