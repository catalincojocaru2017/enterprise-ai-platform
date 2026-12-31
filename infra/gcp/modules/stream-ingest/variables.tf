variable "project_id" { type = string }
variable "region" { type = string }

variable "name" {
  type        = string
  description = "Name of the event stream, for example ticket-events."
}

variable "dataset_id" {
  type        = string
  description = "Raw dataset for good and rejected events."
}

variable "publishers" {
  type    = map(string)
  default = {}
}

variable "worker" {
  type        = object({ email = string, member = string })
  description = "Service account of the Dataflow workers."
}

variable "job" {
  type = object({
    template_path = string
    subnet        = string
    temp_bucket   = string
    max_workers   = optional(number, 2)
    machine_type  = optional(string, "n2d-standard-2")
  })
  default     = null
  description = "null = no running job. A streaming job costs money every hour, also without events."
}

variable "backlog_minutes" {
  type        = number
  default     = 5
  description = "Alert when the oldest event waits longer than this."
}

variable "notification_channels" {
  type    = list(string)
  default = []
}

variable "protect" {
  type    = bool
  default = true
}
