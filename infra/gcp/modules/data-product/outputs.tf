output "dataset_id" { value = google_bigquery_dataset.this.dataset_id }
output "scan_ids" { value = [for s in google_dataplex_datascan.quality : s.data_scan_id] }
