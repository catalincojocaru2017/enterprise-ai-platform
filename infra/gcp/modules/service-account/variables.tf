variable "project_id" { type = string }

variable "name" {
  type        = string
  description = "Short name; becomes <name>@<project>.iam.gserviceaccount.com."
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.name))
    error_message = "6 to 30 lowercase letters, digits and hyphens."
  }
}

variable "purpose" {
  type        = string
  description = "One sentence. An account nobody can explain gets deleted."
}

variable "project_roles" {
  type        = set(string)
  default     = []
  description = "Roles on the whole project. Prefer a grant on one dataset, bucket or secret."
  validation {
    condition = length(setintersection(var.project_roles, [
      "roles/owner", "roles/editor", "roles/iam.serviceAccountTokenCreator", "roles/iam.serviceAccountUser",
    ])) == 0
    error_message = "Owner, Editor and project-wide impersonation are not allowed here."
  }
}

variable "impersonators" {
  type        = map(string)
  default     = {}
  description = "Who may sign in as this account without a key: label => principal."
}

variable "attachers" {
  type        = map(string)
  default     = {}
  description = "Who may attach this account to a job (actAs): label => member."
}
