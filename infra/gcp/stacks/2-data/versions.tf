terraform {
  required_version = ">= 1.11"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.12"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
  backend "gcs" {} # bucket and prefix come from scripts/tf.sh, one state per stack and environment
}

provider "google" {
  project               = var.platform.project_id
  region                = var.platform.region
  user_project_override = true
  billing_project       = var.platform.project_id
}

provider "google-beta" {
  project = var.platform.project_id
  region  = var.platform.region
}

variable "platform" {
  type = object({
    project_id = string
    region     = string
    zone       = string
    env        = string
  })
  description = "The same file for all stacks: envs/<env>/platform.tfvars."
  validation {
    condition     = contains(["dev", "prod"], var.platform.env)
    error_message = "env is dev or prod."
  }
}

locals {
  labels  = { env = var.platform.env, managed_by = "terraform", stack = "2-data" }
  protect = var.platform.env == "prod" # the lab can be destroyed, production cannot
}
