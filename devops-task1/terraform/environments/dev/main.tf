terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
  }
}

provider "google" {
  project      = var.project_id
  region       = var.region
  access_token = "placeholder-token-for-plan"
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

provider "kubernetes" {
  host                   = "https://${module.gke.endpoint}"
  cluster_ca_certificate = base64decode(module.gke.cluster_ca_certificate)
  token                  = "placeholder-k8s-token-for-plan"
}

module "registry" {
  source        = "../../modules/registry"
  project_id    = var.project_id
  location      = var.region
  repository_id = var.registry_repository_id
}

module "static_site" {
  source             = "../../modules/static-site"
  project_id         = var.project_id
  bucket_name        = var.static_bucket_name
  cloudflare_zone_id = var.cloudflare_zone_id
  record_name        = var.dns_record_name
  proxied            = true
  labels = {
    environment = var.environment
    managed_by  = "terraform"
  }
}

module "gke" {
  source       = "../../modules/gke"
  project_id   = var.project_id
  region       = var.region
  cluster_name = var.cluster_name
  environment  = var.environment
  machine_type = "e2-medium"
  node_count   = 1
}

module "backend_workload" {
  source    = "../../modules/backend-workload"
  namespace = var.environment
  app_name  = "game-backend"
  image     = var.backend_image
  replicas  = 1
  env_vars = {
    APP_ENV = var.environment
  }

  depends_on = [module.gke]
}