locals {
  rg_name = "${var.prefix}-rg"
}

resource "azurerm_resource_group" "rg" {
  name     = local.rg_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_log_analytics_workspace" "law" {
  name                = "${var.prefix}-law"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_application_insights" "appi" {
  name                = "${var.prefix}-appi"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  application_type    = "web"
  workspace_id        = azurerm_log_analytics_workspace.law.id
  tags                = var.tags
}

# Cognitive Services account (for Document Intelligence billing & keys)
resource "azurerm_cognitive_account" "cog" {
  name                = replace("${var.prefix}cog", "-", "")
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  kind                = "CognitiveServices"
  sku_name            = "S0"
  custom_subdomain_name = "${var.prefix}cog"
  public_network_access_enabled = true
  tags                = var.tags
}

# Key Vault for secrets (stores DI ApiKey & optionally App Insights conn string)
resource "azurerm_key_vault" "kv" {
  name                       = replace("${var.prefix}-kv", "-", "")
  location                   = var.location
  resource_group_name        = azurerm_resource_group.rg.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
  public_network_access_enabled = true
  tags                       = var.tags
}

data "azurerm_client_config" "current" {}

# Store Cognitive key & endpoint in Key Vault
resource "azurerm_key_vault_secret" "di_apikey" {
  name         = "di-ApiKey"
  value        = azurerm_cognitive_account.cog.primary_access_key
  key_vault_id = azurerm_key_vault.kv.id
}

resource "azurerm_key_vault_secret" "di_billing" {
  name         = "di-Billing"
  value        = azurerm_cognitive_account.cog.endpoint
  key_vault_id = azurerm_key_vault.kv.id
}

# AKS with OIDC + Workload Identity enabled
resource "azurerm_kubernetes_cluster" "aks" {
  name                = "${var.prefix}-aks"
  location            = var.location
  resource_group_name = azurerm_resource_group.rg.name
  dns_prefix          = "${var.prefix}-aks"

  default_node_pool {
    name       = "system"
    vm_size    = "Standard_D4s_v5"
    node_count = 1
  }

  identity { type = "SystemAssigned" }

  oidc_issuer_enabled      = true
  workload_identity_enabled = true

  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.law.id
  }

  tags = var.tags
}

# UAMI for KEDA to query Azure metrics/telemetry
resource "azurerm_user_assigned_identity" "keda_uami" {
  name                = "${var.prefix}-keda-uami"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  tags                = var.tags
}

# Allow the UAMI to read monitoring data from App Insights
resource "azurerm_role_assignment" "keda_monitoring_reader" {
  scope                = azurerm_application_insights.appi.id
  role_definition_name = "Monitoring Reader"
  principal_id         = azurerm_user_assigned_identity.keda_uami.principal_id
}

# Federated identity for the KEDA operator ServiceAccount
# (We will install KEDA into namespace "keda"; SA name: "keda-operator")
resource "azurerm_federated_identity_credential" "keda_fic" {
  name                = "keda-operator-fic"
  resource_group_name = azurerm_resource_group.rg.name
  parent_id           = azurerm_user_assigned_identity.keda_uami.id
  issuer              = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject             = "system:serviceaccount:keda:keda-operator"
  audiences           = ["api://AzureADTokenExchange"]