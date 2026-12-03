data "azurerm_subscription" "current" {}

resource "azurerm_resource_group" "portfolio" {
  name     = "rg-portfolio-aks"
  location = var.location
}

resource "azurerm_kubernetes_cluster" "portfolio" {
  name                = "aks-portfolio"
  location            = azurerm_resource_group.portfolio.location
  resource_group_name = azurerm_resource_group.portfolio.name
  dns_prefix          = "portfolio"
  sku_tier            = "Free" # plan de contrôle gratuit (sans SLA) : on ne paie que le nœud

  default_node_pool {
    name            = "system"
    node_count      = 1
    vm_size         = var.node_size
    os_disk_size_gb = 30
    upgrade_settings {
      max_surge = "10%"
    }
  }

  # Provisionnement manuel : un seul nœud fixe (pas de Karpenter/NAP qui ajouterait des machines payantes)
  node_provisioning_profile {
    mode = "Manual"
  }

  identity {
    type = "SystemAssigned"
  }

  # Azure CNI Overlay + Cilium : les NetworkPolicy sont APPLIQUÉES (contrairement à kindnet en local)
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
  }

  automatic_upgrade_channel = "patch" # correctifs de sécurité Kubernetes appliqués automatiquement
}

# Alerte budget : un e-mail avant que le crédit étudiant ne fonde
resource "azurerm_consumption_budget_subscription" "portfolio" {
  name            = "budget-portfolio"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.budget_amount
  time_grain      = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z"
  }

  dynamic "notification" {
    for_each = [50, 80, 100]
    content {
      enabled        = true
      threshold      = notification.value
      operator       = "GreaterThanOrEqualTo"
      threshold_type = "Actual"
      contact_emails = [var.alert_email]
    }
  }
}
