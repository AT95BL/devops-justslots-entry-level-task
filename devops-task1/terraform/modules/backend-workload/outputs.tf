output "namespace" {
  description = "Kubernetes namespace where the backend is deployed"
  value       = kubernetes_namespace.env.metadata[0].name
}

output "service_name" {
  description = "Kubernetes Service name for the backend"
  value       = kubernetes_service.backend.metadata[0].name
}