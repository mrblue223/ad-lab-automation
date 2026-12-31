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

## Verified live on the Rocky server (2026-12-30)

The items that couldn't be checked offline have since been checked on the real host. Details are
in [`documentation/detection.md`](../documentation/detection.md).

| Item | Result |
|---|---|
| Wazuh stack starting (`make up`) | ✅ Vault unsealed; indexer `green`; manager daemons running; dashboard up; 0 restarts |
| Custom rules loading | ✅ Only after a fix: rules 100105/100107 used regex OS_Regex can't parse, which blocked the whole file. Now `type="pcre2"`, checked with **`make test-rules`** (real `wazuh-analysisd -t`). `xmllint` alone can't catch this |
| Indexer password-hash sync in `setup-wazuh.sh` | ✅ `admin` + `kibanaserver` hashed from Vault and applied with `securityadmin.sh` (`up.sh` step 6) |
| Azure Key Vault create/fetch | ➖ Not applicable. Secrets moved to self-hosted **HashiCorp Vault**; `akv/` is legacy and unused |
| Agents enrolling, events on Sysmon/Security channels | ❌ **Not yet.** Blocked on three prerequisites (tailnet grant, tailnet subnet route on the Rocky host, a real `hosts.ini`); see [open items](../documentation/detection.md#current-state--open-items) |
| Rules firing on real attack events | ❌ **Not yet.** Needs agents |
