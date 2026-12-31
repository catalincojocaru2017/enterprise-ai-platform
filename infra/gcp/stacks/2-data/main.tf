# The data platform. Switches keep the lab cheap: the three expensive services are off until you need them.
variable "streaming_template" {
  type        = string
  default     = null
  description = "gs:// path of the Dataflow template. null = no running job."
}

variable "cdc" {
  type        = object({ enabled = bool, stream = optional(bool, false) })
  default     = { enabled = false }
  description = "enabled makes the database, stream starts the copy."
}

variable "airflow" {
  type    = object({ enabled = bool, image_version = optional(string, "composer-3-airflow-3.2.2-build.20") })
  default = { enabled = false }
}

variable "dataform_git" {
  type        = object({ url = string, branch = optional(string, "main") })
  default     = null
  description = "Address of this repository. null = repository without a connection."
}

variable "published_products" {
  type        = set(string)
  default     = []
  description = "Contracts whose tables exist. Adding a name publishes the product in the catalog."
}

variable "consumers" {
  type        = map(map(string))
  default     = {}
  description = "product => access id => group: or serviceAccount:."
}

variable "llm_url" {
  type        = string
  default     = ""
  description = "Address of the model gateway. Empty = tickets stay without a label from the model."
}

data "terraform_remote_state" "foundation" {
  backend = "gcs"
  config = {
    bucket = "${var.platform.project_id}-tfstate"
    prefix = "1-foundation"
  }
}

locals {
  base  = data.terraform_remote_state.foundation.outputs
  ids   = local.base.identities
  alert = [local.base.notification_channel]

  # The golden path: a new file in data-products/ becomes a governed product. No Terraform knowledge needed.
  contract_dir = "${path.module}/../../../../data-products"
  contracts    = { for f in fileset(local.contract_dir, "*.yaml") : trimsuffix(f, ".yaml") => yamldecode(file("${local.contract_dir}/${f}")) }
}

module "lake" {
  source     = "../../modules/data-lake"
  project_id = var.platform.project_id
  location   = var.platform.region
  protect    = local.protect
  labels     = local.labels
  landing_readers = {
    airflow = local.ids["airflow-worker"].member
  }
  datasets = {
    raw_support = {
      description  = "Copy of the support database, kept fresh by Datastream"
      layer        = "raw"
      contains_pii = true
      readers      = { dataform = local.ids["dataform-runner"].member }
    }
    raw_events = {
      description = "Ticket events, written by Dataflow"
      layer       = "raw"
      writers     = { dataflow = local.ids["dataflow-worker"].member }
      readers     = { dataform = local.ids["dataform-runner"].member }
    }
    raw_files = {
      description = "Daily files from partners, loaded by Airflow"
      layer       = "raw"
      writers     = { airflow = local.ids["airflow-worker"].member }
      readers     = { dataform = local.ids["dataform-runner"].member }
    }
    staging = {
      description  = "Clean, typed, deduplicated. Built by Dataform"
      layer        = "staging"
      contains_pii = true
      writers      = { dataform = local.ids["dataform-runner"].member }
      readers      = { airflow = local.ids["airflow-worker"].member }
    }
    enriched = {
      description = "Labels written by the language model"
      layer       = "enriched"
      writers     = { airflow = local.ids["airflow-worker"].member }
      readers     = { dataform = local.ids["dataform-runner"].member }
    }
    dataform_assertions = {
      description = "Rows that broke a rule"
      layer       = "ops"
      expire_days = 30
      writers     = { dataform = local.ids["dataform-runner"].member }
    }
  }
}

module "ticket_events" {
  source                = "../../modules/stream-ingest"
  project_id            = var.platform.project_id
  region                = var.platform.region
  name                  = "ticket-events"
  dataset_id            = module.lake.dataset_ids["raw_events"]
  worker                = local.ids["dataflow-worker"]
  notification_channels = local.alert
  protect               = local.protect
  job = var.streaming_template == null ? null : {
    template_path = var.streaming_template
    subnet        = local.base.subnets["data"]
    temp_bucket   = local.base.work_bucket
  }
}

module "support_db" {
  source                = "../../modules/cdc-postgres"
  count                 = var.cdc.enabled ? 1 : 0
  project_id            = var.platform.project_id
  region                = var.platform.region
  name                  = "support"
  network_id            = local.base.network_id
  endpoint_subnet       = local.base.subnets["data"]
  network_attachment    = local.base.network_attachments["datastream"]
  target_dataset        = module.lake.dataset_names["raw_support"]
  tables                = { public = ["customers", "tickets"] }
  stream_enabled        = var.cdc.stream
  import_bucket         = module.lake.landing_bucket
  notification_channels = local.alert
  protect               = local.protect
}

module "dataform" {
  source     = "../../modules/dataform"
  project_id = var.platform.project_id
  region     = var.platform.region
  name       = "platform"
  runner     = local.ids["dataform-runner"]
  git = var.dataform_git == null ? null : {
    url          = var.dataform_git.url
    branch       = var.dataform_git.branch
    token_secret = "dataform-git-token"
  }
  release_vars = { env = var.platform.env }
}

module "product" {
  source          = "../../modules/data-product"
  for_each        = local.contracts
  project_id      = var.platform.project_id
  location        = var.platform.region
  contract        = each.value
  producer_member = local.ids["dataform-runner"].member
  consumers       = lookup(var.consumers, each.key, {})
  published       = contains(var.published_products, each.key)
  protect         = local.protect
}

module "airflow" {
  source                = "../../modules/airflow"
  count                 = var.airflow.enabled ? 1 : 0
  project_id            = var.platform.project_id
  region                = var.platform.region
  name                  = "platform"
  network_id            = local.base.network_id
  subnet_id             = local.base.subnets["data"]
  service_account_email = local.ids["airflow-worker"].email
  image_version         = var.airflow.image_version
  env_variables = {
    PLATFORM_PROJECT = var.platform.project_id
    PLATFORM_REGION  = var.platform.region
    LANDING_BUCKET   = module.lake.landing_bucket
    DATAFORM_RELEASE = coalesce(module.dataform.release_config, "not-connected")
    QUALITY_SCANS    = join(",", flatten([for p in module.product : p.scan_ids]))
    LLM_URL          = var.llm_url
  }
}

output "landing_bucket" { value = module.lake.landing_bucket }
output "ticket_topic" { value = module.ticket_events.topic }
output "sql_instance" { value = one(module.support_db[*].instance) }
output "dataform_repository" { value = module.dataform.repository }
output "dag_folder" { value = one(module.airflow[*].dag_folder) }
output "airflow_ui" { value = one(module.airflow[*].ui) }
output "product_datasets" { value = { for k, p in module.product : k => p.dataset_id } }
