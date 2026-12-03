# Cluster AKS « à la demande » sur Azure for Students (crédit limité : tout est créé ET détruit par Terraform)
terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 5.16" }
  }
}

# L'abonnement est lu depuis « az login » : aucun identifiant dans le code
provider "azurerm" {
  features {}
}
