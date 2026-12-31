output "name" { value = google_container_cluster.this.name }
output "workload_pool" { value = google_container_cluster.this.workload_identity_config[0].workload_pool }
output "get_credentials" {
  value = "gcloud container clusters get-credentials ${google_container_cluster.this.name} --zone ${var.zone} --project ${var.project_id} --dns-endpoint"
}
