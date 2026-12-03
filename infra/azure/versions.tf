# Cluster AKS « à la demande » sur Azure for Students (crédit limité : tout est créé ET détruit par Terraform)
terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm    = { source = "hashicorp/azurerm", version = "~> 5.16" }
    kubernetes = { source = "hashicorp/kubernetes", version = "~> 3.6" }
    random     = { source = "hashicorp/random", version = "~> 3.9" }
  }
}

# L'abonnement est lu depuis « az login » : aucun identifiant dans le code
provider "azurerm" {
  features {}
}

# Connexion au cluster créé ci-dessus (identifiants lus dans le state, jamais écrits dans Git)
provider "kubernetes" {
  host                   = azurerm_kubernetes_cluster.portfolio.kube_config[0].host
  client_certificate     = base64decode(azurerm_kubernetes_cluster.portfolio.kube_config[0].client_certificate)
  client_key             = base64decode(azurerm_kubernetes_cluster.portfolio.kube_config[0].client_key)
  cluster_ca_certificate = base64decode(azurerm_kubernetes_cluster.portfolio.kube_config[0].cluster_ca_certificate)
}
