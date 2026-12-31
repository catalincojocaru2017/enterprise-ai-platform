mock_provider "google" {}

variables {
  project_id      = "demo-project"
  location        = "europe-west4"
  producer_member = "serviceAccount:runner@demo-project.iam.gserviceaccount.com"
  consumers       = { analyst = "group:analysts@example.com" }
  contract = {
    id          = "support-insights"
    name        = "Support insights"
    description = "x"
    domain      = "support"
    version     = "1.0.0"
    owner_email = "owner@example.com"
    refresh     = { frequency = "Daily", max_age_hours = 26 }
    access      = [{ id = "analyst", name = "Analysts", role = "roles/bigquery.dataViewer" }]
    tables = [{
      name        = "ticket_facts"
      description = "x"
      fresh_by    = "refreshed_at"
      columns = [
        { name = "ticket_id", type = "INT64", description = "x", required = true, unique = true },
        { name = "status", type = "STRING", description = "x", values = ["open", "solved"] },
        { name = "hours", type = "FLOAT64", description = "x", min = 0 },
        { name = "refreshed_at", type = "TIMESTAMP", description = "x", required = true },
      ]
    }]
  }
}

run "first_the_dataset" {
  command = plan
  assert {
    condition     = google_bigquery_dataset.this.dataset_id == "dp_support_insights" && length(google_dataplex_data_product.this) == 0
    error_message = "Before the first run there is a dataset and nothing in the catalog."
  }
}

run "publishing_turns_the_contract_into_checks" {
  command = plan
  variables { published = true }
  assert {
    # 2 required, 1 unique, 1 list of values, 1 range, 1 freshness
    condition     = length(google_dataplex_datascan.quality["ticket_facts"].data_quality_spec[0].rules) == 6
    error_message = "Every promise in the contract needs one quality rule."
  }
  assert {
    condition     = one(one(google_dataplex_data_product.this[0].access_groups).principal).google_group == "analysts@example.com"
    error_message = "The consumer group must appear in the catalog."
  }
}

run "refuses_personal_data" {
  command = plan
  variables {
    contract = {
      id          = "leaky"
      name        = "x"
      description = "x"
      domain      = "x"
      version     = "1.0.0"
      owner_email = "o@example.com"
      refresh     = { frequency = "Daily", max_age_hours = 26 }
      access      = []
      tables      = [{ name = "t", description = "x", columns = [{ name = "email", type = "STRING", description = "x", classification = "personal" }] }]
    }
  }
  expect_failures = [var.contract]
}
