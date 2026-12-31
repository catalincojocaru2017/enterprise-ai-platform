resource "google_storage_bucket" "landing" {
  project                     = var.project_id
  name                        = "${var.project_id}-landing"
  location                    = var.location
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = !var.protect
  labels                      = var.labels
  versioning { enabled = true }
  lifecycle_rule {
    condition { age = 30 }
    action {
      type          = "SetStorageClass"
      storage_class = "NEARLINE"
    }
  }
  lifecycle_rule {
    condition { age = var.landing_retention_days }
    action { type = "Delete" }
  }
  lifecycle_rule {
    condition { days_since_noncurrent_time = 7 }
    action { type = "Delete" }
  }
}

resource "google_storage_bucket_iam_member" "landing_writer" {
  for_each = var.landing_writers
  bucket   = google_storage_bucket.landing.name
  role     = "roles/storage.objectUser"
  member   = each.value
}

resource "google_storage_bucket_iam_member" "landing_reader" {
  for_each = var.landing_readers
  bucket   = google_storage_bucket.landing.name
  role     = "roles/storage.objectViewer"
  member   = each.value
}

resource "google_bigquery_dataset" "this" {
  for_each                        = var.datasets
  project                         = var.project_id
  dataset_id                      = each.key
  location                        = var.location
  description                     = each.value.description
  max_time_travel_hours           = tostring(each.value.time_travel_hr)
  default_partition_expiration_ms = each.value.expire_days == null ? null : each.value.expire_days * 86400000
  delete_contents_on_destroy      = !var.protect
  labels                          = merge(var.labels, { layer = each.value.layer, pii = tostring(each.value.contains_pii) })
}

locals {
  grants = merge([for ds, d in var.datasets : merge(
    { for label, m in d.readers : "${ds}/${label}/read" => { ds = ds, role = "roles/bigquery.dataViewer", member = m } },
    { for label, m in d.writers : "${ds}/${label}/write" => { ds = ds, role = "roles/bigquery.dataEditor", member = m } },
  )]...)
}

resource "google_bigquery_dataset_iam_member" "this" {
  for_each   = local.grants
  project    = var.project_id
  dataset_id = google_bigquery_dataset.this[each.value.ds].dataset_id
  role       = each.value.role
  member     = each.value.member
}
