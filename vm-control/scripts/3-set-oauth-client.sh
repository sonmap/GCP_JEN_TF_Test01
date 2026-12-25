#!/usr/bin/env bash
# 조직이 없는 프로젝트이거나 조직 밖 계정(예: gmail.com)으로 접속할 때만 필요하다.
# 콘솔에서 만든 웹 애플리케이션 OAuth 클라이언트를 이 서비스의 IAP에 연결한다.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

read -rp  "OAuth 클라이언트 ID: " CLIENT_ID
read -rsp "OAuth 클라이언트 보안 비밀번호: " CLIENT_SECRET; echo

umask 077
SETTINGS="$(mktemp)"
trap 'rm -f "$SETTINGS"' EXIT
cat > "$SETTINGS" <<YAML
access_settings:
  oauth_settings:
    client_id: "${CLIENT_ID}"
    client_secret: "${CLIENT_SECRET}"
YAML

gcloud iap settings set "$SETTINGS" --project="$PROJECT_ID" \
  --resource-type=cloud-run --region="$REGION" --service="$SERVICE_NAME" >/dev/null

echo "적용했습니다. OAuth 클라이언트에 다음 리디렉션 URI가 있어야 합니다:"
echo "https://iap.googleapis.com/v1/oauth/clientIds/${CLIENT_ID}:handleRedirect"
