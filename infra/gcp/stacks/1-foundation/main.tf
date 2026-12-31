# Network, workload identities, registry and empty secrets. Changes rarely, breaks everything if wrong: so it has its own state.
variable "alert_email" {
  type        = string
  description = "A team mailbox, not a person."
}

variable "datastream_producers" {
  type        = list(string)
  default     = []
  description = "Project that hosts Datastream's interface. Empty accepts any; fill it in after the first connection."
}

data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "${var.platform.project_id}-tfstate"
    prefix = "0-bootstrap"
  }
}

locals {
  applier = { terraform = data.terraform_remote_state.bootstrap.outputs.applier_member }

  # One identity per job. The table in docs/security.md explains each line.
  identities = {
    dataflow-worker = {
      purpose = "Runs streaming workers"
      roles   = ["roles/dataflow.worker"]
    }
    dataform-runner = {
      purpose = "Runs SQL transformations"
      roles   = ["roles/bigquery.user"] # jobUser is not enough: Dataform asks to create datasets, even existing ones
    }
    airflow-worker = {
      purpose = "Runs orchestration tasks"
      roles   = ["roles/composer.worker", "roles/bigquery.jobUser", "roles/dataform.editor", "roles/dataplex.dataScanEditor"]
    }
    gke-nodes = {
      purpose = "Identity of Kubernetes nodes, not of pods"
      roles   = ["roles/container.defaultNodeServiceAccount"]
    }
  }
}

module "identity" {
  source        = "../../modules/service-account"
  for_each      = local.identities
  project_id    = var.platform.project_id
  name          = each.key
  purpose       = each.value.purpose
  project_roles = each.value.roles
  attachers     = local.applier
}

# Airflow starts Dataform runs, so it must be allowed to act as the runner.
resource "google_service_account_iam_member" "airflow_uses_runner" {
  service_account_id = module.identity["dataform-runner"].name
  role               = "roles/iam.serviceAccountUser"
  member             = module.identity["airflow-worker"].member
}

module "network" {
  source     = "../../modules/network"
  project_id = var.platform.project_id
  region     = var.platform.region
  name       = "platform"
  subnets = {
    data = { cidr = "10.10.0.0/22" }
    gke = {
      cidr      = "10.10.8.0/22"
      secondary = { pods = "10.20.0.0/16", services = "10.30.0.0/20" }
    }
    connect = { cidr = "10.10.12.0/26", flow_logs = false }
  }
  network_attachments = {
    datastream = { subnet = "connect", producers = var.datastream_producers }
  }
  worker_service_accounts = [module.identity["dataflow-worker"].email]
}

resource "google_artifact_registry_repository" "images" {
  project       = var.platform.project_id
  location      = var.platform.region
  repository_id = "platform"
  format        = "DOCKER"
  labels        = local.labels
  cleanup_policies {
    id     = "keep-10"
    action = "KEEP"
    most_recent_versions { keep_count = 10 }
  }
  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"
    condition { older_than = "2592000s" }
  }
}

resource "google_artifact_registry_repository_iam_member" "pull" {
  for_each   = { nodes = "gke-nodes", dataflow = "dataflow-worker" }
  project    = var.platform.project_id
  location   = var.platform.region
  repository = google_artifact_registry_repository.images.name
  role       = "roles/artifactregistry.reader"
  member     = module.identity[each.value].member
}

resource "google_storage_bucket" "work" {
  project                     = var.platform.project_id
  name                        = "${var.platform.project_id}-work"
  location                    = var.platform.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = !local.protect
  labels                      = local.labels
  lifecycle_rule {
    condition {
      age            = 14
      matches_prefix = ["dataflow/temp/"]
    }
    action { type = "Delete" }
  }
}

resource "google_storage_bucket_iam_member" "work" {
  bucket = google_storage_bucket.work.name
  role   = "roles/storage.objectUser"
  member = module.identity["dataflow-worker"].member
}

# Terraform makes the container; a person or a rotation job adds the value. So no value reaches the state file.
resource "google_secret_manager_secret" "this" {
  for_each  = toset(["grafana-admin", "vllm-api-key", "dataform-git-token"])
  project   = var.platform.project_id
  secret_id = each.value
  labels    = local.labels
  replication {
    user_managed {
      replicas { location = var.platform.region }
    }
  }
}

resource "google_secret_manager_secret_iam_member" "airflow_llm_key" {
  project   = var.platform.project_id
  secret_id = google_secret_manager_secret.this["vllm-api-key"].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = module.identity["airflow-worker"].member
}

resource "google_monitoring_notification_channel" "email" {
  project      = var.platform.project_id
  display_name = "Platform team"
  type         = "email"
  labels       = { email_address = var.alert_email }
}

output "network_id" { value = module.network.network_id }
output "subnets" { value = module.network.subnets }
output "network_attachments" { value = module.network.network_attachments }
output "identities" { value = { for k, i in module.identity : k => { email = i.email, member = i.member, name = i.name } } }
output "image_repository" { value = "${var.platform.region}-docker.pkg.dev/${var.platform.project_id}/${google_artifact_registry_repository.images.name}" }
output "work_bucket" { value = google_storage_bucket.work.name }
output "notification_channel" { value = google_monitoring_notification_channel.email.id }
