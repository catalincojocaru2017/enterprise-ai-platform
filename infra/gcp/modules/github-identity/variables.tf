variable "project_id" { type = string }

variable "repository_id" {
  type        = string
  description = "The numeric id, not the name: a deleted name can be registered by someone else. curl -s https://api.github.com/repos/OWNER/REPO | jq .id"
  validation {
    condition     = can(regex("^[0-9]+$", var.repository_id))
    error_message = "Use the numeric repository id."
  }
}

variable "environments" {
  type        = set(string)
  description = "GitHub environments that may sign in, for example dev-plan and dev."
}
