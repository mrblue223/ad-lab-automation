# F-006 — Accidental data exposure via personal cloud / email

| | |
|---|---|
| **Risk (register)** | 006 — Accidental insider: client data copied to personal cloud/email |
| **Severity** | **Moderate** — Likelihood 3 × Impact 4 = **12** |
| **Affected asset** | Client files, guest lists, and credentials handled off-site |
| **Threat type** | Accidental (well-meaning insider) |
| **Status** | Policy / configuration finding (demonstrated, not exploited) |
| **MITRE ATT&CK** | T1567 Exfiltration Over Web Service · T1530 Data from Cloud Storage |

## Summary

A well-meaning employee copies client files to a personal cloud account or emails them to a
personal address to keep working from home. There is no data-handling policy, no approved
sharing tool that is easier than the personal one, and no data-loss-prevention control
(assumption A7). Nobody intends harm, which is exactly why it happens — and if that personal
account is later compromised, client data is exposed.

## Demonstration (lab)

This is primarily an organizational finding; demonstrate it rather than "exploit" it:

1. Show the absence of any DLP/egress control on the lab hosts (files move freely to USB / web).
2. Optionally stage a file being copied to a personal-cloud folder to illustrate the flow and the
   lack of logging.

> Evidence: [`../screenshots/F-006/`](../screenshots/F-006/)

## Business impact

- **Maintain Trust / Reduce Costs (4):** exposure of client data, limited to the files involved
  (not the whole environment). Notification obligations if personal data is included.

## Remediation

1. **Data-handling policy** + data classification so staff know what is sensitive.
2. **Provide an approved sharing tool** that is easier than the personal workaround (the usability
   point matters: convenience drives the behavior).
3. **DLP / egress monitoring** on endpoints and email; block personal-cloud uploads of classified
   data.
4. Security-awareness training that covers remote data handling.

## Assumption / what-if

If MakroNomad already provides an approved sharing tool and trains staff, Likelihood drops to 2
(score 8).
