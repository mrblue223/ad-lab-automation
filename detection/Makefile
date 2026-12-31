# MARVEL.local detection stack - Vault (TLS/mTLS) + Wazuh, one-click IaC.
SHELL := /bin/bash
WZDIR := wazuh-server
VX := docker exec -e VAULT_ADDR=https://127.0.0.1:8200 -e VAULT_CACERT=/vault/tls/ca.crt \
  -e VAULT_CLIENT_CERT=/vault/tls/vault-client.crt -e VAULT_CLIENT_KEY=/vault/tls/vault-client.key

.DEFAULT_GOAL := help
.PHONY: help up down destroy status rotate-secrets deps deploy-agents validate test-rules

help: ## Show the workflow
	@echo "MARVEL.local detection stack (Vault + Wazuh, one-click):"
	@echo "  make up              # Vault (TLS/mTLS) + seed secrets + Wazuh   [idempotent]"
	@echo "  make down            # stop everything (keeps Vault data)"
	@echo "  make destroy         # stop + wipe Vault volume/certs (full reset)"
	@echo "  make status          # containers + Vault seal status"
	@echo "  make deps            # ansible collections (once)"
	@echo "  make deploy-agents   # Sysmon+audit+agent on HYDRA-DC + THEPUNISHER"
	@echo "  make rotate-secrets  # regenerate secret/wazuh in Vault, then 'make up'"
	@echo "  make validate        # offline lint (XML/YAML/shell)"
	@echo "  make test-rules      # load rules/decoders with the real wazuh-analysisd -t"

up: ## One-click: Vault + secrets + Wazuh
	./up.sh

down: ## Stop everything (keep Vault data)
	./down.sh

destroy: ## Stop + wipe Vault data + certs (full reset)
	./down.sh --destroy

status: ## Containers + Vault status
	@docker ps --format 'table {{.Names}}\t{{.Status}}' | grep -E 'det-vault|wazuh\.|NAMES' || echo "(nothing up)"
	@$(VX) det-vault vault status 2>/dev/null | grep -E 'Initialized|Sealed' || echo "(vault not reachable)"

rotate-secrets: ## Regenerate secret/wazuh in Vault (then run 'make up' to apply)
	@test -f vault/.secrets/init.json || { echo "Vault not bootstrapped (run 'make up' first)"; exit 1; }
	@gen() { ./vault/genpass.sh; }; \
	  TOKEN="$$(python3 -c 'import json;print(json.load(open("vault/.secrets/init.json"))["root_token"])')"; \
	  $(VX) -e VAULT_TOKEN="$$TOKEN" det-vault vault kv put secret/wazuh \
	    indexer_password="$$(gen)" api_password="$$(gen)" \
	    dashboard_password="$$(gen)" enrollment_password="$$(gen)" >/dev/null && \
	  echo "Rotated secret/wazuh. Run 'make up' to recreate Wazuh with the new values."

deps: ## Install ansible collections
	ansible-galaxy collection install -r ansible/requirements.yml

deploy-agents: ## Deploy Sysmon+audit+agent (enrollment password pulled from Vault)
	set -a && source $(WZDIR)/stack.conf && set +a && \
	  eval "$$(./$(WZDIR)/fetch-secrets-vault.sh)" && \
	  export WAZUH_ENROLLMENT_PASSWORD="$$ENROLLMENT_PASSWORD" SERVER_LAN_IP="$$SERVER_LAN_IP" && \
	  cd ansible && ansible-playbook wazuh-agents.yml

validate: ## Offline lint (XML/YAML/shell) - no Azure, no network
	@xmllint --noout wazuh-server/config/custom-rules/local_rules.xml && echo "  rules OK"
	@xmllint --noout wazuh-server/config/custom-decoders/local_decoder.xml && echo "  decoder OK"
	@xmllint --noout ansible/roles/wazuh_agent/files/sysmonconfig.xml && echo "  sysmon OK"
	@for s in $$(find . -name '*.sh' -not -path './wazuh-server/upstream/*'); do bash -n "$$s" && echo "  sh OK $$s"; done

WAZUH_IMG ?= wazuh/wazuh-manager:4.11.1
test-rules: ## Parse custom rules/decoders with the real analysisd (xmllint can't catch regex errors)
	@docker run --rm --entrypoint bash \
	  -v "$(CURDIR)/wazuh-server/config/custom-rules/local_rules.xml:/tmp/local_rules.xml:ro,Z" \
	  -v "$(CURDIR)/wazuh-server/config/custom-decoders/local_decoder.xml:/tmp/local_decoder.xml:ro,Z" \
	  $(WAZUH_IMG) -c 'set -e; cp -a /var/ossec/data_tmp/permanent/. /; cp -a /var/ossec/data_tmp/exclusion/. /; \
	    cp /tmp/local_rules.xml /var/ossec/etc/rules/local_rules.xml; \
	    cp /tmp/local_decoder.xml /var/ossec/etc/decoders/local_decoder.xml; \
	    /var/ossec/bin/wazuh-analysisd -t' && echo "  rules + decoders load OK (wazuh-analysisd -t)"
