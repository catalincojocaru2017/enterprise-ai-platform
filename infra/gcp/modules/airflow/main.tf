# Managed Service for Apache Airflow, called Cloud Composer until 2026. The API still says composer.
resource "google_composer_environment" "this" {
  project = var.project_id
  region  = var.region
  name    = var.name
  config {
    environment_size           = "ENVIRONMENT_SIZE_SMALL"
    enable_private_environment = true
    node_config {
      network         = var.network_id
      subnetwork      = var.subnet_id
      service_account = var.service_account_email
    }
    software_config {
      image_version = var.image_version
      env_variables = var.env_variables
      airflow_config_overrides = {
        "core-dags_are_paused_at_creation" = "True" # a new DAG never starts by surprise
      }
    }
    workloads_config {
      scheduler {
        count      = 1
        cpu        = 0.5
        memory_gb  = 2
        storage_gb = 1
      }
      dag_processor {
        count      = 1
        cpu        = 1
        memory_gb  = 4
        storage_gb = 1
      }
      triggerer {
        count     = 1
        cpu       = 0.5
        memory_gb = 1
      }
      web_server {
        cpu        = 0.5
        memory_gb  = 2
        storage_gb = 1
      }
      worker {
        cpu        = 0.5
        memory_gb  = 2
        storage_gb = 1
        min_count  = 1
        max_count  = var.max_workers
      }
    }
  }
}
