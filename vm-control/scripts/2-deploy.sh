#!/usr/bin/env bash
# Infrastructure Manager로 Terraform 배포. 소스나 값을 바꾼 뒤 다시 실행하면 갱신된다.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

gcloud infra-manager deployments apply "$DEPLOYMENT" \
  --service-account="projects/${PROJECT_ID}/serviceAccounts/${DEPLOYER}" \
  --local-source=terraform \
  --inputs-file="$TFVARS" \
  --tf-version-constraint="=1.5.7"

echo "페이지 주소:"
gcloud run services describe "$SERVICE_NAME" \
  --region="$REGION" --project="$PROJECT_ID" --format='value(status.url)'
