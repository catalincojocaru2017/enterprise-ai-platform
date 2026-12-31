mock_provider "google" {}

variables {
  project_id = "demo-project"
  location   = "europe-west4"
  datasets = {
    raw_events = {
      description = "x"
      layer       = "raw"
      writers     = { dataflow = "serviceAccount:a@demo-project.iam.gserviceaccount.com" }
      expire_days = 30
    }
  }
}

run "protected_by_default" {
  command = plan
  assert {
    condition     = google_bigquery_dataset.this["raw_events"].delete_contents_on_destroy == false && google_storage_bucket.landing.force_destroy == false
    error_message = "Data must survive a mistaken destroy unless protect is false."
  }
  assert {
    condition     = google_storage_bucket.landing.public_access_prevention == "enforced"
    error_message = "The landing bucket can never be public."
  }
  assert {
    condition     = google_bigquery_dataset_iam_member.this["raw_events/dataflow/write"].role == "roles/bigquery.dataEditor"
    error_message = "A writer gets dataEditor on its own dataset."
  }
  assert {
    condition     = google_bigquery_dataset.this["raw_events"].default_partition_expiration_ms == 2592000000
    error_message = "30 days in milliseconds."
  }
}

run "refuses_public_data" {
  command = plan
  variables {
    datasets = { raw_x = { description = "x", layer = "raw", readers = { all = "allUsers" } } }
  }
  expect_failures = [var.datasets]
}
