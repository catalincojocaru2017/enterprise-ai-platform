locals {
  table = replace(var.name, "-", "_")
}

resource "google_pubsub_topic" "this" {
  project                    = var.project_id
  name                       = var.name
  message_retention_duration = "604800s" # 7 days: replay with a seek after a bad release
}

resource "google_pubsub_topic_iam_member" "publisher" {
  for_each = var.publishers
  project  = var.project_id
  topic    = google_pubsub_topic.this.name
  role     = "roles/pubsub.publisher"
  member   = each.value
}

# No Pub/Sub dead-letter topic: Dataflow acknowledges in batches, so delivery counts mean nothing there.
# The pipeline writes rejected events to its own table, together with the reason.
resource "google_pubsub_subscription" "dataflow" {
  project                    = var.project_id
  name                       = "${var.name}-dataflow"
  topic                      = google_pubsub_topic.this.id
  ack_deadline_seconds       = 60
  message_retention_duration = "604800s"
  expiration_policy { ttl = "" } # never delete it because it was quiet for a month
}

resource "google_pubsub_subscription_iam_member" "worker" {
  for_each     = toset(["roles/pubsub.subscriber", "roles/pubsub.viewer"])
  project      = var.project_id
  subscription = google_pubsub_subscription.dataflow.name
  role         = each.value
  member       = var.worker.member
}

# Terraform owns raw tables, because the pipeline needs them before it starts. Dataform owns everything after raw.
resource "google_bigquery_table" "events" {
  project                  = var.project_id
  dataset_id               = var.dataset_id
  table_id                 = local.table
  deletion_protection      = var.protect
  require_partition_filter = true # a query without a date fails, instead of reading all history
  clustering               = ["event_type", "ticket_id"]
  time_partitioning {
    type  = "DAY"
    field = "event_time"
  }
  schema = file("${path.module}/schemas/events.json")
}

resource "google_bigquery_table" "rejected" {
  project             = var.project_id
  dataset_id          = var.dataset_id
  table_id            = "${local.table}_rejected"
  deletion_protection = var.protect
  time_partitioning {
    type          = "DAY"
    field         = "rejected_at"
    expiration_ms = 30 * 86400000
  }
  schema = file("${path.module}/schemas/rejected.json")
}

resource "google_dataflow_flex_template_job" "this" {
  count                        = var.job == null ? 0 : 1
  project                      = var.project_id
  region                       = var.region
  name                         = var.name
  container_spec_gcs_path      = var.job.template_path
  service_account_email        = var.worker.email
  subnetwork                   = "https://www.googleapis.com/compute/v1/${var.job.subnet}"
  ip_configuration             = "WORKER_IP_PRIVATE"
  machine_type                 = var.job.machine_type
  max_workers                  = var.job.max_workers
  enable_streaming_engine      = true
  temp_location                = "gs://${var.job.temp_bucket}/dataflow/temp"
  staging_location             = "gs://${var.job.temp_bucket}/dataflow/staging"
  on_delete                    = "drain" # finish what was read; cancel would drop it
  skip_wait_on_job_termination = false
  parameters = {
    subscription = google_pubsub_subscription.dataflow.id
    events       = "${var.project_id}:${var.dataset_id}.${google_bigquery_table.events.table_id}"
    rejected     = "${var.project_id}:${var.dataset_id}.${google_bigquery_table.rejected.table_id}"
  }
  depends_on = [google_pubsub_subscription_iam_member.worker]
}

resource "google_monitoring_alert_policy" "backlog" {
  project               = var.project_id
  display_name          = "${var.name}: events are waiting"
  combiner              = "OR"
  severity              = "WARNING"
  notification_channels = var.notification_channels
  conditions {
    display_name = "Oldest unread event is older than ${var.backlog_minutes} minutes"
    condition_threshold {
      filter          = "resource.type = \"pubsub_subscription\" AND resource.labels.subscription_id = \"${google_pubsub_subscription.dataflow.name}\" AND metric.type = \"pubsub.googleapis.com/subscription/oldest_unacked_message_age\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.backlog_minutes * 60
      duration        = "300s"
      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }
    }
  }
  documentation {
    content   = "Playbook: docs/rca/11-stream-backlog.md"
    mime_type = "text/markdown"
  }
}
