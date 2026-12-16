resource "google_storage_bucket" "client_site" {
  project                     = var.project_id
  name                        = var.bucket_name
  location                    = var.location
  uniform_bucket_level_access = true
  force_destroy               = false
  labels                      = var.labels

  website {
    main_page_suffix = "index.html"
    not_found_page   = "index.html"
  }
}

resource "cloudflare_record" "site_dns" {
  zone_id = var.cloudflare_zone_id
  name    = var.record_name
  content = var.origin_target
  type    = "CNAME"
  ttl     = 1
  proxied = var.proxied
}