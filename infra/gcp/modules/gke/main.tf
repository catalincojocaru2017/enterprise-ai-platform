resource "google_container_cluster" "this" {
  project             = var.project_id
  location            = var.zone
  name                = var.name
  network             = var.network_id
  subnetwork          = var.subnet_id
  networking_mode     = "VPC_NATIVE"
  datapath_provider   = "ADVANCED_DATAPATH" # enforces NetworkPolicy
  min_master_version  = var.kubernetes_version
  initial_node_count  = 0 # no default pool: every pool below is explicit
  deletion_protection = var.protect
  resource_labels     = var.labels

  release_channel { channel = "REGULAR" }
  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range
    services_secondary_range_name = var.services_range
  }
  private_cluster_config { enable_private_nodes = true }

  # The API server has no IP address to attack. kubectl uses a DNS name, and IAM decides who gets in.
  control_plane_endpoints_config {
    dns_endpoint_config { allow_external_traffic = true }
    ip_endpoints_config { enabled = false }
  }
  workload_identity_config { workload_pool = "${var.project_id}.svc.id.goog" }
  cost_management_config { enabled = true }
  logging_config { enable_components = ["SYSTEM_COMPONENTS"] }
  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
    managed_prometheus { enabled = false } # the platform brings its own Prometheus, the same one as on AKS and RKE2
  }
  maintenance_policy {
    recurring_window {
      start_time = "2026-01-03T02:00:00Z"
      end_time   = "2026-01-03T08:00:00Z"
      recurrence = "FREQ=WEEKLY;BYDAY=SA,SU"
    }
  }
}

resource "google_container_node_pool" "system" {
  project  = var.project_id
  location = var.zone
  cluster  = google_container_cluster.this.name
  name     = "system"
  autoscaling {
    min_node_count = var.system_nodes.min
    max_node_count = var.system_nodes.max
  }
  management {
    auto_repair  = true
    auto_upgrade = true
  }
  node_config {
    machine_type    = var.system_nodes.machine_type
    disk_size_gb    = 100
    service_account = var.node_service_account
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"] # IAM on the account is the real limit
    workload_metadata_config { mode = "GKE_METADATA" }
    shielded_instance_config { enable_secure_boot = true }
  }
}

resource "google_container_node_pool" "gpu" {
  count      = var.gpu_pool == null ? 0 : 1
  project    = var.project_id
  location   = var.zone
  cluster    = google_container_cluster.this.name
  name       = "gpu"
  node_count = var.gpu_pool.nodes
  management {
    auto_repair  = true
    auto_upgrade = true
  }
  upgrade_settings {
    max_surge       = 0 # there is rarely quota for a second GPU
    max_unavailable = 1
  }
  node_config {
    machine_type    = var.gpu_pool.machine_type
    disk_size_gb    = 200 # vLLM images and model weights
    disk_type       = "pd-ssd"
    spot            = var.gpu_pool.spot
    service_account = var.node_service_account
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    labels = {
      "ai-platform/pool" = "gpu"
      # The NVIDIA GPU Operator brings its own device plugin, as on every other cluster.
      "gke-no-default-nvidia-gpu-device-plugin" = "true"
    }
    guest_accelerator {
      type  = var.gpu_pool.accelerator
      count = var.gpu_pool.count
      gpu_driver_installation_config { gpu_driver_version = "INSTALLATION_DISABLED" }
    }
    taint {
      key    = "nvidia.com/gpu"
      value  = "present"
      effect = "NO_SCHEDULE"
    }
    workload_metadata_config { mode = "GKE_METADATA" }
  }
}
