variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "bucket_name" {
  description = "Globally unique GCS bucket name for static site assets"
  type        = string
}

variable "location" {
  description = "GCS bucket location (e.g. EU or US)"
  type        = string
  default     = "EU"
}

variable "cloudflare_zone_id" {
  description = "Cloudflare Zone ID for the domain"
  type        = string
}

variable "record_name" {
  description = "DNS record name (e.g. dev, staging, www, or @ for apex)"
  type        = string
}

variable "origin_target" {
  description = "Target hostname/CNAME for Cloudflare DNS record (e.g. c.storage.googleapis.com)"
  type        = string
  default     = "c.storage.googleapis.com"
}

variable "proxied" {
  description = "Whether traffic is proxied through Cloudflare CDN"
  type        = bool
  default     = true
}

variable "labels" {
  description = "Labels applied to the GCS bucket"
  type        = map(string)
  default     = {}
}