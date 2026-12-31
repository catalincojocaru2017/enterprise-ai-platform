variable "project_id" { type = string }

variable "create" {
  type        = bool
  default     = false
  description = "true creates the project (needs a folder and billing rights). false adopts one that exists, which is what a personal account needs."
}

variable "folder_id" {
  type    = string
  default = null
}

variable "billing_account" {
  type    = string
  default = null
}

variable "services" {
  type        = set(string)
  description = "APIs to switch on, for example bigquery.googleapis.com."
  validation {
    condition     = alltrue([for s in var.services : endswith(s, ".googleapis.com")])
    error_message = "Use full API names, such as bigquery.googleapis.com."
  }
}

variable "audited_services" {
  type        = set(string)
  default     = ["secretmanager.googleapis.com", "iam.googleapis.com"]
  description = "Services that also log who read data. BigQuery always does."
}

variable "monthly_budget" {
  type        = number
  default     = 0
  description = "Warn at 50, 90 and 100 percent of this amount, in the billing account's currency. 0 = no budget. A budget warns; it never stops spending."
}

variable "labels" {
  type    = map(string)
  default = {}
}
