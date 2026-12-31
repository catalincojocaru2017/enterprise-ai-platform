variable "name" {
  type    = string
  default = "ai-lab"
}

variable "location" {
  type        = string
  default     = "westeurope"
  description = "Pick a region where you have quota for the GPU VM family."
}

variable "kubernetes_version" {
  type    = string
  default = "1.36"
}

variable "gpu_pool_enabled" {
  type        = bool
  default     = false
  description = "Off by default: the GPU node is most of the bill. Turn it on for a session, then off again."
}

variable "gpu_vm_size" {
  type        = string
  default     = "Standard_NC24ads_A100_v4"
  description = "One A100 80 GB. MIG needs an A100 or H100 size."
}

variable "gpu_spot" {
  type    = bool
  default = true
}

variable "api_server_allowed_cidrs" {
  type        = list(string)
  description = "Addresses that may reach the Kubernetes API, for example [\"203.0.113.7/32\"]."
}
