# The Kubernetes cluster for model serving. Argo CD installs everything inside it: Terraform stops at the cluster door.
variable "gpu_pool" {
  type = object({
    machine_type = string
    accelerator  = string
    count        = optional(number, 1)
    nodes        = optional(number, 1)
    spot         = optional(bool, true)
  })
  default     = null
  description = "null = no GPU. See envs/dev/3-ai.tfvars for the two lab choices."
}

data "terraform_remote_state" "foundation" {
  backend = "gcs"
  config = {
    bucket = "${var.platform.project_id}-tfstate"
    prefix = "1-foundation"
  }
}

data "google_project" "this" { project_id = var.platform.project_id }

locals {
  base = data.terraform_remote_state.foundation.outputs
  # A Kubernetes service account, named directly in IAM. No Google service account and no key in between.
  external_secrets = "principal://iam.googleapis.com/projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${module.cluster.workload_pool}/subject/ns/external-secrets/sa/external-secrets"
}

module "cluster" {
  source               = "../../modules/gke"
  project_id           = var.platform.project_id
  zone                 = var.platform.zone
  name                 = "ai-platform"
  network_id           = local.base.network_id
  subnet_id            = local.base.subnets["gke"]
  pods_range           = "pods"
  services_range       = "services"
  node_service_account = local.base.identities["gke-nodes"].email
  gpu_pool             = var.gpu_pool
  protect              = local.protect
  labels               = local.labels
}

# External Secrets may read these two secrets, and no other.
resource "google_secret_manager_secret_iam_member" "external_secrets" {
  for_each  = toset(["grafana-admin", "vllm-api-key"])
  project   = var.platform.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = local.external_secrets
}

output "get_credentials" { value = module.cluster.get_credentials }
