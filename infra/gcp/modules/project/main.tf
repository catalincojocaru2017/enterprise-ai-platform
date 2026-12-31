resource "google_project" "this" {
  count               = var.create ? 1 : 0
  project_id          = var.project_id
  name                = var.project_id
  folder_id           = var.folder_id
  billing_account     = var.billing_account
  auto_create_network = false
  deletion_policy     = "PREVENT"
  labels              = var.labels

  lifecycle {
    precondition {
      condition     = var.folder_id != null && var.billing_account != null
      error_message = "Creating a project needs folder_id and billing_account."
    }
  }
}

data "google_project" "this" {
  project_id = var.project_id
  depends_on = [google_project.this]
}

resource "google_project_service" "this" {
  for_each           = var.services
  project            = data.google_project.this.project_id
  service            = each.value
  disable_on_destroy = false # another stack may still need the API
}

resource "google_project_iam_audit_config" "this" {
  for_each = var.audited_services
  project  = data.google_project.this.project_id
  service  = each.value
  audit_log_config { log_type = "DATA_READ" }
  audit_log_config { log_type = "DATA_WRITE" }
}

resource "google_billing_budget" "this" {
  count           = var.monthly_budget > 0 ? 1 : 0
  billing_account = var.billing_account
  display_name    = "${var.project_id} monthly"
  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }
  amount {
    specified_amount { units = tostring(floor(var.monthly_budget)) }
  }
  dynamic "threshold_rules" {
    for_each = [0.5, 0.9, 1.0]
    content { threshold_percent = threshold_rules.value }
  }
  lifecycle {
    precondition {
      condition     = var.billing_account != null
      error_message = "A budget needs billing_account."
    }
  }
}
