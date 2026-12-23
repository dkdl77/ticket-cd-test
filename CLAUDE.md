# 이 저장소에서 Claude가 지킬 것

이 저장소는 Argo CD와 Flux를 테스트용 EKS 2개에서 비교하는 곳이다. 절차는 TEST.md에 있다. 시작하기 전에 TEST.md를 끝까지 읽는다.

## 범위
- 이 폴더(`ticket-cd-test`) 안에서만 작업한다. 옆 폴더 `ticket-infra`, `Ticket`은 팀 저장소이므로 열거나 고치지 않는다.
- 시작할 때 `git remote -v`가 `dkdl77/ticket-cd-test`인지, 브랜치가 `main`인지 확인한다. 다르면 멈춘다.
- `kubectl`, `flux`, `helm`에는 항상 `cd-argocd` 또는 `cd-flux` context를 붙인다.
- 만들고 지우는 AWS 자원은 `infra` 폴더의 Terraform으로만 다룬다.

## 명령
- PowerShell(`pwsh`)로 실행한다. TEST.md의 명령만 쓴다. 안 되면 추측해서 바꾸지 말고 오류를 그대로 보여 주고 멈춘다.
- `terraform`과 `copy-images.ps1`을 실행할 때는 같은 명령 안에서 먼저 `. .\scripts\env.ps1`을 실행한다. 명령마다 터미널이 새로 열리면 로그인 정보가 남지 않기 때문이다.
- 만들 때: `terraform plan -out=tfplan` 결과를 요약해 보여 주고, 사용자가 승인하면 `terraform apply tfplan`을 실행한다. 바꾸거나 지우는 항목이 있으면 멈춘다.
- 지울 때: `terraform plan -destroy -out=tfplan` 결과를 보여 주고, 사용자가 승인하면 `terraform apply tfplan`을 실행한다. 지울 대상은 이 저장소가 만든 `hky-cdtest` 자원뿐이어야 한다.

## 사용자가 직접 할 일 (여기서 멈추고 알려 준다)
- `aws login --profile hky`
- Docker Desktop 켜기
- 화면용 port-forward 2개 켜기
- `argocd.exe login`과 viewer 비밀번호 정하기
- 화면 캡처: 테스트 3의 실패 원인, 테스트 4의 DIFF와 화면 8개 항목, 테스트 6-1의 오류

AWS 계정 번호, 비밀번호와 자격 증명 값을 화면, 파일, Git에 남기지 않는다. `argocd.exe admin initial-password`도 사용자가 직접 실행한다.

## 기록
- 테스트가 하나 끝날 때마다 `RESULT.md`에 시각, 커밋, 측정값, `scripts/status.ps1` 출력을 그대로 적는다.
- 재지 않은 값은 "측정 안 함"으로 적는다. 결과를 지어내거나 미리 채우지 않는다.
- 합격하지 못해도 값을 고치거나 유리한 결과가 나올 때까지 반복하지 않는다. 그대로 적고 알려 준다.
- 어느 도구를 고를지는 정하지 않는다. 결과만 정리한다.
