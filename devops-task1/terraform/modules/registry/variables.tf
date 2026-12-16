variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "location" {
  description = "Artifact Registry region"
  type        = string
}

variable "repository_id" {
  description = "Artifact Registry repository ID"
  type        = string
}

variable "description" {
  description = "Repository description"
  type        = string
  default     = "Container images for game-backend"
}
