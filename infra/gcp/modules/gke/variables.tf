variable "project_id" { type = string }
variable "zone" {
  type        = string
  description = "One zone: the first zonal cluster has no management fee, and GPUs live in few zones. Use a region for production."
}
variable "name" { type = string }
variable "network_id" { type = string }
variable "subnet_id" { type = string }
variable "pods_range" { type = string }
variable "services_range" { type = string }
variable "node_service_account" { type = string }

variable "kubernetes_version" {
  type        = string
  default     = "1.36"
  description = "Lowest control plane version. The release channel moves it forward from there."
}

variable "system_nodes" {
  type    = object({ machine_type = string, min = number, max = number })
  default = { machine_type = "e2-standard-4", min = 2, max = 4 }
}

variable "gpu_pool" {
  type = object({
    machine_type = string
    accelerator  = string
    count        = optional(number, 1)
    nodes        = optional(number, 1)
    spot         = optional(bool, true)
  })
  default     = null
  description = "null = no GPU node. It is most of the bill: turn it on for a session, then off."
}

variable "protect" {
  type    = bool
  default = true
}

variable "labels" {
  type    = map(string)
  default = {}
}
