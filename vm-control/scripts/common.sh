# 다른 스크립트가 source로 읽는 공통 설정
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

TFVARS="${TFVARS:-terraform.tfvars}"
[[ -f "$TFVARS" ]] || { echo "$TFVARS 이 없습니다. terraform.tfvars.example 을 복사해 값을 채우세요." >&2; exit 1; }

tfvar() { sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"([^\"]*)\".*/\1/p" "$TFVARS" | head -1; }

PROJECT_ID="$(tfvar project_id)"
REGION="$(tfvar region)";             REGION="${REGION:-asia-northeast3}"
SERVICE_NAME="$(tfvar service_name)"; SERVICE_NAME="${SERVICE_NAME:-vm-control}"
VM_ZONE="$(tfvar vm_zone)"
VM_NAME="$(tfvar vm_name)"
: "${PROJECT_ID:?project_id 값이 필요합니다}" "${VM_ZONE:?vm_zone 값이 필요합니다}" "${VM_NAME:?vm_name 값이 필요합니다}"

DEPLOYER="${SERVICE_NAME}-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
DEPLOYMENT="projects/${PROJECT_ID}/locations/${REGION}/deployments/${SERVICE_NAME}"
