variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }

variable "runner" {
  type        = object({ email = string, member = string, name = string })
  description = "Service account that runs the SQL. Dataform refuses its own shared account."
}

variable "git" {
  type = object({
    url          = string
    branch       = optional(string, "main")
    token_secret = string
  })
  default     = null
  description = "HTTPS address, branch, and the id of a secret that holds a read-only token."
}

variable "release_vars" {
  type        = map(string)
  default     = {}
  description = "Values for the variables in workflow_settings.yaml."
}
