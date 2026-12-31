output "provider_name" {
  value       = google_iam_workload_identity_pool_provider.this.name
  description = "For workload_identity_provider in google-github-actions/auth."
}

output "principals" {
  value = { for e in var.environments : e =>
    "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.this.name}/attribute.environment/${e}"
  }
}
