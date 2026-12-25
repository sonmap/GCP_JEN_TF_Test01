# ---------------------------------------------------------------------------
# blueprint/ 폴더를 압축해 올리고 Infrastructure Manager로 배포
# ---------------------------------------------------------------------------
data "archive_file" "blueprint" {
  type             = "zip"
  source_dir       = "${path.module}/blueprint"
  output_path      = "${path.module}/.build/blueprint.zip"
  output_file_mode = "0644"
  excludes         = [".terraform/**", ".terraform.lock.hcl"]
}

resource "google_storage_bucket" "blueprint" {
  name                        = "${var.project_id}-${var.service_name}-im"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  depends_on = [google_project_service.this]
}

# 소스가 바뀌면 객체 이름이 바뀌고, 그에 따라 배포가 갱신된다.
resource "google_storage_bucket_object" "blueprint" {
  bucket = google_storage_bucket.blueprint.name
  name   = "blueprint-${data.archive_file.blueprint.output_sha256}.zip"
  source = data.archive_file.blueprint.output_path

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_config_deployment" "this" {
  name                  = var.service_name
  location              = var.region
  service_account       = google_service_account.deployer.id
  tf_version_constraint = "=1.5.7"
  force_destroy         = true # 배포를 지울 때 그 안의 리소스도 함께 삭제

  terraform_blueprint {
    gcs_source = "gs://${google_storage_bucket.blueprint.name}/${google_storage_bucket_object.blueprint.name}"

    dynamic "input_values" {
      for_each = {
        project_id   = var.project_id
        region       = var.region
        vm_zone      = var.vm_zone
        vm_name      = var.vm_name
        service_name = var.service_name
        iap_members  = sort(var.iap_members)
      }
      content {
        variable_name = input_values.key
        input_value   = jsonencode(input_values.value) # provider가 JSON 값을 요구한다
      }
    }
  }

  depends_on = [time_sleep.iam_propagation]
}

check "deployment_active" {
  assert {
    condition     = google_config_deployment.this.state == "ACTIVE"
    error_message = "Infrastructure Manager 배포 상태가 ${google_config_deployment.this.state}입니다. README의 문제 해결을 확인하세요."
  }
}

# ---------------------------------------------------------------------------
# 조직 밖 계정용 OAuth 클라이언트 (oauth_client를 지정했을 때만)
# ---------------------------------------------------------------------------
resource "google_iap_settings" "oauth" {
  count = nonsensitive(var.oauth_client != null) ? 1 : 0

  name = "projects/${var.project_id}/iap_web/cloud_run-${var.region}/services/${var.service_name}"

  access_settings {
    oauth_settings {
      client_id     = var.oauth_client.id
      client_secret = var.oauth_client.secret
    }
  }

  depends_on = [google_config_deployment.this]
}
