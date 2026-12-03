# Plateforme de l'application sur AKS (même rôle que infra/terraform pour kind) :
# namespace sécurisé + Secret. Argo CD déploie ensuite l'application depuis Git.
resource "kubernetes_namespace_v1" "portfolio" {
  metadata {
    name = "portfolio"
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
      "pod-security.kubernetes.io/audit"   = "restricted"
    }
  }
}

# Mots de passe générés : différents de ceux de kind, personne ne les tape ni ne les voit
resource "random_password" "db" {
  length  = 32
  special = false
}

resource "random_password" "jwt" {
  length  = 64
  special = false
}

resource "kubernetes_secret_v1" "app" {
  metadata {
    name      = "portfolio-secrets"
    namespace = kubernetes_namespace_v1.portfolio.metadata[0].name
  }
  data = {
    DB_PASSWORD    = random_password.db.result
    JWT_SECRET     = random_password.jwt.result
    ADMIN_PASSWORD = var.admin_password
  }
}
