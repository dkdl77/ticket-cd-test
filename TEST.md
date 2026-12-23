# CD 검증 테스트 절차 (AWS EKS)

노션 문서의 5~8번과 같은 내용이다. 출처 번호는 노션 문서를 본다.

### 5. 준비

모든 명령은 VS Code 터미널(PowerShell)에서 실행한다.

**준비 1. 시작 전 확인**

- 테스트용 EKS 2개를 만들고 `terraform apply`를 실행해도 된다는 것을 확인했다(2026-12-24). EKS 요금은 클러스터 1개에 시간당 0.10달러이고(출처 15), c7i.large 4대 요금이 따로 든다.
- `git`, `aws`, `terraform`, `kubectl`, `helm`, `docker`가 설치돼 있어야 한다.

**준비 2. 저장소 만들기**

1. GitHub에서 `ticket-cd-test` 저장소를 **Public**으로 만든다. README는 추가하지 않는다.
2. 받은 `ticket-cd-test.zip`을 `D:\HKY`에 푼다.
3. 아래 명령으로 올린다. 비밀값은 들어 있지 않다.

```powershell
cd D:\HKY\ticket-cd-test
git init -b main
git add .
git commit -m "chore: Argo CD와 Flux 비교 테스트용 파일"
git remote add origin https://github.com/dkdl77/ticket-cd-test.git
git push -u origin main
```

**준비 3. 도구 설치와 EKS 2개 만들기**

```powershell
# Argo CD, Flux 명령 도구
Invoke-WebRequest https://github.com/argoproj/argo-cd/releases/download/v3.6.3/argocd-windows-amd64.exe -OutFile argocd.exe
winget install -e --id FluxCD.Flux

# AWS 로그인. terraform을 쓸 때 로그인이 끊겼으면 이 두 줄을 다시 실행한다
aws login --profile hky
. .\scripts\env.ps1

# 이미 있는 EKS용 역할 2개를 확인한다. 하나라도 없으면 멈추고 팀장님께 확인한다
aws iam get-role --role-name overtheuniverse-ticketservice-iamrole-eks-cluster --query Role.RoleName
aws iam get-role --role-name overtheuniverse-ticketservice-iamrole-eks-node --query Role.RoleName

# 만들 것을 먼저 보고, 지우거나 바꾸는 항목이 0개인지 확인한 뒤 만든다
cd infra
terraform init
terraform plan
terraform apply
cd ..

# 티켓 앱 이미지 3.0, 3.1, 4.0을 테스트용 ECR에 넣는다 (Docker Desktop을 먼저 켠다)
.\scripts\copy-images.ps1

# 두 클러스터에 짧은 이름을 붙여 연결한다
aws eks update-kubeconfig --region ap-northeast-2 --name hky-cdtest-argocd --alias cd-argocd --profile terraform-apply
aws eks update-kubeconfig --region ap-northeast-2 --name hky-cdtest-flux --alias cd-flux --profile terraform-apply
kubectl --context cd-argocd get nodes
kubectl --context cd-flux get nodes
```

ECR 2곳에 `3.0`, `3.1`, `4.0`이 있고, 두 클러스터 모두 노드 2대가 `Ready`면 된다. 새 터미널을 열면 AWS 로그인 명령을 다시 실행한다.

**준비 4. Argo CD 설치 (걸린 시간 기록)**

```powershell
$s = Get-Date
kubectl --context cd-argocd create namespace argocd
kubectl --context cd-argocd apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.3/manifests/install.yaml
kubectl --context cd-argocd wait --for=condition=Available deployment --all -n argocd --timeout=600s
kubectl --context cd-argocd rollout status statefulset/argocd-application-controller -n argocd --timeout=600s
"Argo CD 설치: $([math]::Round(((Get-Date) - $s).TotalSeconds))초"

# 확인 주기 1분, 조회 전용 계정(viewer) 설정
kubectl --context cd-argocd apply --server-side --force-conflicts -f cd/argocd/argocd-cm.yaml -f cd/argocd/argocd-rbac-cm.yaml
kubectl --context cd-argocd rollout restart -n argocd statefulset/argocd-application-controller deployment/argocd-repo-server deployment/argocd-server
kubectl --context cd-argocd rollout status -n argocd statefulset/argocd-application-controller
kubectl --context cd-argocd rollout status -n argocd deployment/argocd-server
```

**준비 5. Flux 설치 (걸린 시간 기록)**

```powershell
$s = Get-Date
helm install flux-operator oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator --kube-context cd-flux --namespace flux-system --create-namespace --wait
kubectl --context cd-flux apply -f cd/flux/instance.yaml
kubectl --context cd-flux wait fluxinstance/flux -n flux-system --for=condition=Ready --timeout=600s
"Flux 설치(화면 포함): $([math]::Round(((Get-Date) - $s).TotalSeconds))초"
flux version --context cd-flux
```

**준비 6. 화면 열기**

터미널을 2개 더 열어 하나씩 실행하고, 켜 둔 채로 둔다. 연결이 끊기면 같은 명령을 다시 실행한다.

```powershell
kubectl --context cd-argocd port-forward svc/argocd-server -n argocd 8080:443
```

```powershell
kubectl --context cd-flux port-forward svc/flux-operator -n flux-system 9080:9080
```

- Argo CD: `https://localhost:8080` (아이디 `admin`). 인증서 경고는 테스트용 인증서라서 나온다.
- Flux: `http://localhost:9080`

```powershell
# admin 비밀번호 확인. 화면을 캡처하거나 Git에 올리지 않는다
.\argocd.exe admin initial-password -n argocd --context cd-argocd
.\argocd.exe login localhost:8080 --username admin --insecure
```

### 6. 1부: AKS와 같은 시험

버전은 `version/kustomization.yaml` 한 파일에서만 바꾼다. 두 도구가 같은 커밋을 동시에 배포한다.

**테스트 1. 첫 배포**

```powershell
.\scripts\secret.ps1
kubectl --context cd-argocd apply -f cd/argocd/project.yaml
kubectl --context cd-flux apply -f cd/flux/source.yaml
.\scripts\apply-app.ps1 -Stage basic
.\scripts\measure.ps1 -Until Deployed -App backend -Tag 3.0
.\scripts\status.ps1
```

- 합격: 두 클러스터에서 backend와 frontend가 2개씩 뜨고, 도구 화면이 정상(Healthy, Ready)이다.

**테스트 2. 새 버전 배포**

`version/kustomization.yaml`에서 **frontend**의 `newTag`를 `"3.0"`에서 `"3.1"`로 바꾸고 저장한다.

```powershell
git commit -am "test2: frontend 3.0 -> 3.1"
git push
.\scripts\measure.ps1 -Until Deployed -App frontend -Tag 3.1
.\scripts\status.ps1
```

- 합격: 5분 안에 frontend가 3.1로 바뀐다.

**테스트 3. 배포 실패와 롤백**

frontend의 `newTag`를 없는 버전인 `"9.9-none"`으로 바꾸고 저장한다.

```powershell
git commit -am "test3: 없는 이미지 태그"
git push
.\scripts\measure.ps1 -Until Failed
kubectl --context cd-argocd get pods -n ticket1 -l app=frontend
kubectl --context cd-flux get pods -n ticket2 -l app=frontend
```

두 도구의 화면에서 실패 원인을 캡처한 뒤 되돌린다.

```powershell
git revert --no-edit HEAD
git push
.\scripts\measure.ps1 -Until Deployed -App frontend -Tag 3.1
```

- 합격: 5분 안에 실패로 표시되고, 기존 Pod 2개는 계속 실행된다. 되돌린 뒤 5분 안에 정상으로 돌아온다.

**테스트 4. 직접 바꾼 값 되돌리기**

```powershell
# frontend를 2개에서 5개로 직접 바꾸고, 다시 2개가 될 때까지 잰다
.\scripts\measure.ps1 -Until Drift
```

화면에 차이가 나오는지 보려고 자동 복구를 잠시 끈다. AKS 시험과 같은 방법이다.

```powershell
.\argocd.exe app set ticket1 --self-heal=false
flux suspend kustomization ticket2-app --context cd-flux
kubectl --context cd-argocd scale deployment frontend -n ticket1 --replicas=5
kubectl --context cd-flux scale deployment frontend -n ticket2 --replicas=5
```

- Argo CD는 앱 화면의 **DIFF**, Flux는 `ticket2-app`과 `frontend` 화면을 캡처한다.
- 화면 8개 항목도 이때 같이 확인한다: 배포된 커밋, 이미지 태그, Git과 일치하는지, 앱 정상 여부, 리소스 목록, 실패 원인(테스트 3 캡처), Git과 달라진 내용, 지난 배포 이력.

```powershell
# 자동 복구를 다시 켠다
.\argocd.exe app set ticket1 --self-heal=true
flux resume kustomization ticket2-app --context cd-flux
```

- 합격: 5분 안에 2개로 돌아온다.

**테스트 5. 자동 확장(HPA)과 같이 쓰기**

1. `base/web/kustomization.yaml`의 `resources` 맨 아래에 `- frontend-hpa.yaml`을 추가한다.
2. `base/web/frontend-deployment.yaml`에서 `replicas: 2` 줄을 지운다. Git에 개수가 남아 있으면 도구가 개수를 되돌린다(출처 6, 11).

```powershell
git commit -am "test5: frontend 자동 확장"
git push
# 2~3분 뒤 HPA가 생겼는지 확인하고 부하를 준다
kubectl --context cd-argocd get hpa -n ticket1
kubectl --context cd-flux get hpa -n ticket2
kubectl --context cd-argocd run load -n ticket1 --image=busybox:1.37 --restart=Never -- sh -c "for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null http://frontend/; done) & done; wait"
kubectl --context cd-flux run load -n ticket2 --image=busybox:1.37 --restart=Never -- sh -c "for i in 1 2 3 4 5 6 7 8; do (while true; do wget -q -O /dev/null http://frontend/; done) & done; wait"
# 5분 동안 몇 번 실행해 개수를 본다
kubectl --context cd-argocd get hpa frontend -n ticket1
kubectl --context cd-flux get hpa frontend -n ticket2
# 부하 끄기
kubectl --context cd-argocd delete pod load -n ticket1
kubectl --context cd-flux delete pod load -n ticket2
```

- 합격: Pod가 2개보다 늘어나고, 부하가 있는 동안 도구가 줄이지 않는다.

**메모리 기록 (참고)**

부하를 끄고 5분 뒤에 잰다. 약 5분 걸린다.

```powershell
.\scripts\memory.ps1
```

### 7. 2부: 티켓 서비스에 필요한 시험

**테스트 6. DB 작업 순서**

**6-1. 지금 구조 그대로 backend 버전 올리기**

`version/kustomization.yaml`에서 **backend**의 `newTag`를 `"3.0"`에서 `"3.1"`로 바꾸고 저장한다.

```powershell
git commit -am "test6-1: backend 3.0 -> 3.1"
git push
# 3분 뒤 확인
.\scripts\status.ps1
```

- 볼 것: `migrate`의 이미지 버전과 `backend`의 이미지 버전이 같은가. 오류 내용도 화면에서 캡처한다.
- 이 단계는 합격 여부를 정하지 않는다. 순서를 정하지 않으면 어떻게 되는지 확인하는 단계다. 쿠버네티스의 Job은 만든 뒤 이미지 버전을 바꿀 수 없다(출처 14).

**6-2. 순서를 정한 구조로 바꾸기**

1부 앱을 지우고 2부 설정으로 다시 배포한다. 두 도구 모두 처음부터 시작한다.

```powershell
kubectl --context cd-argocd delete application ticket1 -n argocd
kubectl --context cd-flux delete kustomization.kustomize.toolkit.fluxcd.io ticket2-app -n flux-system
# 둘 다 비었는지 확인한 뒤 다음으로 간다
kubectl --context cd-argocd get deployment,job -n ticket1
kubectl --context cd-flux get deployment,job -n ticket2

.\scripts\apply-app.ps1 -Stage order
.\scripts\measure.ps1 -Until Deployed -App backend -Tag 3.1
```

backend의 `newTag`를 `"4.0"`으로 바꾸고 저장한다.

```powershell
git commit -am "test6-2: backend 3.1 -> 4.0"
git push
.\scripts\measure.ps1 -Until Deployed -App backend -Tag 4.0
.\scripts\status.ps1
```

- 합격: 손으로 Job을 지우지 않아도 `migrate`와 `backend`가 모두 4.0이 된다.

**6-3. DB 작업을 일부러 실패시키기**

1. `base/migrate/migrate-job.yaml`에서 `backoffLimit: 4`를 `backoffLimit: 0`으로 바꾼다.
2. 같은 파일의 `args: ["migrate"]` 바로 위에 같은 들여쓰기로 `command: ["/bin/false"]`를 추가한다. 바로 실패하는 명령이라 DB는 바뀌지 않는다.
3. `version/kustomization.yaml`에서 **frontend**의 `newTag`를 `"4.0"`으로 바꾼다.

```powershell
git commit -am "test6-3: DB 작업 실패"
git push
.\scripts\measure.ps1 -Until Failed -FluxName ticket2-migrate
.\scripts\status.ps1
```

- 합격: DB 작업이 실패로 표시되고, frontend는 3.1에 머문다.

**6-4. 고쳐서 다시 배포하기**

6-3의 1번과 2번을 원래대로 되돌린다. frontend `4.0`은 그대로 둔다.

```powershell
git commit -am "test6-4: DB 작업 복구"
git push
.\scripts\measure.ps1 -Until Deployed -App frontend -Tag 4.0
.\scripts\status.ps1
```

- 합격: 다른 명령 없이 Git만 고쳐서 frontend가 4.0이 된다. 걸린 시간과 추가로 친 명령 수를 적는다.
- Argo CD는 실패한 배포를 몇 번 다시 시도한 뒤 새 커밋으로 넘어갈 수 있다. 그래서 이 단계만 5분 한도를 두지 않는다.

**테스트 7. 배포 차단 시간**

```powershell
# Argo CD: 1분 뒤부터 10분 동안 배포를 막는다
$t = (Get-Date).AddMinutes(1)
(Get-Content .\cd\argocd\project-window.yaml -Raw).Replace('START', "$($t.Minute) $($t.Hour)") | kubectl --context cd-argocd apply -f -

# Flux: 사람이 직접 멈춘다
flux suspend kustomization --all --context cd-flux
```

1분을 기다린 뒤 frontend의 `newTag`를 `"3.1"`로 바꾸고 저장한다.

```powershell
git commit -am "test7: 차단 시간에 배포 시도"
git push
# 3분 뒤 확인. 둘 다 4.0 그대로여야 한다
.\scripts\status.ps1

# Argo CD는 10분이 지나면 스스로 풀린다. Flux는 직접 다시 켠다
flux resume kustomization --all --context cd-flux
.\scripts\measure.ps1 -Until Deployed -App frontend -Tag 3.1 -LimitSeconds 900
```

- 합격: 막힌 동안 4.0에 머물고, 풀린 뒤 3.1이 배포된다. 막고 푸는 데 친 명령 수를 적는다.
- Flux Operator에도 시간을 예약하는 기능이 있다(출처 13). 배포 설정을 ResourceSet으로 바꿔야 해서 이번에는 시험하지 않고, 결과에 그대로 적는다.
- 끝나면 차단 설정을 지운다: `kubectl --context cd-argocd apply -f cd/argocd/project.yaml`

**테스트 8. 접근 권한**

```powershell
# Argo CD: 조회 전용 계정의 비밀번호를 정하고 그 계정으로 로그인한다. 물어보는 순서는 admin 비밀번호, 새 비밀번호 2번
.\argocd.exe account update-password --account viewer
.\argocd.exe login localhost:8080 --username viewer --insecure
.\argocd.exe app get ticket1
.\argocd.exe app sync ticket1

# Flux: 조회 권한만 있는 viewer 사용자로 실행한다
kubectl --context cd-flux apply -f cd/flux/viewer.yaml
flux get kustomizations --context cd-flux --as viewer
flux reconcile kustomization ticket2-web --context cd-flux --as viewer
```

- 합격: 조회(`get`)는 되고, 배포(`sync`, `reconcile`)는 권한 오류로 거부된다.

### 8. 정리

결과와 캡처를 모두 남긴 뒤 테스트용 EKS를 지운다. 켜 두면 요금이 계속 나온다.

```powershell
. .\scripts\env.ps1
cd infra
terraform destroy
cd ..
aws eks list-clusters --region ap-northeast-2
kubectl config delete-context cd-argocd
kubectl config delete-context cd-flux
```

목록에 `hky-cdtest-argocd`와 `hky-cdtest-flux`가 없으면 끝이다.
