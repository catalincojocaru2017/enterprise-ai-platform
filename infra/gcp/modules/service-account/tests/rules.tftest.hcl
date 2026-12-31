# Runs without a cloud account: terraform test
mock_provider "google" {}

variables {
  project_id = "demo-project"
  name       = "dataflow-worker"
  purpose    = "test"
}

run "accepts_a_narrow_role" {
  command = plan
  variables { project_roles = ["roles/dataflow.worker"] }
  assert {
    condition     = length(google_project_iam_member.roles) == 1
    error_message = "One role in, one grant out."
  }
}

run "refuses_owner" {
  command = plan
  variables { project_roles = ["roles/owner"] }
  expect_failures = [var.project_roles]
}

run "refuses_project_wide_impersonation" {
  command = plan
  variables { project_roles = ["roles/iam.serviceAccountTokenCreator"] }
  expect_failures = [var.project_roles]
}
