variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }

variable "subnets" {
  type = map(object({
    cidr      = string
    secondary = optional(map(string), {})
    flow_logs = optional(bool, true)
  }))
  description = "name => range. Ranges must not overlap: changing one later means moving workloads."
  validation {
    condition     = alltrue([for s in var.subnets : can(cidrhost(s.cidr, 0))])
    error_message = "Every subnet needs a valid CIDR range."
  }
}

variable "network_attachments" {
  type = map(object({
    subnet    = string
    producers = optional(list(string), [])
  }))
  default     = {}
  description = "Doors for Google-managed services that must reach private addresses, such as Datastream. An empty producers list accepts any project that knows the attachment; name the producer project where you can."
}

variable "worker_service_accounts" {
  type        = list(string)
  default     = []
  description = "Dataflow workers. They may talk to each other on the shuffle ports, and nobody else may."
}
