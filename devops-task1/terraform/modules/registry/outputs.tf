output "repository_url" {
  description = "Full Artifact Registry repository URL"
  value       = "${var.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.backend.repository_id}"
}