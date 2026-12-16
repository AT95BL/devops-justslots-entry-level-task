variable "namespace" {
  description = "Kubernetes namespace for this environment (e.g. dev, staging, production)"
  type        = string
}

variable "app_name" {
  description = "Name of the backend application"
  type        = string
  default     = "game-backend"
}

variable "image" {
  description = "Full container image URI including tag or digest"
  type        = string
}

variable "replicas" {
  description = "Number of pod replicas for the backend Deployment"
  type        = number
  default     = 1
}

variable "container_port" {
  description = "Port on which the game-backend container listens"
  type        = number
  default     = 3000
}

variable "service_port" {
  description = "Port exposed by the Kubernetes Service"
  type        = number
  default     = 80
}

variable "service_type" {
  description = "Kubernetes Service type (ClusterIP or LoadBalancer)"
  type        = string
  default     = "ClusterIP"
}

variable "env_vars" {
  description = "Non-sensitive environment variables passed to the backend container"
  type        = map(string)
  default     = {}
}