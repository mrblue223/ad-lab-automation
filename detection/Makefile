# MARVEL.local Wazuh Blue-Team add-on
# Run `make help` for the ordered workflow.

SHELL := /bin/bash
WZDIR := wazuh-server
COMPOSE_UP := docker compose --project-directory $(WZDIR)/upstream/single-node \
  -f $(WZDIR)/upstream/single-node/docker-compose.yml \
  -f $(WZDIR)/hardening.override.yml

.DEFAULT_GOAL := help

.PHONY: help
help: ## Show the ordered workflow
	@echo "MARVEL.local purple-team setup - run in this order:"
	@echo "  1. make akv-bootstrap                        # create Key Vault + secrets"
	@echo "  2. make akv-fetch                            # pull secrets -> wazuh-server/.env"
	@echo "  3. make setup                                # prep upstream wazuh-docker + certs"
	@echo "  4. make wazuh-up                             # start the SIEM"
	@echo "  5. make deps                                 # ansible collections"
	@echo "  6. (build your AD lab with ad-lab-automation)"
	@echo "  7. make deploy-agents                        # Sysmon+audit+agent on the hosts"
	@echo "  8. make validate                             # lint rules/yaml/scripts offline"
	@echo ""
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | sort | \
	  awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-20s\033[0m %s\n",$$1,$$2}'

# ---- Key Vault ---------------------------------------------------------------
.PHONY: akv-bootstrap
akv-bootstrap: ## Create the Key Vault and generate Wazuh secrets (ROTATE=1 to rotate)
	./akv/bootstrap-secrets.sh $(if $(ROTATE),--rotate,)

.PHONY: akv-fetch
akv-fetch: ## Pull secrets from Key Vault into wazuh-server/.env (0600)
	./akv/fetch-secrets.sh

# ---- Wazuh server ------------------------------------------------------------
.PHONY: setup
setup: ## Clone+pin upstream wazuh-docker, gen certs, sync indexer hash
	cd $(WZDIR) && ./setup-wazuh.sh

.PHONY: wazuh-up
wazuh-up: ## Start the hardened Wazuh stack
	@test -f $(WZDIR)/.env || { echo "Run 'make akv-fetch' first (no $(WZDIR)/.env)"; exit 1; }
	set -a && . $(WZDIR)/.env && set +a && \
	  BLUE_TEAM_DIR="$$(cd $(WZDIR) && pwd)" $(COMPOSE_UP) up -d
	@echo "Dashboard: https://127.0.0.1 (via Twingate/SSH tunnel). User: admin"

.PHONY: wazuh-down
wazuh-down: ## Stop the Wazuh stack (keeps data)
	set -a && . $(WZDIR)/.env && set +a && \
	  BLUE_TEAM_DIR="$$(cd $(WZDIR) && pwd)" $(COMPOSE_UP) down

.PHONY: wazuh-logs
wazuh-logs: ## Tail manager alerts
	docker exec wazuh.manager tail -f /var/ossec/logs/alerts/alerts.json

.PHONY: rules-reload
rules-reload: ## Reload rules after editing local_rules.xml (restarts manager)
	docker exec wazuh.manager /var/ossec/bin/wazuh-control restart

# ---- agents ------------------------------------------------------------------
.PHONY: deps
deps: ## Install ansible collections
	ansible-galaxy collection install -r ansible/requirements.yml

.PHONY: deploy-agents
deploy-agents: ## Deploy Sysmon+audit+agent (pulls enroll pass from Key Vault)
	@test -f $(WZDIR)/.env || { echo "Run 'make akv-fetch' first"; exit 1; }
	set -a && . $(WZDIR)/.env && set +a && \
	  export WAZUH_ENROLLMENT_PASSWORD="$$ENROLLMENT_PASSWORD" && \
	  export SERVER_LAN_IP="$$SERVER_LAN_IP" && \
	  cd ansible && ansible-playbook wazuh-agents.yml

# ---- offline validation ------------------------------------------------------
.PHONY: validate
validate: ## Lint XML rules/decoder/sysmon, YAML, and shell (no network/Azure)
	@echo "== XML well-formedness =="
	@xmllint --noout wazuh-server/config/custom-rules/local_rules.xml && echo "  rules OK"
	@xmllint --noout wazuh-server/config/custom-decoders/local_decoder.xml && echo "  decoder OK"
	@xmllint --noout ansible/roles/wazuh_agent/files/sysmonconfig.xml && echo "  sysmon OK"
	@echo "== YAML =="
	@python3 -c 'import sys,glob,yaml; [yaml.safe_load(open(f)) for f in glob.glob("**/*.yml",recursive=True)+glob.glob("**/*.yaml",recursive=True)]' && echo "  yaml OK"
	@echo "== shell syntax =="
	@for s in $$(find . -name '*.sh'); do bash -n "$$s" && echo "  $$s OK"; done
	@command -v ansible-lint >/dev/null && (cd ansible && ansible-lint) || echo "  (ansible-lint not installed - skipped)"
