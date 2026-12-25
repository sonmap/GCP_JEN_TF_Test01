# VM 시작·종료 웹페이지

지정한 Compute Engine VM 한 대를 웹 브라우저에서 시작하고 종료하는 Cloud Run 페이지입니다. Terraform 소스를 Infrastructure Manager로 배포합니다.

```
브라우저 ──> IAP (Google 로그인, 허용 목록 확인) ──> Cloud Run ──> Compute Engine API ──> VM
```

| 경로 | 내용 |
|---|---|
| `terraform/` | Infrastructure Manager가 실행하는 Terraform 루트 모듈 |
| `terraform/app/` | 웹앱 (Python 표준 라이브러리만 사용) |
| `scripts/` | 준비, 배포, OAuth 설정, 삭제 |
| `tests/` | 앱 테스트 |

## 접근 제어

- 로그인은 IAP가 처리하며, `iap_members`에 적은 계정만 들어올 수 있습니다. `allUsers`는 변수 검증에서 막습니다.
- Cloud Run을 직접 호출할 수 있는 주체는 IAP 서비스 에이전트뿐입니다.
- 앱 서비스 계정은 대상 VM 한 대에 대해 `compute.instances.get`, `start`, `stop` 권한만 가집니다.
- 누가 시작·종료했는지는 Cloud Run 로그에 `VM start requested`, `VM stop requested`로 남습니다.

## 배포 (Cloud Shell)

프로젝트 소유자 또는 그에 준하는 권한이 필요합니다.

```bash
cp terraform.tfvars.example terraform.tfvars   # 값을 채운다. git에는 올라가지 않는다.
./scripts/1-bootstrap.sh                       # 최초 1회
./scripts/2-deploy.sh                          # 배포와 갱신
```

### 외부 계정으로 접속하는 경우

프로젝트에 조직이 없거나, 조직 밖 계정(예: `gmail.com`)으로 접속한다면 IAP에 직접 만든 OAuth 클라이언트가 필요합니다. 이 부분은 콘솔에서만 만들 수 있습니다.

1. 콘솔의 **Google 인증 플랫폼**에서 앱을 등록하고 대상을 **외부**로 정합니다. 게시 상태가 테스트이면 접속할 계정을 테스트 사용자로 추가합니다.
2. **클라이언트**에서 유형이 **웹 애플리케이션**인 OAuth 클라이언트를 만듭니다.
3. 승인된 리디렉션 URI에 `https://iap.googleapis.com/v1/oauth/clientIds/CLIENT_ID:handleRedirect`를 추가합니다. `CLIENT_ID`는 만들어진 클라이언트 ID로 바꿉니다.
4. `./scripts/3-set-oauth-client.sh`를 실행합니다. 보안 비밀번호는 Terraform state에 남지 않습니다.

### Git 저장소에서 바로 배포

`2-deploy.sh`는 내려받은 소스를 올립니다. Infrastructure Manager가 Git을 직접 읽게 하려면 `--local-source` 대신 다음 옵션을 씁니다.

```bash
--git-source-repo=https://github.com/OWNER/REPO \
--git-source-directory=vm-control/terraform \
--git-source-ref=main
```

## 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 배포 실패 | `gcloud infra-manager deployments describe`의 `errorLogs`와 `tfErrors` |
| `iap_members` 추가가 거부됨 | 조직 정책 `constraints/iam.allowedPolicyMemberDomains` |
| 이미지를 가져오지 못함 | Docker Hub가 막힌 환경이면 `container_image`를 Artifact Registry 이미지로 변경 |
| 로그인 후 OAuth 오류 | 위의 외부 계정 절차 |
| 시작·종료 시 Google API 오류 | Cloud Run 로그의 `Google API error` 항목 |

## 삭제

```bash
./scripts/destroy.sh
```

대상 VM은 지워지지 않습니다. `1-bootstrap.sh`가 만든 배포용 서비스 계정과 활성화한 API도 남습니다.
