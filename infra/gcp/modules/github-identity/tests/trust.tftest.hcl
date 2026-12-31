mock_provider "google" {}

variables {
  project_id   = "demo-project"
  environments = ["dev-plan", "dev"]
}

run "trusts_one_repository" {
  command = apply # against the mock: nothing is created
  variables { repository_id = "123456" }
  assert {
    condition     = google_iam_workload_identity_pool_provider.this.attribute_condition == "assertion.repository_id == '123456'"
    error_message = "The provider must accept exactly one repository."
  }
  assert {
    condition     = endswith(output.principals["dev"], "/attribute.environment/dev")
    error_message = "Access must depend on the GitHub environment."
  }
}

run "refuses_a_repository_name" {
  command = plan
  variables { repository_id = "someone/repo" }
  expect_failures = [var.repository_id]
}
