# VM 시작·종료 웹페이지 (순수 Terraform)

`vm-control`과 같은 페이지를 셸 스크립트 없이 Terraform만으로 배포합니다. `terraform apply` 한 번이 준비 작업과 Infrastructure Manager 배포를 모두 처리합니다.

```
terraform apply (Cloud Shell)
  ├─ prerequisites.tf : API, IAP 서비스 에이전트, 배포용 서비스 계정과 권한
  └─ main.tf          : blueprint/ 업로드 ──> Infrastructure Manager 배포
                                               └─ blueprint/ : Cloud Run, IAP, 앱 서비스 계정, VM 권한
```

| `vm-control`의 스크립트 | 여기서 대신하는 리소스 |
|---|---|
| `1-bootstrap.sh` | `google_project_service`, `google_project_service_identity`, `google_service_account`, `google_project_iam_member`, `google_compute_instance_iam_member` |
| `2-deploy.sh` | `google_config_deployment` |
| `3-set-oauth-client.sh` | `google_iap_settings` |
| `destroy.sh` | `terraform destroy` |

## 배포

프로젝트 소유자 또는 그에 준하는 권한으로 Cloud Shell에서 실행합니다.

```bash
cp terraform.tfvars.example terraform.tfvars   # 값을 채운다. git에는 올라가지 않는다.
terraform init
terraform apply
```

소스나 값을 바꾼 뒤에도 `terraform apply`만 다시 실행하면 됩니다. 삭제는 `terraform destroy`이며 대상 VM과 활성화한 API는 남습니다.

### 외부 계정으로 접속하는 경우

프로젝트에 조직이 없거나 조직 밖 계정(예: `gmail.com`)으로 접속한다면 OAuth 클라이언트가 필요합니다. **이 클라이언트를 만드는 일만은 Terraform으로 할 수 없어** 콘솔에서 한 번 만들어야 합니다.

1. 콘솔의 **Google 인증 플랫폼**에서 앱을 등록하고 대상을 **외부**로 정합니다. 게시 상태가 테스트이면 접속할 계정을 테스트 사용자로 추가합니다.
2. **클라이언트**에서 유형이 **웹 애플리케이션**인 OAuth 클라이언트를 만듭니다.
3. 승인된 리디렉션 URI에 `https://iap.googleapis.com/v1/oauth/clientIds/CLIENT_ID:handleRedirect`를 추가합니다. `CLIENT_ID`는 만들어진 클라이언트 ID로 바꿉니다.
4. `terraform.tfvars`의 `oauth_client`에 값을 넣고 `terraform apply`를 실행합니다.

## State 관리

이 폴더의 state는 기본적으로 실행한 곳(로컬)에 저장되고, `oauth_client`를 쓰면 보안 비밀번호도 평문으로 들어갑니다. 여러 사람이 운영한다면 접근을 제한한 GCS 버킷을 backend로 지정하세요. `blueprint/`의 state는 Infrastructure Manager가 따로 관리하며 여기에는 비밀번호가 들어가지 않습니다.

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| `deployment_active` 경고 또는 배포 오류 | `gcloud infra-manager deployments describe SERVICE_NAME --location=REGION`의 `errorLogs`, `tfErrors`. 원인을 고친 뒤 `terraform apply -replace=google_config_deployment.this` |
| 배포가 이미 있다는 409 오류 | `terraform import google_config_deployment.this projects/PROJECT_ID/locations/REGION/deployments/SERVICE_NAME` 후 다시 적용 |
| `iap_members` 추가가 거부됨 | 조직 정책 `constraints/iam.allowedPolicyMemberDomains` |
| 이미지를 가져오지 못함 | Docker Hub가 막힌 환경이면 `blueprint/variables.tf`의 `container_image` 기본값 변경 |
| 로그인 후 OAuth 오류 | 위의 외부 계정 절차 |
