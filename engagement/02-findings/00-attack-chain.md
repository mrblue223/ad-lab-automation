# Attack Chain — a single intrusion, end to end

The six findings are not six separate problems. They are one attack path. This is how a single
adversary goes from the public internet to **full domain control and theft of hotel guest data**,
chaining each finding into the next. This narrative is what makes the engagement read like a real
assessment rather than a vulnerability list — it answers the question an owner actually asks:
*"so what can someone actually do?"*

> Proven end-to-end in the lab. Every step links to its finding and its walkthrough.

## The path at a glance

```mermaid
flowchart TD
    A["🌐 Internet"] -->|"F-005: WordPress plugin RCE<br/>(T1190)"| B["Foothold: public web host"]
    A -->|"F-002: phishing an untrained user<br/>(T1566)"| C["Foothold: staff workstation"]
    B -.pivot to internal.-> C
    C -->|"LLMNR/relay → first domain creds<br/>(T1557)"| D["Authenticated domain user"]
    D -->|"F-004: Kerberoast the over-privileged<br/>contractor acct (T1558.003)"| E["💥 Domain Admin"]
    E -->|"DCSync + Golden Ticket<br/>(T1003.006 / T1558.001)"| F["Domain dominance + persistence"]
    F -->|"F-002 impact: push ransomware<br/>Defender is off (T1486 / T1562.001)"| G["🔒 Every host encrypted"]
    C -->|"F-003: plaintext aws_credentials.txt<br/>on disk (T1552.001)"| H["Cloud credentials"]
    H -->|"F-001: misconfigured bucket<br/>(T1530)"| I["📤 Hotel guest data exfiltrated"]
    F -.->|also reachable post-DA.-> H
    classDef crit fill:#b30000,stroke:#000,color:#fff;
    classDef data fill:#8a5a00,stroke:#000,color:#fff;
    class E,G crit;
    class I,H data;
```

## The narrative

**1 · Initial access — two front doors.**
The adversary needs only one. Externally, the corporate **WordPress** site runs an unpatched
plugin with a public exploit ([F-005](F-005-wordpress-plugin-rce.md), `T1190`) — automated bots
find it within days. In parallel, a **phishing** email to an untrained employee
([F-002](F-002-phishing-to-domain-compromise.md), `T1566`) lands code on a workstation. Either way,
the attacker now has a foothold on the internal network.

**2 · First credential.**
From the workstation, LLMNR/NBT-NS poisoning and SMB relay (`T1557`) yield a first domain
credential without cracking anything — the network hands it over because signing isn't enforced.

**3 · Privilege escalation — the contractor account.**
As any authenticated user, the attacker Kerberoasts the over-privileged service/contractor account
(`SQL_Service`) that is **Domain Admin and RC4-forced**
([F-004](F-004-contractor-supply-chain.md), `T1558.003`). The ticket cracks offline; because the
account is already DA, that *is* domain compromise. BloodHound confirms the path.

**4 · Domain dominance + impact.**
With Domain Admin, DCSync extracts every hash (`T1003.006`) and a Golden Ticket guarantees
persistence (`T1558.001`). **Defender is off by GPO** (`T1562.001`), so nothing stops a
domain-wide ransomware push ([F-002](F-002-phishing-to-domain-compromise.md) impact, `T1486`) —
every client site and internal system encrypted at once.

**5 · Pivot to the cloud — the real crown jewels.**
On a compromised workstation sits a plaintext `aws_credentials.txt`
([F-003](F-003-lost-laptop-credentials.md), `T1552.001`) — the same artifact a thief would find on
a lost laptop. Those keys reach a **misconfigured cloud bucket**
([F-001](F-001-cloud-storage-exposure.md), `T1530`) holding **hotel guest data**, which the
attacker exfiltrates. This is the finding that triggers PIPEDA / Law 25 obligations and loses
clients.

**6 · It was already leaking.**
Even without the intrusion, staff routinely copy client data to personal cloud accounts
([F-006](F-006-data-handling.md)) — so the guest data has exposure paths the attack didn't even
need.

## Kill-chain / ATT&CK summary

| Phase | Technique (ATT&CK) | Finding |
|---|---|---|
| Initial Access | T1190 Exploit Public-Facing App · T1566 Phishing | F-005 · F-002 |
| Credential Access | T1557 LLMNR/NBT-NS Poisoning & Relay · T1558.003 Kerberoasting · T1552.001 Credentials in Files | F-004 · F-003 |
| Priv-Esc / Persistence | T1003.006 DCSync · T1558.001 Golden Ticket | F-002 · F-004 |
| Defense Evasion | T1562.001 Impair Defenses (Defender off) | F-002 |
| Collection / Exfiltration | T1530 Data from Cloud Storage | F-001 |
| Impact | T1486 Data Encrypted for Impact (ransomware) | F-002 |

## Why the ranking follows the chain

The register ranks F-001 and F-002 as Critical because they are the two **outcomes** of this path —
guest-data theft and business-wide ransomware. F-004 and F-005 rank High because they are the
**enablers** that make those outcomes reachable. Breaking the chain early (patch WordPress, kill
LLMNR, de-privilege the contractor account, MFA) collapses the whole path — which is exactly what
the [executive report](../04-executive-report.md) recommends doing first.
