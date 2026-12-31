mock_provider "google" {}

variables {
  project_id           = "demo-project"
  zone                 = "europe-west4-a"
  name                 = "ai-platform"
  network_id           = "n"
  subnet_id            = "s"
  pods_range           = "pods"
  services_range       = "services"
  node_service_account = "nodes@demo-project.iam.gserviceaccount.com"
}

run "private_and_without_gpu" {
  command = plan
  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes && google_container_cluster.this.control_plane_endpoints_config[0].ip_endpoints_config[0].enabled == false
    error_message = "Nodes and API server must have no public address."
  }
  assert {
    condition     = length(google_container_node_pool.gpu) == 0
    error_message = "A GPU node is a decision, not a default."
  }
}

run "gpu_pool_leaves_the_driver_to_us" {
  command = plan
  variables { gpu_pool = { machine_type = "g2-standard-8", accelerator = "nvidia-l4" } }
  assert {
    condition     = google_container_node_pool.gpu[0].node_config[0].labels["gke-no-default-nvidia-gpu-device-plugin"] == "true"
    error_message = "Two device plugins on one node fight each other."
  }
  assert {
    condition     = one(google_container_node_pool.gpu[0].node_config[0].taint).key == "nvidia.com/gpu"
    error_message = "Ordinary pods must not land on the GPU node."
  }
}
