#!/usr/bin/env bash
# 배포한 리소스를 모두 삭제한다. 대상 VM은 Terraform이 만들지 않았으므로 지워지지 않는다.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
gcloud infra-manager deployments delete "$DEPLOYMENT"
