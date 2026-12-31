mock_provider "google" {
  mock_resource "google_sql_database_instance" {
    defaults = {
      server_ca_cert              = [{ cert = "CERT" }]
      psc_service_attachment_link = "projects/p/regions/r/serviceAttachments/a"
    }
  }
}
mock_provider "random" {}

variables {
  project_id         = "demo-project"
  region             = "europe-west4"
  name               = "support"
  network_id         = "projects/demo-project/global/networks/platform"
  endpoint_subnet    = "projects/demo-project/regions/europe-west4/subnetworks/data"
  network_attachment = "projects/demo-project/regions/europe-west4/networkAttachments/datastream"
  target_dataset     = "projects/demo-project/datasets/raw_support"
  tables             = { public = ["customers", "tickets"] }
  import_bucket      = "demo-landing"
}

run "database_has_no_public_address" {
  command = plan
  assert {
    condition     = google_sql_database_instance.this.settings[0].ip_configuration[0].ipv4_enabled == false
    error_message = "The database must stay private."
  }
  assert {
    condition     = google_sql_database_instance.this.deletion_protection
    error_message = "A database is protected unless someone says otherwise."
  }
  assert {
    condition     = length(google_datastream_stream.this) == 0
    error_message = "The stream waits until the publication exists."
  }
}

run "stream_copies_only_named_tables" {
  command = apply # against the mock: nothing is created
  variables { stream_enabled = true }
  assert {
    condition = toset([
      for t in google_datastream_stream.this[0].source_config[0].postgresql_source_config[0].include_objects[0].postgresql_schemas[0].postgresql_tables : t.table
    ]) == toset(["customers", "tickets"])
    error_message = "Copy the named tables and nothing else."
  }
}
