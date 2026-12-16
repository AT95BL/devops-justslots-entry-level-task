output "bucket_name" {
  description = "Name of the GCS bucket hosting static client assets"
  value       = google_storage_bucket.client_site.name
}

output "bucket_url" {
  description = "GCS bucket URL"
  value       = google_storage_bucket.client_site.url
}

output "dns_hostname" {
  description = "Configured Cloudflare DNS record name"
  value       = cloudflare_record.site_dns.hostname
}