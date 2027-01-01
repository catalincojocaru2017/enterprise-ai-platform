resource "google_sql_database_instance" "this" {
  project             = var.project_id
  region              = var.region
  name                = var.name
  database_version    = "POSTGRES_17"
  deletion_protection = var.protect

  settings {
    edition                     = "ENTERPRISE"
    tier                        = var.tier
    disk_size                   = 10
    disk_autoresize             = true
    deletion_protection_enabled = var.protect
    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = var.protect
    }
    ip_configuration {
      ipv4_enabled = false # no public address
      ssl_mode     = "ENCRYPTED_ONLY"
      psc_config {
        psc_enabled               = true
        allowed_consumer_projects = [var.project_id]
      }
    }
    database_flags {
      name  = "cloudsql.logical_decoding"
      value = "on"
    }
    # A stopped stream makes PostgreSQL keep its change log. This limit protects the disk;
    # the price is a full backfill if the stream stays away for too long.
    database_flags {
      name  = "max_slot_wal_keep_size"
      value = "4096"
    }
    # Logging that the CIS benchmark asks for: who connected, what changed the schema, what failed.
    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_error_verbosity"
      value = "default"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl"
    }
    database_flags {
      name  = "log_min_messages"
      value = "warning"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
  }

  lifecycle {
    ignore_changes = [settings[0].disk_size] # autoresize grows it; Terraform must not shrink it
  }
}

resource "google_sql_database" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = "support"
}

# The private address of the database inside our network.
resource "google_compute_address" "db" {
  project      = var.project_id
  region       = var.region
  name         = "${var.name}-db"
  subnetwork   = var.endpoint_subnet
  address_type = "INTERNAL"
}

resource "google_compute_forwarding_rule" "db" {
  project               = var.project_id
  region                = var.region
  name                  = "${var.name}-db"
  network               = var.network_id
  ip_address            = google_compute_address.db.id
  target                = google_sql_database_instance.this.psc_service_attachment_link
  load_balancing_scheme = ""
}

# Password: made in memory and written to Secret Manager and to the database in the same run. Never in the state file.
# If a run stops between the two, they differ: raise password_version by one and apply again.
ephemeral "random_password" "cdc" {
  length  = 32
  special = false
}

resource "google_secret_manager_secret" "cdc" {
  project   = var.project_id
  secret_id = "${var.name}-datastream"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "cdc" {
  secret                 = google_secret_manager_secret.cdc.id
  secret_data_wo         = ephemeral.random_password.cdc.result
  secret_data_wo_version = var.password_version
}

resource "google_sql_user" "cdc" {
  project             = var.project_id
  instance            = google_sql_database_instance.this.name
  name                = "datastream"
  password_wo         = ephemeral.random_password.cdc.result
  password_wo_version = var.password_version
}

data "google_project" "this" { project_id = var.project_id }

resource "google_secret_manager_secret_iam_member" "datastream" {
  project    = var.project_id
  secret_id  = google_secret_manager_secret.cdc.secret_id
  role       = "roles/secretmanager.secretAccessor"
  member     = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-datastream.iam.gserviceaccount.com"
  depends_on = [google_datastream_private_connection.this] # the first Datastream resource creates that account
}

# Lets "gcloud sql import" read the setup script. The instance has no other way in, by design.
resource "google_storage_bucket_iam_member" "import" {
  bucket = var.import_bucket
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_sql_database_instance.this.service_account_email_address}"
}

resource "google_datastream_private_connection" "this" {
  project               = var.project_id
  location              = var.region
  display_name          = var.name
  private_connection_id = var.name
  psc_interface_config {
    network_attachment = var.network_attachment
  }
}

resource "google_datastream_connection_profile" "source" {
  count                     = var.stream_enabled ? 1 : 0
  project                   = var.project_id
  location                  = var.region
  display_name              = "${var.name} source"
  connection_profile_id     = "${var.name}-source"
  create_without_validation = false
  postgresql_profile {
    hostname                       = google_compute_address.db.address
    port                           = 5432
    username                       = google_sql_user.cdc.name
    secret_manager_stored_password = google_secret_manager_secret_version.cdc.name
    database                       = google_sql_database.app.name
    ssl_config {
      server_verification {
        ca_certificate = google_sql_database_instance.this.server_ca_cert[0].cert
      }
    }
  }
  private_connectivity {
    private_connection = google_datastream_private_connection.this.id
  }
  depends_on = [google_compute_forwarding_rule.db, google_secret_manager_secret_iam_member.datastream]
}

resource "google_datastream_connection_profile" "target" {
  count                 = var.stream_enabled ? 1 : 0
  project               = var.project_id
  location              = var.region
  display_name          = "${var.name} target"
  connection_profile_id = "${var.name}-target"
  bigquery_profile {}
}

resource "google_datastream_stream" "this" {
  count         = var.stream_enabled ? 1 : 0
  project       = var.project_id
  location      = var.region
  stream_id     = var.name
  display_name  = var.name
  desired_state = "RUNNING"

  source_config {
    source_connection_profile = google_datastream_connection_profile.source[0].id
    postgresql_source_config {
      publication      = "datastream"
      replication_slot = "datastream"
      include_objects {
        dynamic "postgresql_schemas" {
          for_each = var.tables
          content {
            schema = postgresql_schemas.key
            dynamic "postgresql_tables" {
              for_each = postgresql_schemas.value
              content { table = postgresql_tables.value }
            }
          }
        }
      }
    }
  }
  destination_config {
    destination_connection_profile = google_datastream_connection_profile.target[0].id
    bigquery_destination_config {
      data_freshness = "${var.freshness_seconds}s"
      merge {} # tables look like the source; append_only would keep every change
      single_target_dataset { dataset_id = var.target_dataset }
    }
  }
  backfill_all {}
}

resource "google_monitoring_alert_policy" "lag" {
  count                 = var.stream_enabled ? 1 : 0
  project               = var.project_id
  display_name          = "${var.name}: copied data is old"
  combiner              = "OR"
  severity              = "WARNING"
  notification_channels = var.notification_channels
  conditions {
    display_name = "Freshness worse than three times the target"
    condition_threshold {
      filter          = "resource.type = \"datastream.googleapis.com/Stream\" AND resource.labels.stream_id = \"${google_datastream_stream.this[0].stream_id}\" AND metric.type = \"datastream.googleapis.com/stream/freshness\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.freshness_seconds * 3
      duration        = "600s"
      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MAX"
      }
    }
  }
  documentation {
    content   = "Playbook: docs/rca/12-cdc-lag.md"
    mime_type = "text/markdown"
  }
}
