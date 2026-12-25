# VM 시작·종료 웹페이지 (Jenkins 배포)

`vm-control-tf`와 같은 페이지를 Jenkins 파이프라인으로 배포합니다. Infrastructure Manager 대신 **Jenkins가 Terraform을 직접 실행**하므로, 승인 전에 Cloud Run, IAP, IAM의 변경 내용을 plan에서 모두 확인할 수 있습니다.

```
GitHub ──> Jenkins: Init ─> Plan ─> 승인 ─> Apply ──> Cloud Run, IAP, 앱 서비스 계정, VM 권한
                     └─ state: GCS 버킷
```

| 경로 | 내용 |
|---|---|
| `Jenkinsfile` | 파이프라인 |
| `terraform/` | Jenkins가 적용하는 Terraform |
| `bootstrap/` | 최초 1회 준비용 Terraform (API, state 버킷, Jenkins 권한) |

## 전제

- 이미 운영 중인 Jenkins가 있고, Linux 에이전트에 `git`과 `terraform` 1.5.7 이상이 설치되어 있어야 합니다.
- 플러그인: Pipeline, Git, Credentials Binding, Pipeline: Input Step, Plain Credentials
- 에이전트가 `registry.terraform.io`, `releases.hashicorp.com`, `*.googleapis.com`에 접속할 수 있어야 합니다.
- Jenkins를 대상 VM에서 운영하면 안 됩니다. VM을 종료할 때 Jenkins도 함께 꺼집니다.

## 1. 준비 (최초 1회, Cloud Shell)

프로젝트 소유자 권한으로 실행합니다.

```bash
cd bootstrap
terraform init
terraform apply -var project_id=PROJECT_ID -var vm_zone=ZONE -var vm_name=VM_NAME
```

Jenkins가 이미 쓰는 서비스 계정이 있으면 `-var jenkins_service_account=EMAIL`을 추가합니다. 출력된 `jenkins_service_account`를 다음 단계에서 씁니다.

## 2. Jenkins에 GCP 인증 연결

**Jenkins가 Compute Engine VM인 경우 (권장, 키 불필요)**
에이전트 VM에 1단계의 서비스 계정을 연결하고 액세스 범위를 `cloud-platform`으로 정합니다. 이미 있는 VM은 잠시 중지해야 바꿀 수 있습니다.

```bash
gcloud compute instances set-service-account JENKINS_VM --zone=ZONE \
  --service-account=SERVICE_ACCOUNT_EMAIL --scopes=cloud-platform
```

**Jenkins가 GCP 밖에 있는 경우**
서비스 계정 키(JSON)를 발급해 Jenkins에 **Secret file** 자격증명으로 등록합니다. 빌드할 때 그 ID를 `GCP_KEY_CREDENTIAL`에 넣습니다.

## 3. 설정값 등록

`terraform.tfvars.example`을 복사해 값을 채운 뒤, Jenkins에 **Secret file** 자격증명으로 등록합니다. ID는 `vm-control-tfvars`여야 합니다. 저장소가 공개 상태여도 프로젝트 정보가 드러나지 않습니다.

## 4. 파이프라인 작업 생성

1. **새 항목 > Pipeline**
2. Definition: **Pipeline script from SCM**, SCM: **Git**
3. Repository URL: 이 저장소, Branch: `*/main`
4. Script Path: `vm-control-tf-jen/Jenkinsfile`

## 5. 실행

| `ACTION` | 동작 |
|---|---|
| `plan` (기본값) | 변경 내용만 출력 |
| `apply` | plan을 보여주고 승인을 받은 뒤 그대로 적용, 끝나면 페이지 주소 출력 |
| `destroy` | 삭제 계획을 보여주고 승인을 받은 뒤 삭제 (대상 VM은 유지) |

승인은 30분 안에 해야 하며, 시간이 지나면 빌드가 중단됩니다. 파라미터는 첫 빌드가 끝난 뒤부터 화면에 나타나므로, 첫 빌드는 `plan`으로 실행됩니다.

## 외부 계정으로 접속하는 경우

프로젝트에 조직이 없거나 조직 밖 계정(예: `gmail.com`)으로 접속한다면 콘솔에서 OAuth 클라이언트를 만들어야 합니다.

1. 콘솔의 **Google 인증 플랫폼**에서 앱을 등록하고 대상을 **외부**로 정합니다. 게시 상태가 테스트이면 접속할 계정을 테스트 사용자로 추가합니다.
2. **클라이언트**에서 유형이 **웹 애플리케이션**인 OAuth 클라이언트를 만듭니다.
3. 승인된 리디렉션 URI에 `https://iap.googleapis.com/v1/oauth/clientIds/CLIENT_ID:handleRedirect`를 추가합니다. `CLIENT_ID`는 만들어진 클라이언트 ID로 바꿉니다.
4. `vm-control-tfvars`에 `oauth_client` 값을 넣고 `apply`를 실행합니다. 비밀번호는 state 버킷에 평문으로 저장되므로 버킷 접근을 제한하세요.

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| `terraform: not found` | 에이전트에 Terraform이 설치되어 있고 Jenkins 사용자의 `PATH`에 있는지 |
| `could not find default credentials` 또는 403 | 2단계의 서비스 계정 연결, 액세스 범위, 1단계의 권한 |
| `Error acquiring the state lock` | 다른 빌드가 실행 중인지 확인. 중단된 빌드의 잠금이면 `terraform force-unlock` |
| `iap_members` 추가가 거부됨 | 조직 정책 `constraints/iam.allowedPolicyMemberDomains` |
| 이미지를 가져오지 못함 | Docker Hub가 막힌 환경이면 tfvars에 `container_image` 지정 |
