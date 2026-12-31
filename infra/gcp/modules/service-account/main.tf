resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = var.name
  display_name = var.name
  description  = var.purpose
}

resource "google_project_iam_member" "roles" {
  for_each = var.project_roles
  project  = var.project_id
  role     = each.value
  member   = google_service_account.this.member
}

resource "google_service_account_iam_member" "impersonate" {
  for_each           = var.impersonators
  service_account_id = google_service_account.this.name
  role               = "roles/iam.workloadIdentityUser"
  member             = each.value
}

resource "google_service_account_iam_member" "attach" {
  for_each           = var.attachers
  service_account_id = google_service_account.this.name
  role               = "roles/iam.serviceAccountUser"
  member             = each.value
}
