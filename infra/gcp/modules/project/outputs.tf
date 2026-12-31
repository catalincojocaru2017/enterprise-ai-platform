output "project_id" {
  value      = data.google_project.this.project_id
  depends_on = [google_project_service.this] # callers wait until the APIs are on
}

output "number" { value = data.google_project.this.number }
