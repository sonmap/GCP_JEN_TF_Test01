# VM 시작·종료 웹페이지 (Terraform 단독)

Infrastructure Manager, Jenkins, 셸 스크립트 없이 `terraform` 명령만으로 배포합니다. 폴더 하나가 전체 구성입니다.

```
terraform apply (Cloud Shell 또는 PC) ──> API, Cloud Run, IAP, 앱 서비스 계정, VM 권한, 앱 소스 버킷
```

| 파일 | 내용 |
|---|---|
| `apis.tf` | API 활성화, IAP 서비스 에이전트 |
| `main.tf` | 앱 서비스 계정과 VM 권한, 소스 버킷, Cloud Run, IAP |
| `app/` | 웹앱 (Python 표준 라이브러리만 사용) |

실행하는 사람의 Google 계정 권한으로 바로 적용하므로 배포용 서비스 계정을 만들지 않습니다.

## 배포

프로젝트 소유자 또는 그에 준하는 권한이 필요합니다. Cloud Shell이 아니면 먼저 `gcloud auth application-default login`을 실행합니다.

```bash
cp terraform.tfvars.example terraform.tfvars   # 값을 채운다. git에는 올라가지 않는다.
terraform init
terraform plan
terraform apply                                # 끝나면 페이지 주소(url)가 출력된다.
```

소스나 값을 바꾼 뒤에도 `terraform apply`를 다시 실행하면 됩니다. 삭제는 `terraform destroy`이며 대상 VM과 활성화한 API는 남습니다.

## State 관리

state는 기본적으로 이 폴더의 `terraform.tfstate`에 저장됩니다. 이 파일을 잃으면 Terraform으로 갱신하거나 삭제할 수 없으므로 보관해야 합니다. 여러 사람이 운영한다면 `versions.tf`의 `backend "gcs"` 주석을 풀어 GCS 버킷에 저장하세요. `oauth_client`를 쓰면 비밀번호가 state에 평문으로 들어갑니다.

## 외부 계정으로 접속하는 경우

프로젝트에 조직이 없거나 조직 밖 계정(예: `gmail.com`)으로 접속한다면 콘솔에서 OAuth 클라이언트를 만들어야 합니다.

1. 콘솔의 **Google 인증 플랫폼**에서 앱을 등록하고 대상을 **외부**로 정합니다. 게시 상태가 테스트이면 접속할 계정을 테스트 사용자로 추가합니다.
2. **클라이언트**에서 유형이 **웹 애플리케이션**인 OAuth 클라이언트를 만듭니다.
3. 승인된 리디렉션 URI에 `https://iap.googleapis.com/v1/oauth/clientIds/CLIENT_ID:handleRedirect`를 추가합니다. `CLIENT_ID`는 만들어진 클라이언트 ID로 바꿉니다.
4. `terraform.tfvars`의 `oauth_client`에 값을 넣고 `terraform apply`를 실행합니다.

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| `could not find default credentials` | `gcloud auth application-default login` |
| 첫 apply에서 권한 또는 API 오류 | 반영이 늦은 경우가 있으므로 1~2분 뒤 `terraform apply` 재실행 |
| `iap_members` 추가가 거부됨 | 조직 정책 `constraints/iam.allowedPolicyMemberDomains` |
| 이미지를 가져오지 못함 | Docker Hub가 막힌 환경이면 tfvars에 `container_image` 지정 |
