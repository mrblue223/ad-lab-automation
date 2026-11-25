# =============================================================================
#  AD Lab — one-command deploy. `make help` to see targets.
# =============================================================================
.PHONY: help deps up-local up-azure configure destroy-local destroy-azure check

help:  ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-16s\033[0m %s\n",$$1,$$2}'

deps:  ## Install Ansible collections (run once)
	ansible-galaxy collection install -r ansible/requirements.yml

# ---------- LOCAL (VirtualBox + Vagrant) ----------
up-local:  ## Build VMs locally, then configure the domain
	cd vagrant && vagrant up
	$(MAKE) configure INV=vagrant.ini

destroy-local:  ## Tear down the local VMs
	cd vagrant && vagrant destroy -f

# ---------- CLOUD (Azure + Terraform) ----------
up-azure:  ## Provision Azure VMs (then fill azure.ini and run `make configure INV=azure.ini`)
	cd terraform && terraform init && terraform apply -auto-approve
	@echo ">> Now copy the inventory hint from 'terraform output' into ansible/inventory/azure.ini"
	@echo ">> Then run: make configure INV=azure.ini"

destroy-azure:  ## Destroy all Azure resources (stop paying)
	cd terraform && terraform destroy -auto-approve

# ---------- Shared configuration step ----------
INV ?= vagrant.ini
configure:  ## Configure the domain via Ansible (INV=vagrant.ini|azure.ini)
	cd ansible && ansible-playbook -i inventory/$(INV) site.yml

check:  ## Health-check all hosts from Kali (needs netexec)
	nxc smb 10.0.2.10 10.0.2.11 10.0.2.12
