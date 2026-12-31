output "network_id" { value = google_compute_network.this.id }
output "network_name" { value = google_compute_network.this.name }
output "subnets" { value = { for k, s in google_compute_subnetwork.this : k => s.id } }
output "network_attachments" { value = { for k, a in google_compute_network_attachment.this : k => a.id } }
