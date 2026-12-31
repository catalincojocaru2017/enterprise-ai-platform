output "landing_bucket" { value = google_storage_bucket.landing.name }
output "dataset_ids" { value = { for k, d in google_bigquery_dataset.this : k => d.dataset_id } }
output "dataset_names" {
  value       = { for k, d in google_bigquery_dataset.this : k => d.id }
  description = "projects/<project>/datasets/<dataset>, the form Datastream wants."
}
