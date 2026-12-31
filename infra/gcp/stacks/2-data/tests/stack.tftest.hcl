# The whole data stack, with the real contracts from data-products/, against a fake cloud.
mock_provider "google" {
  mock_resource "google_sql_database_instance" {
    defaults = {
      server_ca_cert = [{ cert = "CERT" }]
    }
  }
}
mock_provider "google-beta" {}
mock_provider "random" {}

override_data {
  target = data.terraform_remote_state.foundation
  values = {
    outputs = {
      network_id           = "projects/demo-project/global/networks/platform"
      subnets              = { data = "projects/demo-project/regions/europe-west4/subnetworks/data" }
      network_attachments  = { datastream = "projects/demo-project/regions/europe-west4/networkAttachments/datastream" }
      work_bucket          = "demo-project-work"
      notification_channel = "projects/demo-project/notificationChannels/1"
      identities = { for n in ["dataflow-worker", "dataform-runner", "airflow-worker"] : n => {
        email  = "${n}@demo-project.iam.gserviceaccount.com"
        member = "serviceAccount:${n}@demo-project.iam.gserviceaccount.com"
        name   = "projects/demo-project/serviceAccounts/${n}@demo-project.iam.gserviceaccount.com"
      } }
    }
  }
}

variables {
  platform = { project_id = "demo-project", region = "europe-west4", zone = "europe-west4-a", env = "dev" }
}

run "resting_state_is_cheap" {
  command = plan
  assert {
    condition     = length(module.support_db) == 0 && length(module.airflow) == 0 && module.ticket_events.job_id == null
    error_message = "By default nothing that bills by the hour may run."
  }
  assert {
    condition     = contains(keys(module.product), "support-insights")
    error_message = "Every contract file must become a product."
  }
}

run "everything_on" {
  command = plan
  variables {
    streaming_template = "gs://demo-project-work/templates/x.json"
    cdc                = { enabled = true, stream = true }
    airflow            = { enabled = true }
    dataform_git       = { url = "https://github.com/example/repo.git" }
    published_products = ["support-insights"]
    consumers          = { support-insights = { analyst = "group:analysts@example.com" } }
  }
  assert {
    condition     = length(module.product["support-insights"].scan_ids) == 2
    error_message = "Two tables, two quality scans."
  }
}
