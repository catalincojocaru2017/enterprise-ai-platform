variable "project_id" { type = string }
variable "location" { type = string }

variable "protect" {
  type        = bool
  default     = true
  description = "true refuses to delete datasets or buckets that still hold data. Set false only in a lab."
}

variable "landing_retention_days" {
  type    = number
  default = 90
}

variable "datasets" {
  type = map(object({
    description    = string
    layer          = string
    readers        = optional(map(string), {})
    writers        = optional(map(string), {})
    expire_days    = optional(number)
    contains_pii   = optional(bool, false)
    time_travel_hr = optional(number, 168)
  }))
  description = "readers and writers are label => member, such as pipeline => serviceAccount:x@y."
  validation {
    condition     = alltrue([for d in var.datasets : contains(["raw", "staging", "enriched", "ops"], d.layer)])
    error_message = "layer must be raw, staging, enriched or ops. Published data belongs in a data product."
  }
  validation {
    condition = alltrue(flatten([for d in var.datasets : [
      for m in concat(values(d.readers), values(d.writers)) : !contains(["allUsers", "allAuthenticatedUsers"], m)
    ]]))
    error_message = "Datasets are never public."
  }
}

variable "landing_writers" {
  type    = map(string)
  default = {}
}

variable "landing_readers" {
  type    = map(string)
  default = {}
}

variable "labels" {
  type    = map(string)
  default = {}
}
