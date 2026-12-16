variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "environment" {
  type = string
}

variable "registry_repository_id" {
  type = string
}

variable "static_bucket_name" {
  type = string
}

variable "cloudflare_zone_id" {
  type = string
}

variable "cloudflare_api_token" {
  type      = string
  sensitive = true
}

variable "dns_record_name" {
  type = string
}

variable "cluster_name" {
  type = string
}

variable "backend_image" {
  type = string
}