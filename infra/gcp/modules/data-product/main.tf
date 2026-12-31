locals {
  dataset = "dp_${replace(var.contract.id, "-", "_")}"
  tables  = { for t in var.contract.tables : t.name => t }

  # Contract lines become Knowledge Catalog quality rules, so the promise and the check cannot drift apart.
  rules = { for t in var.contract.tables : t.name => concat(
    [for c in t.columns : { kind = "not_null", column = c.name, dimension = "COMPLETENESS" } if c.required],
    [for c in t.columns : { kind = "unique", column = c.name, dimension = "UNIQUENESS" } if c.unique],
    [for c in t.columns : { kind = "values", column = c.name, dimension = "VALIDITY", values = c.values } if c.values != null],
    [for c in t.columns : { kind = "range", column = c.name, dimension = "VALIDITY", min = c.min, max = c.max } if c.min != null || c.max != null],
    t.fresh_by == null ? [] : [{ kind = "fresh", column = t.fresh_by, dimension = "FRESHNESS" }],
  ) }
  consumers = { for a in var.contract.access : a.id => merge(a, { member = var.consumers[a.id] }) if contains(keys(var.consumers), a.id) }
}

resource "google_bigquery_dataset" "this" {
  project                    = var.project_id
  dataset_id                 = local.dataset
  location                   = var.location
  friendly_name              = var.contract.name
  description                = var.contract.description
  delete_contents_on_destroy = !var.protect
  labels = {
    layer   = "product"
    domain  = var.contract.domain
    product = var.contract.id
    version = replace(var.contract.version, ".", "-")
  }
}

resource "google_bigquery_dataset_iam_member" "producer" {
  project    = var.project_id
  dataset_id = google_bigquery_dataset.this.dataset_id
  role       = "roles/bigquery.dataEditor"
  member     = var.producer_member
}

resource "google_dataplex_datascan" "quality" {
  for_each     = var.published ? local.tables : {}
  project      = var.project_id
  location     = var.location
  data_scan_id = "${var.contract.id}-${replace(each.key, "_", "-")}"
  display_name = "${var.contract.name}: ${each.key}"
  data {
    resource = "//bigquery.googleapis.com/projects/${var.project_id}/datasets/${google_bigquery_dataset.this.dataset_id}/tables/${each.key}"
  }
  execution_spec {
    trigger {
      on_demand {} # Airflow starts it right after the load, not a clock that may run too early
    }
  }
  data_quality_spec {
    catalog_publishing_enabled = true
    dynamic "rules" {
      for_each = local.rules[each.key]
      content {
        name      = replace("${rules.value.kind}-${rules.value.column}", "_", "-")
        column    = rules.value.kind == "fresh" ? null : rules.value.column
        dimension = rules.value.dimension
        threshold = contains(["values", "range"], rules.value.kind) ? 0.99 : null
        dynamic "non_null_expectation" {
          for_each = rules.value.kind == "not_null" ? [1] : []
          content {}
        }
        dynamic "uniqueness_expectation" {
          for_each = rules.value.kind == "unique" ? [1] : []
          content {}
        }
        dynamic "set_expectation" {
          for_each = rules.value.kind == "values" ? [1] : []
          content { values = rules.value.values }
        }
        dynamic "range_expectation" {
          for_each = rules.value.kind == "range" ? [1] : []
          content {
            min_value = rules.value.min == null ? null : tostring(rules.value.min)
            max_value = rules.value.max == null ? null : tostring(rules.value.max)
          }
        }
        dynamic "table_condition_expectation" {
          for_each = rules.value.kind == "fresh" ? [1] : []
          content {
            sql_expression = "MAX(${rules.value.column}) > TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL ${var.contract.refresh.max_age_hours} HOUR)"
          }
        }
      }
    }
  }
}

resource "google_dataplex_data_product" "this" {
  count           = var.published ? 1 : 0
  project         = var.project_id
  location        = var.location
  data_product_id = var.contract.id
  display_name    = var.contract.name
  description     = var.contract.description
  owner_emails    = [var.contract.owner_email]
  labels          = { domain = var.contract.domain }
  access_approval_config { approver_emails = [var.contract.owner_email] }

  dynamic "access_groups" {
    for_each = local.consumers
    content {
      id           = access_groups.key
      group_id     = access_groups.key
      display_name = access_groups.value.name
      principal {
        google_group    = startswith(access_groups.value.member, "group:") ? trimprefix(access_groups.value.member, "group:") : null
        service_account = startswith(access_groups.value.member, "serviceAccount:") ? trimprefix(access_groups.value.member, "serviceAccount:") : null
      }
    }
  }
}

# The asset connects the product to its dataset and gives each access group its role there.
resource "google_dataplex_data_product_data_asset" "dataset" {
  count           = var.published ? 1 : 0
  project         = var.project_id
  location        = var.location
  data_product_id = google_dataplex_data_product.this[0].data_product_id
  data_asset_id   = "dataset"
  resource        = "//bigquery.googleapis.com/projects/${var.project_id}/datasets/${google_bigquery_dataset.this.dataset_id}"
  dynamic "access_group_configs" {
    for_each = local.consumers
    content {
      access_group = access_group_configs.key
      iam_roles    = [access_group_configs.value.role]
    }
  }
}
