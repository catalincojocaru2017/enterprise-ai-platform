mock_provider "google" {}

variables {
  project_id = "demo-project"
  region     = "europe-west4"
  name       = "ticket-events"
  dataset_id = "raw_events"
  worker     = { email = "w@demo-project.iam.gserviceaccount.com", member = "serviceAccount:w@demo-project.iam.gserviceaccount.com" }
}

run "no_job_no_bill" {
  command = plan
  assert {
    condition     = length(google_dataflow_flex_template_job.this) == 0
    error_message = "A streaming job must be a decision, not a default."
  }
  assert {
    condition     = google_bigquery_table.events.require_partition_filter
    error_message = "Queries on events must name a date."
  }
}

run "job_is_private_and_drains" {
  command = plan
  variables {
    job = { template_path = "gs://b/t.json", subnet = "projects/demo-project/regions/europe-west4/subnetworks/data", temp_bucket = "b" }
  }
  assert {
    condition     = google_dataflow_flex_template_job.this[0].ip_configuration == "WORKER_IP_PRIVATE" && google_dataflow_flex_template_job.this[0].on_delete == "drain"
    error_message = "Workers have no public address, and an update must not drop events."
  }
}
