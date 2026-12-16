terraform {
  backend "gcs" {
    bucket = "just-slots-tfstate-placeholder"
    prefix = "environments/dev"
  }
}