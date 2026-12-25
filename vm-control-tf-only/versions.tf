terraform {
  required_version = ">= 1.5.7"

  # state는 기본적으로 이 폴더에 저장된다.
  # 여러 사람이 운영한다면 미리 만든 GCS 버킷을 지정하고 terraform init -migrate-state를 실행한다.
  # backend "gcs" {
  #   bucket = "YOUR_STATE_BUCKET"
  #   prefix = "vm-control-only"
  # }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.46"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 7.46"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}
