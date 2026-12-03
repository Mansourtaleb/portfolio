variable "location" {
  description = "Région Azure (le compte étudiant n'autorise que 5 régions européennes)"
  type        = string
  default     = "spaincentral" # Italie : aucun quota vCPU sur les tailles disponibles
}

variable "node_size" {
  description = "Taille du nœud : 2 vCPU / 8 Go (~0,107 USD/h), seule famille avec quota dans la région"
  type        = string
  default     = "Standard_D2s_v4"
}

variable "budget_amount" {
  description = "Budget mensuel en USD : alertes e-mail à 50 %, 80 % et 100 %"
  type        = number
  default     = 20
}

variable "alert_email" {
  description = "Adresse qui reçoit les alertes budget (fournie via TF_VAR_alert_email, jamais dans Git)"
  type        = string
  sensitive   = true
}

variable "admin_password" {
  description = "Mot de passe admin du site sur AKS (fourni via TF_VAR_admin_password)"
  type        = string
  sensitive   = true
}
