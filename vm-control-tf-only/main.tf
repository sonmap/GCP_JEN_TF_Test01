data "google_project" "this" {
  project_id = var.project_id

  depends_on = [time_sleep.api_enabled]
}

locals {
  app_files = {
    "main.py"    = "text/x-python"
    "index.html" = "text/html; charset=utf-8"
  }

  # 소스가 바뀌면 경로가 바뀌고, 그에 따라 새 리비전이 배포된다.
  app_version = substr(sha256(join("", [
    for f in sort(keys(local.app_files)) : filesha256("${path.module}/app/${f}")
  ])), 0, 12)

  iap_service_agent = "service-${data.google_project.this.number}@gcp-sa-iap.iam.gserviceaccount.com"
}

# ---------------------------------------------------------------------------
# 앱 서비스 계정: 대상 VM 한 대의 조회·시작·종료만 가능
# ---------------------------------------------------------------------------
resource "google_service_account" "app" {
  account_id   = "${var.service_name}-app"
  display_name = "VM start/stop web page"

  depends_on = [time_sleep.api_enabled]
}

resource "google_project_iam_custom_role" "vm_power" {
  role_id     = "${replace(var.service_name, "-", "_")}_vm_power"
  title       = "VM power control"
  description = "VM 조회, 시작, 종료"
  permissions = [
    "compute.instances.get",
    "compute.instances.start",
    "compute.instances.stop",
  ]

  depends_on = [time_sleep.api_enabled]
}

resource "google_compute_instance_iam_member" "app" {
  zone          = var.vm_zone
  instance_name = var.vm_name
  role          = google_project_iam_custom_role.vm_power.name
  member        = google_service_account.app.member
}

# ---------------------------------------------------------------------------
# 앱 소스: 버킷에 올리고 Cloud Run에 읽기 전용으로 마운트
# ---------------------------------------------------------------------------
resource "google_storage_bucket" "source" {
  name                        = "${var.project_id}-${var.service_name}-src"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  depends_on = [time_sleep.api_enabled]
}

resource "google_storage_bucket_object" "source" {
  for_each = local.app_files

  bucket       = google_storage_bucket.source.name
  name         = "${local.app_version}/${each.key}"
  source       = "${path.module}/app/${each.key}"
  content_type = each.value

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_storage_bucket_iam_member" "source_reader" {
  bucket = google_storage_bucket.source.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.app.member
}

# 버킷 읽기 권한이 반영된 뒤에 Cloud Run이 시작되도록 기다린다.
resource "time_sleep" "source_reader" {
  create_duration = "60s"

  depends_on = [google_storage_bucket_iam_member.source_reader]
}

# ---------------------------------------------------------------------------
# Cloud Run + IAP
# ---------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "app" {
  name                = var.service_name
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  iap_enabled         = true
  deletion_protection = false

  template {
    service_account       = google_service_account.app.email
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2"
    timeout               = "60s"

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image   = var.container_image
      command = ["python3"]
      args    = ["-I", "-u", "/srv/app/${local.app_version}/main.py"]

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env {
        name  = "PROJECT_ID"
        value = var.project_id
      }
      env {
        name  = "VM_ZONE"
        value = var.vm_zone
      }
      env {
        name  = "VM_NAME"
        value = var.vm_name
      }

      volume_mounts {
        name       = "source"
        mount_path = "/srv/app"
      }
    }

    volumes {
      name = "source"
      gcs {
        bucket    = google_storage_bucket.source.name
        read_only = true
      }
    }
  }

  depends_on = [
    google_storage_bucket_object.source,
    time_sleep.source_reader,
  ]
}

# Cloud Run을 직접 호출할 수 있는 주체는 IAP 서비스 에이전트뿐이다.
resource "google_cloud_run_v2_service_iam_binding" "invoker" {
  name     = google_cloud_run_v2_service.app.name
  location = google_cloud_run_v2_service.app.location
  role     = "roles/run.invoker"
  members  = ["serviceAccount:${local.iap_service_agent}"]

  depends_on = [google_project_service_identity.iap]
}

resource "google_iap_web_cloud_run_service_iam_member" "user" {
  for_each = var.iap_members

  location               = google_cloud_run_v2_service.app.location
  cloud_run_service_name = google_cloud_run_v2_service.app.name
  role                   = "roles/iap.httpsResourceAccessor"
  member                 = each.value
}

# 조직 밖 계정용 OAuth 클라이언트 (oauth_client를 지정했을 때만)
resource "google_iap_settings" "oauth" {
  count = nonsensitive(var.oauth_client != null) ? 1 : 0

  name = "projects/${var.project_id}/iap_web/cloud_run-${var.region}/services/${google_cloud_run_v2_service.app.name}"

  access_settings {
    oauth_settings {
      client_id     = var.oauth_client.id
      client_secret = var.oauth_client.secret
    }
  }
}
