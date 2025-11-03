terraform {
  required_version = ">=1.9.2"
  required_providers {
    azurerm = {
      version = ">= 4.0.0"
      source  = "hashicorp/azurerm"
    }
  }
  backend "azurerm" {
    use_azuread_auth = true
  }
}

provider "azurerm" {
  resource_provider_registrations = "none"
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      purge_soft_delete_on_destroy = true
    }
  }
}

resource "azurerm_resource_group" "this" {
  name     = "az-204-flix-dio-rg"
  location = "Central US"
  tags     = "az204"
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "az-204-flix-dio-log"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  daily_quota_gb      = 10
  tags                = azurerm_resource_group.this.tags
}

resource "azurerm_application_insights" "this" {
  name                = "az-204-flix-dio-insights"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  application_type    = "java"
  disable_ip_masking  = false
  retention_in_days   = 120
  tags                = azurerm_resource_group.this.tags
}

resource "azurerm_cosmosdb_account" "this" {
  name                       = "az204-flix-dio-cosmos"
  resource_group_name        = azurerm_resource_group.this.name
  location                   = azurerm_resource_group.this.location
  offer_type                 = "Standard"
  kind                       = "GlobalDocumentDB"
  automatic_failover_enabled = false
  tags                       = azurerm_resource_group.this.tags
  minimal_tls_version        = "Tls12"

  capabilities {
    name = "EnableServerless"
  }

  geo_location {
    location          = azurerm_resource_group.this.location
    failover_priority = 0
  }

  consistency_policy {
    consistency_level       = "Session"
    max_interval_in_seconds = 300
    max_staleness_prefix    = 100000
  }
}

resource "azurerm_service_plan" "this" {
  name                = "az-204-flix-dio-asp"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku_name            = "B1"
  os_type             = "Linux"
  tags                = azurerm_resource_group.this.tags
}

resource "azurerm_storage_account" "this" {
  name                            = "az204flixdiosa"
  resource_group_name             = azurerm_resource_group.this.name
  location                        = azurerm_resource_group.this.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = azurerm_resource_group.this.tags

  is_hns_enabled = true
  sftp_enabled   = false
}

resource "azurerm_linux_function_app" "this" {
  name                = "az-204-flix-dio-function"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location

  storage_account_name       = azurerm_storage_account.this.name
  storage_account_access_key = azurerm_storage_account.this.primary_access_key
  service_plan_id            = azurerm_service_plan.this.id
  tags                       = azurerm_resource_group.this.tags


  site_config {
    #always_on = true
    ip_restriction_default_action          = "Deny"
    application_insights_connection_string = azurerm_application_insights.this.connection_string
    ip_restriction {
      action     = "Allow"
      ip_address = "172.21.45.2/32"
      name       = "apim-ip-address"
    }
    application_stack {
      java_version = "21"
    }
  }

  app_settings = {
    ACCOUNT_HOST                               = azurerm_cosmosdb_account.this.endpoint
    ACCOUNT_KEY                                = azurerm_cosmosdb_account.this.primary_key
    COSMOS_DATABASE_NAME                       = azurerm_cosmosdb_account.this.name
    WEBSITE_CONTAINERAZUREFILECONNECTIONSTRING = azurerm_storage_account.this.primary_connection_string
  }

  lifecycle {
    ignore_changes = [app_settings]
  }
}
