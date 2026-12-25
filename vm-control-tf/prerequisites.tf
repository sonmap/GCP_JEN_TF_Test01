# ---------------------------------------------------------------------------
# API, IAP 서비스 에이전트, Infrastructure Manager가 쓰는 배포용 서비스 계정
# ---------------------------------------------------------------------------
resource "google_project_service" "this" {
  for_each = toset([
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "config.googleapis.com",
    "iam.googleapis.com",
    "iap.googleapis.com",
    "run.googleapis.com",
    "storage.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

resource "google_project_service_identity" "iap" {
  provider = google-beta
  service  = "iap.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_service_account" "deployer" {
  account_id   = "${var.service_name}-deployer"
  display_name = "Infrastructure Manager: ${var.service_name}"

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "deployer" {
  for_each = toset([
    "roles/config.agent",
    "roles/iam.roleAdmin",
    "roles/iam.serviceAccountAdmin",
    "roles/iam.serviceAccountUser",
    "roles/iap.admin",
    "roles/run.admin",
    "roles/storage.admin",
  ])

  project = var.project_id
  role    = each.value
  member  = google_service_account.deployer.member
}

# Compute 권한은 프로젝트 전체가 아니라 대상 VM에만 준다.
resource "google_compute_instance_iam_member" "deployer" {
  zone          = var.vm_zone
  instance_name = var.vm_name
  role          = "roles/compute.instanceAdmin.v1"
  member        = google_service_account.deployer.member

  depends_on = [google_project_service.this]
}

# IAM 권한이 반영되기 전에 배포가 시작되지 않도록 기다린다.
resource "time_sleep" "iam_propagation" {
  create_duration = "90s"

  depends_on = [
    google_project_iam_member.deployer,
    google_compute_instance_iam_member.deployer,
    google_project_service_identity.iap,
  ]
}
