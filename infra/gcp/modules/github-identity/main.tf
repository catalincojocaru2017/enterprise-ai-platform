# GitHub Actions proves who it is with a short-lived token. No service account key exists.
resource "google_iam_workload_identity_pool" "this" {
  project                   = var.project_id
  workload_identity_pool_id = "github"
  display_name              = "GitHub Actions"
}

resource "google_iam_workload_identity_pool_provider" "this" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.this.workload_identity_pool_id
  workload_identity_pool_provider_id = "actions"
  display_name                       = "One repository"

  # Without this condition, every repository on GitHub could ask for a token.
  attribute_condition = "assertion.repository_id == '${var.repository_id}'"

  attribute_mapping = {
    # The run id makes every audit log line lead back to one workflow run.
    "google.subject" = "assertion.repository_id + ':' + assertion.run_id"
    # A job without a GitHub environment gets 'none' and matches no grant.
    "attribute.environment" = "'environment' in assertion ? assertion.environment : 'none'"
  }

  oidc { issuer_uri = "https://token.actions.githubusercontent.com" }
}
