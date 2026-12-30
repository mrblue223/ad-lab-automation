# Validation notes

What was checked **offline in the build sandbox** (no Docker / Windows / Azure /
internet beyond package mirrors), and the one caveat.

## Passing

| Check | Result |
|-------|--------|
| XML well-formedness — `local_rules.xml`, `local_decoder.xml`, `sysmonconfig.xml` | ✅ `xmllint --noout` |
| YAML parse — all playbooks/roles/overlay | ✅ `yaml.safe_load_all` |
| YAML style — `yamllint` (relaxed, 160 cols) | ✅ clean |
| Shell syntax — all `*.sh` | ✅ `bash -n` |
| Embedded Python (indexer-hash sed in `setup-wazuh.sh`) | ✅ compiles |
| ansible-lint style rules (var-naming, commas, name casing) | ✅ fixed |

## One caveat (environment, not code)

`ansible-lint` ends on `syntax-check[unknown-module]` for the `ansible.windows`
/ `community.windows` modules because those collections **could not be installed
in this sandbox** — `galaxy.ansible.com` is blocked by the network allowlist
here. This is module *resolution*, not a code error.

On your server it resolves after:

```bash
make deps        # ansible-galaxy collection install -r ansible/requirements.yml
cd ansible && ansible-lint     # expected clean
```

If you ever want to pre-empt it, that's the command to run once collections are
present.

## Not verifiable offline (verify on the Rocky server)

- Wazuh stack actually starting (needs Docker) and the custom rules loading
  (`/var/ossec/bin/wazuh-control` logtest is the tool for this).
- Agents enrolling and events arriving on the Sysmon/Security channels.
- The indexer password-hash sync in `setup-wazuh.sh` (needs the wazuh-indexer
  image to run `hash.sh`).
- Azure Key Vault create/fetch (needs `az login`).

Rule-logic sanity (field names, event IDs, ATT&CK IDs) was reviewed by hand
against Wazuh's Windows decoding and the MITRE technique definitions; the live
`wazuh-logtest` run is the final confirmation once the stack is up.
