variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }

variable "network_id" { type = string }
variable "endpoint_subnet" {
  type        = string
  description = "Subnet that holds the private address of the database."
}
variable "network_attachment" {
  type        = string
  description = "The door that Datastream uses into the network."
}

variable "target_dataset" {
  type        = string
  description = "projects/<project>/datasets/<raw dataset>"
}

variable "tables" {
  type        = map(list(string))
  description = "schema => tables to copy. Name them: copying everything also copies tomorrow's secrets."
}

variable "stream_enabled" {
  type        = bool
  default     = false
  description = "Turn on after the publication and the replication slot exist in the database."
}

variable "freshness_seconds" {
  type        = number
  default     = 900
  description = "How old data in BigQuery may be. Lower means more merge work, and more cost."
}

variable "tier" {
  type    = string
  default = "db-custom-1-3840"
}

variable "import_bucket" { type = string }

variable "password_version" {
  type        = number
  default     = 1
  description = "Raise by one to rotate the replication password."
}

variable "notification_channels" {
  type    = list(string)
  default = []
}

variable "protect" {
  type    = bool
  default = true
}
