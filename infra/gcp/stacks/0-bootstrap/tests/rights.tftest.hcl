mock_provider "google" {}

variables {
  platform             = { project_id = "demo-project", region = "europe-west4", zone = "europe-west4-a", env = "dev" }
  github_repository_id = "123456"
}

run "automation_cannot_make_itself_owner" {
  command = plan
  assert {
    condition     = !strcontains(google_project_iam_member.applier_grants.condition[0].expression, "roles/owner") && strcontains(google_project_iam_member.applier_grants.condition[0].expression, "hasOnly")
    error_message = "The apply account may only hand out the listed roles."
  }
  assert {
    condition     = google_storage_bucket.state.versioning[0].enabled
    error_message = "State without versions has no undo."
  }
}
