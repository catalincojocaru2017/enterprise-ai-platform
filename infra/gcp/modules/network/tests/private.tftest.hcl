mock_provider "google" {}

variables {
  project_id = "demo-project"
  region     = "europe-west4"
  name       = "platform"
  subnets = {
    data = { cidr = "10.10.0.0/22" }
    gke  = { cidr = "10.10.8.0/22", secondary = { pods = "10.20.0.0/16" } }
  }
}

run "subnets_are_private" {
  command = plan
  assert {
    condition     = alltrue([for s in google_compute_subnetwork.this : s.private_ip_google_access])
    error_message = "Every subnet must reach Google APIs privately."
  }
  assert {
    condition     = google_compute_network_firewall_policy_rule.deny_in.enable_logging && google_compute_network_firewall_policy_rule.deny_in.action == "deny"
    error_message = "Blocked inbound traffic must be logged."
  }
  assert {
    condition     = length(google_compute_network_firewall_policy_rule.dataflow) == 0
    error_message = "No workers, no hole in the firewall."
  }
}

run "named_producers_need_approval" {
  command = plan
  variables {
    network_attachments = { datastream = { subnet = "data", producers = ["producer-project"] } }
  }
  assert {
    condition     = google_compute_network_attachment.this["datastream"].connection_preference == "ACCEPT_MANUAL"
    error_message = "A named producer must switch the attachment to manual acceptance."
  }
}

run "refuses_a_bad_range" {
  command = plan
  variables { subnets = { data = { cidr = "10.10.0.0" } } }
  expect_failures = [var.subnets]
}
