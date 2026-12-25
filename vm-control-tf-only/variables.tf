variable "project_id" {
  description = "Cloud Run과 대상 VM이 있는 프로젝트 ID"
  type        = string
}

variable "region" {
  description = "Cloud Run과 소스 버킷을 만들 리전"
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

variable "service_name" {
  description = "Cloud Run 서비스 이름. 서비스 계정과 버킷 이름에도 쓰인다."
  type        = string
  default     = "vm-control-only"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,20}[a-z0-9]$", var.service_name))
    error_message = "service_name은 소문자로 시작하는 6~22자의 소문자, 숫자, 하이픈이어야 합니다."
  }
}

variable "iap_members" {
  description = "페이지에 접속할 수 있는 주체. 예: user:a@example.com, group:ops@example.com"
  type        = set(string)

  validation {
    condition = length(var.iap_members) > 0 && alltrue([
      for m in var.iap_members : can(regex("^(user|group|domain):[^ ]+$", m))
    ])
    error_message = "iap_members에는 user:, group:, domain: 형식만 쓸 수 있습니다. allUsers와 allAuthenticatedUsers는 허용하지 않습니다."
  }
}

variable "container_image" {
  description = "앱을 실행할 Python 이미지. 앱은 표준 라이브러리만 쓰므로 별도 빌드가 필요 없다."
  type        = string
  default     = "docker.io/library/python:3.13-slim"
}

variable "oauth_client" {
  description = "조직 밖 계정(예: gmail.com)으로 접속하거나 프로젝트에 조직이 없을 때 IAP에 연결할 OAuth 클라이언트"
  type = object({
    id     = string
    secret = string
  })
  default   = null
  sensitive = true
}
