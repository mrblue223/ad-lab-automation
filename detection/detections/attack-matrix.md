# Detection Matrix — MARVEL.local Purple Team

Every custom rule maps to a MITRE ATT&CK technique and to a concrete attack you
can run against the lab. "Tuning" is the column that matters for your "don't
blast me with alerts" requirement — it's the logic that keeps each rule quiet
until the real thing happens.

| Rule ID | Attack | ATT&CK | Source event | How to trigger it | Tuning (noise control) |
|--------|--------|--------|--------------|-------------------|------------------------|
| 100100 / 100101 | Kerberoasting | T1558.003 | 4769 (RC4 svc ticket) | `GetUserSPNs.py -request` / Rubeus kerberoast | Baseline is level 3 (silent); alert only on **6 RC4 tickets / 45s** from one IP. Machine accounts + krbtgt excluded. |
| 100102 | AS-REP Roasting | T1558.004 | 4768 (preAuthType 0) | `GetNPUsers.py` / Rubeus asreproast | Pre-auth-disabled TGT is rare → single hit alerts. Machine accounts excluded. |
| 100103 | DCSync | T1003.006 | 4662 (replication GUIDs) | `secretsdump.py -just-dc` / mimikatz `lsadump::dcsync` | Matches the two replication extended-right GUIDs **and** requires a non-machine account (real DCs use DC$, excluded). Level 14. |
| 100104 | LSASS dump / Mimikatz | T1003.001 | Sysmon 10 (ProcessAccess) | `mimikatz sekurlsa::logonpasswords`, comsvcs minidump | Matches credential-dump access masks only; excludes AV/EDR/system source images (MsMpEng, wazuh-agent, csrss, wininit). |
| 100105 | PsExec / service lateral | T1021.002, T1569.002 | 7045 (service install) | `psexec.py`, NetExec `--exec`, `smbexec.py` | Fires only when the service binary path looks remote (PSEXESVC, ADMIN$, random 8-char exe). Normal MSI/driver installs don't match. |
| 100106 / 100107 | Disable Defender | T1562.001 | 5001/5101, Sysmon 13 | The lab's own GPO; `Set-MpPreference -DisableRealtimeMonitoring` | Registry rule requires the value be set to `1` (disabled). **Expected to fire on lab build** — that's a free demo detection. |
| 100108 / 100109 | LLMNR/NBT-NS poisoning, NTLM relay | T1557.001, T1550.002 | 4624 type 3 NTLM | `responder -I eth0`, `ntlmrelayx.py` | Baseline silent; alert only on **8 NTLM network logons / 30s** from one IP. Loopback excluded. (See network-sensor note below.) |
| 100110 / 100111 | Password spraying | T1110.003 | 4625 (failed logon) | NetExec `--continue-on-success`, `kerbrute passwordspray` | Baseline silent; alert on **10 failures / 60s** from one source IP. |
| 100112 | Privileged group abuse | T1098 | 4728/4732/4756 | Adding a user to Domain Admins / GRP-IT post-compromise | Only high-value groups (Domain/Enterprise Admins, Administrators, GRP-IT) match; everyday group edits ignored. |

## Coverage vs. the lab's built-in weaknesses

| Lab weakness (from your repo) | Covered by | Notes |
|---|---|---|
| Kerberoastable SPN service account | 100100/100101 | Primary detection |
| Creds in Description field | — (recon, no auth event) | Add a scheduled LDAP-audit check; recon of AD attributes is low-signal in logs |
| No SMB signing → NTLM relay | 100108/100109 | Windows-log view; network sensor sees the relay itself |
| Defender + firewall disabled via GPO | 100106/100107 | Fires on build (expected) |
| Domain Admin / over-priv GRP-IT nesting | 100112 | Detects *new* additions; existing nesting is a posture finding |
| fcastle local admin on both workstations | 100104, 100105 | Seen when creds are used for dumping / lateral exec |
| Flat /24 (LLMNR, mitm6) | 100108/100109 | mitm6 (IPv6/DNS takeover) is best seen at the network layer |

## MITRE ATLAS — where it fits (forward-looking)

ATLAS is the adversary-TTP matrix for **AI systems**. None of the AD attacks
above are ATLAS techniques — they're classic ATT&CK, and that's the honest
mapping. ATLAS becomes relevant for the *next* phase we discussed: modelling an
**attacker who uses AI agents** to accelerate the kill chain. When you add that
dimension, these are the ATLAS techniques to simulate and detect telemetry for:

- **AML.T0040 – AI model inference API access abuse** (attacker's own LLM doing recon)
- **AML.T0051 – LLM prompt injection** (if you expose any AI-driven helpdesk/agent)
- **AML.T0052 – Phishing** generated/scaled by an agent (ties to your phishing→AD chain)
- **AML.T0053 – LLM-assisted tooling** (agent writing/adapting the attack scripts)

For the current lab those stay a documented roadmap item, not live rules —
putting fake ATLAS tags on Kerberos events would be the opposite of the
"genuinely useful" bar you set.

## Network-layer gap (deliberate, documented)

LLMNR/NBT-NS poisoning and mitm6 are strongest at the packet layer. Windows
logs give an *indirect* view (the NTLM burst in 100108/100109). A full-fidelity
detection needs a network sensor (Suricata or Zeek) spanning the flat /24, which
would add a VM + RAM you don't have free right now. It's logged here as a known
gap rather than faked — add it later if you move the lab to a host with headroom.
