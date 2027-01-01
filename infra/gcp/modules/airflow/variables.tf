variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }
variable "network_id" { type = string }
variable "subnet_id" { type = string }
variable "service_account_email" { type = string }

variable "image_version" {
  type        = string
  description = "Pin the exact build. Each build is supported for 12 months."
  validation {
    condition     = can(regex("^composer-3-airflow-[0-9.]+-build\\.[0-9]+$", var.image_version))
    error_message = "Use a full version such as composer-3-airflow-3.3.1-build.16."
  }
}

variable "env_variables" {
  type    = map(string)
  default = {}
}

variable "max_workers" {
  type    = number
  default = 3
}
