# Google creates this account on first use. Asking for it by name avoids a failed first apply.
resource "google_project_service_identity" "dataform" {
  provider = google-beta
  project  = var.project_id
  service  = "dataform.googleapis.com"
}

# Dataform's own account may only become the runner. It cannot read data itself.
resource "google_service_account_iam_member" "agent" {
  for_each           = toset(["roles/iam.serviceAccountUser", "roles/iam.serviceAccountTokenCreator"])
  service_account_id = var.runner.name
  role               = each.value
  member             = google_project_service_identity.dataform.member
}

resource "google_secret_manager_secret_iam_member" "git_token" {
  count     = var.git == null ? 0 : 1
  project   = var.project_id
  secret_id = var.git.token_secret
  role      = "roles/secretmanager.secretAccessor"
  member    = google_project_service_identity.dataform.member
}

resource "google_dataform_repository" "this" {
  project         = var.project_id
  region          = var.region
  name            = var.name
  service_account = var.runner.email
  dynamic "git_remote_settings" {
    for_each = var.git == null ? [] : [var.git]
    content {
      url                                 = git_remote_settings.value.url
      default_branch                      = git_remote_settings.value.branch
      authentication_token_secret_version = "projects/${var.project_id}/secrets/${git_remote_settings.value.token_secret}/versions/latest"
    }
  }
  depends_on = [google_service_account_iam_member.agent, google_secret_manager_secret_iam_member.git_token]
}

# A release is a fixed branch or tag, compiled with fixed variables. Airflow runs releases, never a workspace.
resource "google_dataform_repository_release_config" "live" {
  count         = var.git == null ? 0 : 1
  project       = var.project_id
  region        = var.region
  repository    = google_dataform_repository.this.name
  name          = "live"
  git_commitish = var.git.branch
  code_compilation_config {
    default_database = var.project_id
    default_location = var.region
    vars             = var.release_vars
  }
}
