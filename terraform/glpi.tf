# =============================================================================
#  glpi.tf — SPIDERMAN, rebuilt as a Linux (Ubuntu) VM running GLPI.
#
#  GLPI is the IT-ops layer's service desk + asset inventory. SPIDERMAN used to
#  be a second Windows workstation; for the "run the company's IT" story it is
#  more valuable as a self-hosted ticketing/inventory server.
#
#  - Private-only (no public IP). Reached over your tailnet via HYDRA-DC, which
#    advertises 10.0.2.0/24 — exactly like every other lab host.
#  - Ubuntu already ships python3 + openssh-server, so no bootstrap/Run Command
#    is needed (that mechanism is Windows-only). Ansible configures it over SSH.
#  - Auth is a generated SSH keypair: the private key is written next to the
#    inventory (gitignored, 0600) and referenced by the 'glpi' inventory group.
#    No password SSH, no sshpass dependency.
# =============================================================================

locals {
  glpi_vm_size = coalesce(var.glpi_vm_size, var.ws_vm_size, var.vm_size)
}

# ---------- SSH keypair for Ansible -> GLPI ----------
# Azure provisions Linux VMs with RSA keys only (ed25519 is rejected at the
# admin_ssh_key stage), so RSA-4096 here.
resource "tls_private_key" "glpi" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "local_file" "glpi_ssh_key" {
  filename        = "${path.module}/../ansible/inventory/glpi_ssh_key"
  file_permission = "0600"
  content         = tls_private_key.glpi.private_key_openssh
}

# ---------- NIC (static private IP, matches the lab plan) ----------
resource "azurerm_network_interface" "glpi" {
  for_each            = var.glpi_servers
  name                = "nic-${lower(each.key)}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name

  ip_configuration {
    name                          = "ipconfig"
    subnet_id                     = azurerm_subnet.lab.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value
  }
}

# ---------- GLPI VM(s) ----------
resource "azurerm_linux_virtual_machine" "glpi" {
  for_each              = var.glpi_servers
  name                  = each.key
  computer_name         = lower(each.key)
  resource_group_name   = azurerm_resource_group.lab.name
  location              = azurerm_resource_group.lab.location
  size                  = local.glpi_vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.glpi[each.key].id]
  secure_boot_enabled   = var.enable_trusted_launch
  vtpm_enabled          = var.enable_trusted_launch
  disk_controller_type  = var.disk_controller_type

  # Key-only SSH (no password auth).
  admin_ssh_key {
    username   = var.admin_username
    public_key = tls_private_key.glpi.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  lifecycle {
    ignore_changes = [vm_agent_platform_updates_enabled]
  }

  source_image_reference {
    publisher = var.glpi_image.publisher
    offer     = var.glpi_image.offer
    sku       = var.glpi_image.sku
    version   = var.glpi_image.version
  }
}
