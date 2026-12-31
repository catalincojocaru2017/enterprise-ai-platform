resource "google_compute_network" "this" {
  project                 = var.project_id
  name                    = var.name
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "this" {
  for_each                 = var.subnets
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.this.id
  name                     = "${var.name}-${each.key}"
  ip_cidr_range            = each.value.cidr
  private_ip_google_access = true # reach Google APIs without a public address

  dynamic "secondary_ip_range" {
    for_each = each.value.secondary
    content {
      range_name    = secondary_ip_range.key
      ip_cidr_range = secondary_ip_range.value
    }
  }
  dynamic "log_config" {
    for_each = each.value.flow_logs ? [1] : []
    content {
      aggregation_interval = "INTERVAL_5_MIN"
      flow_sampling        = 0.1
      metadata             = "INCLUDE_ALL_METADATA"
    }
  }
}

# Outbound only: image and package downloads. Nothing can connect inwards.
resource "google_compute_router" "this" {
  project = var.project_id
  region  = var.region
  name    = var.name
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  project                            = var.project_id
  region                             = var.region
  router                             = google_compute_router.this.name
  name                               = var.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
  log_config {
    enable = true
    filter = "ERRORS_ONLY" # shows port exhaustion
  }
}

# Google APIs resolve to private.googleapis.com, so that traffic stays on Google's network.
locals {
  private_vips = ["199.36.153.8", "199.36.153.9", "199.36.153.10", "199.36.153.11"]
  api_domains  = toset(["googleapis.com", "pkg.dev", "gcr.io"])
}

resource "google_dns_managed_zone" "google_apis" {
  for_each    = local.api_domains
  project     = var.project_id
  name        = "${var.name}-${replace(each.value, ".", "-")}"
  dns_name    = "${each.value}."
  description = "Private path to Google APIs"
  visibility  = "private"
  private_visibility_config {
    networks { network_url = google_compute_network.this.id }
  }
}

resource "google_dns_record_set" "apex" {
  for_each     = local.api_domains
  project      = var.project_id
  managed_zone = google_dns_managed_zone.google_apis[each.value].name
  name         = each.value == "googleapis.com" ? "private.googleapis.com." : "${each.value}."
  type         = "A"
  ttl          = 300
  rrdatas      = local.private_vips
}

resource "google_dns_record_set" "wildcard" {
  for_each     = local.api_domains
  project      = var.project_id
  managed_zone = google_dns_managed_zone.google_apis[each.value].name
  name         = "*.${each.value}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = [google_dns_record_set.apex[each.value].name]
}

# One policy for the whole network, readable in one place.
resource "google_compute_network_firewall_policy" "this" {
  project     = var.project_id
  name        = var.name
  description = "Rules follow the identity of the workload, not its address"
}

resource "google_compute_network_firewall_policy_association" "this" {
  project           = var.project_id
  name              = var.name
  firewall_policy   = google_compute_network_firewall_policy.this.name
  attachment_target = google_compute_network.this.id
}

resource "google_compute_network_firewall_policy_rule" "dataflow" {
  count                   = length(var.worker_service_accounts) > 0 ? 1 : 0
  project                 = var.project_id
  firewall_policy         = google_compute_network_firewall_policy.this.name
  priority                = 1000
  rule_name               = "dataflow-workers"
  direction               = "INGRESS"
  action                  = "allow"
  target_service_accounts = var.worker_service_accounts
  match {
    src_ip_ranges = [for s in var.subnets : s.cidr]
    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["12345-12346"]
    }
  }
}

# Google already denies unmatched inbound traffic, silently. This rule does the same and writes a log.
resource "google_compute_network_firewall_policy_rule" "deny_in" {
  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.this.name
  priority        = 65000
  rule_name       = "deny-inbound-and-log"
  direction       = "INGRESS"
  action          = "deny"
  enable_logging  = true
  match {
    src_ip_ranges = ["0.0.0.0/0"]
    layer4_configs { ip_protocol = "all" }
  }
}

resource "google_compute_network_attachment" "this" {
  for_each              = var.network_attachments
  project               = var.project_id
  region                = var.region
  name                  = "${var.name}-${each.key}"
  description           = "Lets ${each.key} reach private addresses"
  subnetworks           = [google_compute_subnetwork.this[each.value.subnet].id]
  connection_preference = length(each.value.producers) > 0 ? "ACCEPT_MANUAL" : "ACCEPT_AUTOMATIC"
  producer_accept_lists = each.value.producers
}
