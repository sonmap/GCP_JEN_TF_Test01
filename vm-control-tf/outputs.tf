data "google_project" "this" {
  project_id = var.project_id

  depends_on = [google_project_service.this]
}

output "url" {
  description = "VM 제어 페이지 주소"
  value       = "https://${var.service_name}-${data.google_project.this.number}.${var.region}.run.app"
}

output "deployment_state" {
  description = "Infrastructure Manager 배포 상태. 정상이면 ACTIVE"
  value       = google_config_deployment.this.state
}
