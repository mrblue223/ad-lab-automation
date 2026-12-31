# F-002 — Phishing foothold leads to full domain compromise

| | |
|---|---|
| **Risk (register)** | 002 — Ransomware on the file server, delivered through phishing |
| **Severity** | **Critical** — Likelihood 4 × Impact 5 = **20** |
| **Affected asset** | `MARVEL.local` domain: Domain Controller, file server, all domain-joined workstations and the data on them |
| **Threat type** | Adversarial (financially motivated: ransomware / extortion) |
| **Status** | Confirmed by exploitation in lab |
| **MITRE ATT&CK** | T1566 Phishing · T1557 LLMNR/NBT-NS Poisoning · T1558.003 Kerberoasting · T1003.006 DCSync · T1562.001 Impair Defenses · T1486 Data Encrypted for Impact |

## Summary

An attacker who gains any domain foothold — realistically via a phishing email to an untrained
employee (assumption A2) — can escalate to **full Domain Admin** using only built-in
misconfigurations, then deploy ransomware across every domain-joined system at once. This is the
single most damaging scenario for MakroNomad: it takes the business offline and puts client
guest data at risk simultaneously.

## Attack narrative (proven in lab)

Starting from an unprivileged position on the internal network, the following chain was executed
end-to-end. Each step links to the full write-up and its evidence.

1. **Network poisoning for a first credential** — LLMNR/NBT-NS poisoning captures an NTLMv2 hash,
   cracked offline. → [`02-llmnr-poisoning`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/02-llmnr-poisoning.md)
2. **SMB relay** where signing isn't enforced, for access without cracking. →
   [`03-smb-relay`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/03-smb-relay.md)
3. **Lateral movement** to a workstation where the captured account is local admin. →
   [`04-psexec-lateral-movement`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/04-psexec-lateral-movement.md)
4. **Privilege escalation via Kerberoasting** the over-privileged `SQL_Service` account (see also
   [F-004](F-004-contractor-supply-chain.md)). →
   [`05-kerberoasting`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/05-kerberoasting.md)
5. **Domain dominance** — DCSync to extract all hashes, then a Golden Ticket for persistence. →
   [`06-dcsync`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/06-dcsync.md),
   [`07-golden-ticket`](https://github.com/mrblue223/ad-pentest-lab/blob/master/docs/07-golden-ticket.md)
6. **Impact** — with Domain Admin, an attacker pushes ransomware by GPO/PsExec to every host. The
   lab's **Defender-off GPO** (vulnerability V-?) removes the last line of defence.

> Evidence: [`../screenshots/F-002/`](../screenshots/F-002/)

## Business impact

- **Protect Revenue / Enable Business (5):** every client site and internal system encrypted at
  once → complete operational shutdown; projects cannot be delivered.
- **Maintain Trust:** a public ransomware incident at a vendor is exactly what makes hotel clients
  leave (see F-004's third-party angle).
- **Reduce Costs:** recovery, ransom pressure, IR retainer, lost-project penalties.

## Remediation (prioritized)

1. **Disable LLMNR/NBT-NS** and **enforce SMB signing** domain-wide (GPO). Kills steps 1-2.
2. **Phishing-resistant MFA** + email filtering + endpoint protection (do **not** disable Defender).
3. **Tiered admin model**; remove standing Domain Admin from service/contractor accounts (F-004).
4. **Tested, offline/immutable backups** so ransomware is recoverable, not catastrophic.
5. Security-awareness training for all staff.

## References

- Vulnerability catalogue: [`../../documentation/vulnerabilities.md`](../../documentation/vulnerabilities.md)
- NIST SP 800-30 threat taxonomy (adversarial); CCCS *Ransomware Threat Outlook 2025-2027*.
