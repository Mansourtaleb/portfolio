output "cluster" {
  value = azurerm_kubernetes_cluster.portfolio.name
}

output "resource_group" {
  value = azurerm_resource_group.portfolio.name
}

output "get_credentials" {
  description = "Commande pour ajouter le contexte kubectl"
  value       = "az aks get-credentials -g ${azurerm_resource_group.portfolio.name} -n ${azurerm_kubernetes_cluster.portfolio.name}"
}
