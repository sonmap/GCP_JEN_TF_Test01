terraform {
  required_version = ">= 1.5.7"

  # 버킷 이름은 Jenkinsfile이 init 때 -backend-config로 넘긴다.
  backend "gcs" {
    prefix = "vm-control"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.46"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
