resource "google_project_service" "this" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "iam.googleapis.com",
    "iap.googleapis.com",
    "run.googleapis.com",
    "storage.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

# 방금 켠 API가 요청을 받을 수 있을 때까지 기다린다.
resource "time_sleep" "api_enabled" {
  create_duration = "60s"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "iap" {
  provider = google-beta
  service  = "iap.googleapis.com"

  depends_on = [time_sleep.api_enabled]
}
