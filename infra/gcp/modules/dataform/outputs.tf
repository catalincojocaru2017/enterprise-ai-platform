output "repository" { value = google_dataform_repository.this.id }
output "release_config" {
  value = var.git == null ? null : "${google_dataform_repository.this.id}/releaseConfigs/live"
}
