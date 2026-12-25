# 최초 1회, 프로젝트 소유자가 Cloud Shell에서 실행한다.
# Jenkins가 Terraform을 실행하는 데 필요한 API, state 버킷, 서비스 계정을 준비한다.
terraform {
  required_version = ">= 1.5.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.46"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 7.46"
    }
  }
}

provider "google" {
  project = var.project_id
}

provider "google-beta" {
  project = var.project_id
}

variable "project_id" {
  description = "Cloud Run과 대상 VM이 있는 프로젝트 ID"
  type        = string
}

variable "region" {
  description = "state 버킷을 둘 리전"
  type        = string
  default     = "asia-northeast3"
}

variable "vm_zone" {
  description = "대상 VM의 영역"
  type        = string
}

variable "vm_name" {
  description = "시작·종료할 VM 이름"
  type        = string
}

variable "jenkins_service_account" {
  description = "Jenkins가 이미 쓰는 서비스 계정 이메일. 비워 두면 새로 만든다."
  type        = string
  default     = null
}

locals {
  jenkins_email  = var.jenkins_service_account != null ? var.jenkins_service_account : google_service_account.jenkins[0].email
  jenkins_member = "serviceAccount:${local.jenkins_email}"
}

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

resource "google_project_service_identity" "iap" {
  provider = google-beta
  service  = "iap.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_storage_bucket" "tfstate" {
  # Jenkinsfile이 같은 규칙으로 이름을 만든다.
  name                        = "${var.project_id}-vm-control-jen-tfstate"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  depends_on = [google_project_service.this]
}

resource "google_service_account" "jenkins" {
  count = var.jenkins_service_account == null ? 1 : 0

  account_id   = "vm-control-jenkins"
  display_name = "Jenkins: vm-control"

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "jenkins" {
  for_each = toset([
    "roles/iam.roleAdmin",
    "roles/iam.serviceAccountAdmin",
    "roles/iam.serviceAccountUser",
    "roles/iap.admin",
    "roles/iap.settingsAdmin",
    "roles/run.admin",
    "roles/storage.admin", # state 버킷 접근도 포함
  ])

  project = var.project_id
  role    = each.value
  member  = local.jenkins_member
}

# Compute 권한은 프로젝트 전체가 아니라 대상 VM에만 준다.
resource "google_compute_instance_iam_member" "jenkins" {
  zone          = var.vm_zone
  instance_name = var.vm_name
  role          = "roles/compute.instanceAdmin.v1"
  member        = local.jenkins_member

  depends_on = [google_project_service.this]
}

output "jenkins_service_account" {
  description = "Jenkins VM에 연결하거나 키를 발급할 서비스 계정"
  value       = local.jenkins_email
}

output "state_bucket" {
  value = google_storage_bucket.tfstate.name
}
