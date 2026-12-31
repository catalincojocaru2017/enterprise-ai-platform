variable "project_id" { type = string }
variable "location" { type = string }

variable "contract" {
  description = "A decoded file from data-products/. platformctl checks it in CI before Terraform sees it."
  type = object({
    id          = string
    name        = string
    description = string
    domain      = string
    version     = string
    owner_email = string
    refresh     = object({ frequency = string, max_age_hours = number })
    access      = list(object({ id = string, name = string, role = string }))
    tables = list(object({
      name        = string
      description = string
      fresh_by    = optional(string)
      columns = list(object({
        name           = string
        type           = string
        description    = string
        required       = optional(bool, false)
        classification = optional(string, "internal")
        unique         = optional(bool, false)
        values         = optional(list(string))
        min            = optional(number)
        max            = optional(number)
      }))
    }))
  })
  validation {
    condition     = alltrue(flatten([for t in var.contract.tables : [for c in t.columns : c.classification != "personal"]]))
    error_message = "A data product must not publish personal data. Remove or transform the column first."
  }
  validation {
    condition     = alltrue([for a in var.contract.access : a.role == "roles/bigquery.dataViewer"])
    error_message = "Consumers read. Only the producer's pipeline writes."
  }
}

variable "producer_member" {
  type        = string
  description = "The pipeline account that writes the tables."
}

variable "consumers" {
  type        = map(string)
  default     = {}
  description = "access id from the contract => group:x@y or serviceAccount:x@y. People change per environment; the contract does not."
}

variable "published" {
  type        = bool
  default     = false
  description = "Turn on after the first pipeline run: quality scans and catalog assets need existing tables."
}

variable "protect" {
  type    = bool
  default = true
}
