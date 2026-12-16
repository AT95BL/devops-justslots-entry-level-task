resource "kubernetes_namespace" "env" {
  metadata {
    name = var.namespace
    labels = {
      environment = var.namespace
      managed-by  = "terraform"
    }
  }
}

resource "kubernetes_deployment" "backend" {
  metadata {
    name      = var.app_name
    namespace = kubernetes_namespace.env.metadata[0].name
    labels = {
      app         = var.app_name
      environment = var.namespace
    }
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = {
        app         = var.app_name
        environment = var.namespace
      }
    }

    template {
      metadata {
        labels = {
          app         = var.app_name
          environment = var.namespace
        }
      }

      spec {
        container {
          name  = var.app_name
          image = var.image

          port {
            container_port = var.container_port
          }

          dynamic "env" {
            for_each = var.env_vars
            content {
              name  = env.key
              value = env.value
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "backend" {
  metadata {
    name      = "${var.app_name}-svc"
    namespace = kubernetes_namespace.env.metadata[0].name
    labels = {
      app         = var.app_name
      environment = var.namespace
    }
  }

  spec {
    type = var.service_type

    selector = {
      app         = var.app_name
      environment = var.namespace
    }

    port {
      port        = var.service_port
      target_port = var.container_port
    }
  }
}