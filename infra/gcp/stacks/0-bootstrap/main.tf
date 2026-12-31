# Run once per environment by a person, with their own login. Everything later runs in CI.
variable "github_repository_id" {
  type        = string
  description = "Numeric id: curl -s https://api.github.com/repos/OWNER/REPO | jq .id"
}

variable "billing_account" {
  type    = string
  default = null
}

variable "monthly_budget" {
  type    = number
  default = 0
}

module "project" {
  source          = "../../modules/project"
  project_id      = var.platform.project_id
  billing_account = var.billing_account
  monthly_budget  = var.monthly_budget
  labels          = local.labels
  services = [for s in [
    "artifactregistry", "bigquery", "billingbudgets", "cloudbuild", "cloudresourcemanager", "composer", "compute", "container",
    "dataflow", "dataform", "dataplex", "datalineage", "datastream", "dns", "iam", "iamcredentials", "logging", "monitoring",
    "pubsub", "secretmanager", "serviceusage", "sqladmin", "sts", "storage",
  ] : "${s}.googleapis.com"]
}

resource "google_storage_bucket" "state" {
  project                     = module.project.project_id
  name                        = "${var.platform.project_id}-tfstate"
  location                    = var.platform.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  labels                      = local.labels
  versioning { enabled = true } # every apply keeps the previous state: that is the undo button
  lifecycle_rule {
    condition {
      num_newer_versions         = 50
      days_since_noncurrent_time = 90
    }
    action { type = "Delete" }
  }
  lifecycle { prevent_destroy = true }
}

module "github" {
  source        = "../../modules/github-identity"
  project_id    = module.project.project_id
  repository_id = var.github_repository_id
  environments  = ["${var.platform.env}-plan", var.platform.env]
}

# Reads everything, changes nothing. Pull requests use this one.
module "planner" {
  source        = "../../modules/service-account"
  project_id    = module.project.project_id
  name          = "terraform-plan"
  purpose       = "Terraform plan and drift checks from GitHub Actions"
  project_roles = ["roles/viewer", "roles/iam.securityReviewer", "roles/serviceusage.serviceUsageConsumer"]
  impersonators = { plan = module.github.principals["${var.platform.env}-plan"] }
}

resource "google_storage_bucket_iam_member" "planner_reads_state" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = module.planner.member
}

# Changes the platform. Only the protected GitHub environment can use it.
module "applier" {
  source     = "../../modules/service-account"
  project_id = module.project.project_id
  name       = "terraform-apply"
  purpose    = "Terraform apply and data releases from GitHub Actions"
  project_roles = [
    "roles/artifactregistry.admin", "roles/bigquery.admin", "roles/cloudbuild.builds.editor", "roles/cloudsql.admin", "roles/composer.admin",
    "roles/compute.networkAdmin", "roles/compute.securityAdmin", "roles/container.admin", "roles/dataflow.admin",
    "roles/dataform.admin", "roles/dataplex.admin", "roles/datastream.admin", "roles/dns.admin", "roles/iam.serviceAccountAdmin",
    "roles/monitoring.admin", "roles/pubsub.admin", "roles/secretmanager.admin", "roles/serviceusage.serviceUsageAdmin", "roles/storage.admin",
    "roles/viewer",
  ]
  impersonators = { apply = module.github.principals[var.platform.env] }
}

# It must grant roles to pipelines, but not Owner to itself. The condition lists what it may hand out.
locals {
  grantable_roles = [
    "roles/bigquery.jobUser", "roles/bigquery.user", "roles/composer.worker", "roles/container.defaultNodeServiceAccount",
    "roles/dataflow.worker", "roles/dataform.editor", "roles/dataplex.dataScanEditor",
  ]
}

resource "google_project_iam_member" "applier_grants" {
  project = module.project.project_id
  role    = "roles/resourcemanager.projectIamAdmin"
  member  = module.applier.member
  condition {
    title       = "only-pipeline-roles"
    description = "May grant and revoke only the listed roles"
    expression  = "api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly([${join(", ", [for r in local.grantable_roles : "'${r}'"])}])"
  }
}

output "state_bucket" { value = google_storage_bucket.state.name }
output "github_variables" {
  description = "Copy these into the GitHub environments."
  value = {
    GCP_PROJECT           = var.platform.project_id
    GCP_REGION            = var.platform.region
    WIF_PROVIDER          = module.github.provider_name
    PLAN_SERVICE_ACCOUNT  = module.planner.email
    APPLY_SERVICE_ACCOUNT = module.applier.email
  }
}
output "applier_member" { value = module.applier.member }
