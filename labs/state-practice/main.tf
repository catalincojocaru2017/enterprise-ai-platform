# Lab 7: a small playground with its own local state. Empty topics cost nothing.
terraform {
  required_version = ">= 1.11"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }
}

variable "project_id" { type = string }

provider "google" { project = var.project_id }

resource "google_pubsub_topic" "orders" {
  name   = "practice-orders"
  labels = { owner = "practice" }
}
