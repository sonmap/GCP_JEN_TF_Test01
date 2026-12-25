#!/usr/bin/env bash
# 최초 1회: API 활성화, IAP 서비스 에이전트와 Infrastructure Manager용 서비스 계정 준비
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

gcloud services enable \
  config.googleapis.com cloudbuild.googleapis.com cloudresourcemanager.googleapis.com \
  compute.googleapis.com iam.googleapis.com iap.googleapis.com run.googleapis.com \
  storage.googleapis.com --project="$PROJECT_ID"

gcloud beta services identity create --service=iap.googleapis.com --project="$PROJECT_ID"

if ! gcloud iam service-accounts describe "$DEPLOYER" --project="$PROJECT_ID" >/dev/null 2>&1; then
  gcloud iam service-accounts create "${DEPLOYER%%@*}" \
    --display-name="Infrastructure Manager: ${SERVICE_NAME}" --project="$PROJECT_ID"
  sleep 15 # 새 서비스 계정이 IAM에 반영될 때까지 대기
fi

for role in \
  roles/config.agent \
  roles/run.admin \
  roles/iap.admin \
  roles/storage.admin \
  roles/iam.roleAdmin \
  roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountUser; do
  gcloud projects add-iam-policy-binding "$PROJECT_ID" \
    --member="serviceAccount:${DEPLOYER}" --role="$role" --condition=None --quiet >/dev/null
  echo "부여: $role"
done

# Compute 권한은 프로젝트 전체가 아니라 대상 VM에만 준다.
gcloud compute instances add-iam-policy-binding "$VM_NAME" \
  --zone="$VM_ZONE" --project="$PROJECT_ID" \
  --member="serviceAccount:${DEPLOYER}" --role=roles/compute.instanceAdmin.v1 >/dev/null
echo "부여: roles/compute.instanceAdmin.v1 (${VM_NAME})"
