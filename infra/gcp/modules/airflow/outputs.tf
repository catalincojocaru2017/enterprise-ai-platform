output "dag_folder" { value = google_composer_environment.this.config[0].dag_gcs_prefix }
output "ui" { value = google_composer_environment.this.config[0].airflow_uri }
