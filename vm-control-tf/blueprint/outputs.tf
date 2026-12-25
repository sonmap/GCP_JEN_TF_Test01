output "url" {
  description = "VM 제어 페이지 주소"
  value       = google_cloud_run_v2_service.app.uri
}

output "app_service_account" {
  description = "VM을 제어하는 서비스 계정"
  value       = google_service_account.app.email
}
