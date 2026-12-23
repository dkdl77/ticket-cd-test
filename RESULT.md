# CD 검증 테스트 결과

AWS 계정 번호는 `ACCOUNT`로 가린다. 비밀번호는 적지 않는다.

## 준비

- AWS 계정: ACCOUNT (ap-northeast-2)
- EKS 생성: 2026-12-24 (terraform apply, 21 added / 0 changed / 0 destroyed)
- Argo CD 설치 시간: 57초
- Flux 설치(화면 포함) 시간: 55초

## 테스트 1. 첫 배포

- 시각: 2026-12-24 04:28~04:29
- 커밋: 3d10355 (chore: 화면 자동 캡처 도구 추가)
- 측정값: Flux 17.2초, Argo CD 21.2초 (backend:3.0 Deployed 기준)
- status.ps1 결과: 두 클러스터 모두 backend/frontend WANT 2 / READY 2, migrate Job SUCCEEDED 1. Argo CD ticket1 Synced/Healthy, Flux ticket2-app Ready.
- 합격 여부: 합격
- 오류: 없음
- 캡처: captures/t1-app-argocd.png, captures/t1-app-flux.png, captures/t1-resources-argocd.png, captures/t1-resources-flux.png
- 측정 명령을 늦게 실행해 EKS 기록으로 다시 계산. 설정을 넣은 때부터 backend 2개가 준비될 때까지 Argo CD 33초, Flux 27초

## 테스트 2. 새 버전 배포

- 시각: 2026-12-24 04:30~04:32
- 커밋: 4270f52 (test2: frontend 3.0 -> 3.1)
- 측정값: Flux 45.9초, Argo CD 82.5초 (frontend:3.1 Deployed 기준, 둘 다 5분 이내)
- status.ps1 결과: 두 클러스터 모두 frontend 이미지가 3.1로 바뀜(WANT 2 / READY 2). Argo CD ticket1 Synced/Healthy, Flux ticket2-app Ready.
- 합격 여부: 합격
- 오류: 없음
- 캡처: captures/t2-app-argocd.png, captures/t2-app-flux.png, captures/t2-image-argocd.png, captures/t2-image-flux.png

## 테스트 3. 배포 실패와 롤백

- 첫 측정은 AWS 키 만료로 무효, 처음부터 다시 측정
- 시각: 2026-12-24 04:50~04:56 (재측정 기준)
- 커밋: 041c15b (test3: 없는 이미지 태그) → 38c5bb7 (Revert)
- 실패 감지 측정값: Flux 141.1초, Argo CD 169.8초 (5분 이내)
- Pod 상태(실패 중): 두 클러스터 모두 기존 Pod 2개는 계속 Running, 새 Pod 1개만 ErrImagePull(Argo CD)/ImagePullBackOff(Flux)
- 되돌린 뒤 측정값: Argo CD 13.7초, Flux 37.3초 (5분 이내)
- status.ps1 결과(되돌린 뒤): 두 클러스터 모두 frontend 3.1, WANT 2 / READY 2. Argo CD ticket1 Synced/Healthy, Flux ticket2-app Ready.
- 합격 여부: 합격
- 오류: 없음 (재측정 전 1차 시도는 AWS 자격 증명 만료 오류로 무효 처리함)
- 캡처: captures/t3-fail-app-argocd.png, captures/t3-fail-app-flux.png, captures/t3-fail-failure-argocd.png, captures/t3-fail-failure-flux.png, captures/t3-rollback-app-argocd.png, captures/t3-rollback-app-flux.png, captures/t3-rollback-history-argocd.png, captures/t3-rollback-history-flux.png

## 테스트 4. 직접 바꾼 값 되돌리기

- 시각: 2026-12-24 04:57~04:59
- 측정값(드리프트, self-heal 켜진 상태에서 5개->2개 자동 복구): Argo CD 3.1초, Flux 3.2초 (5분 이내)
- 자동 복구를 끄고(`self-heal=false`, `flux suspend`) frontend를 다시 5개로 바꾼 뒤 확인한 상태: 두 클러스터 모두 WANT/READY/AVAILABLE 5/5 (캡처 직전 kubectl로 확인함). suspend가 scale보다 먼저 적용된 뒤 캡처했음을 화면 타임스탬프로 확인(Flux Suspended 04:57:33, frontend 5/5 04:58:44).
- 화면 8개 항목 확인: 배포된 커밋/이미지 태그(테스트 1·2 app·image 캡처), Git과 일치 여부(테스트 4 diff: Argo CD OutOfSync, Flux Suspended), 앱 정상 여부(각 테스트 app 캡처의 Healthy/Ready), 리소스 목록(테스트 1 resources 캡처), 실패 원인(테스트 3 failure 캡처), Git과 달라진 내용(테스트 4 diff 캡처), 지난 배포 이력(테스트 3 rollback history 캡처)
- 자동 복구를 다시 켠 뒤(`self-heal=true`, `flux resume`) 두 클러스터 모두 frontend 2/2로 복구됨을 kubectl로 확인(구체적인 복구 소요 시간은 별도로 재지 않음 - 측정 안 함)
- 합격 여부: 합격
- 오류: flux CLI가 winget 설치 직후 새 PowerShell 세션에서 PATH 미반영으로 처음에 인식되지 않음 → PATH를 세션에 다시 로드해 해결
- 캡처: captures/t4-diff-argocd.png, captures/t4-diff-flux.png, captures/t4-app-argocd.png, captures/t4-app-flux.png
- EKS 이벤트로 2→5→2를 확인. Flux는 1분 확인 주기 직전에 바꿔서 빨랐음

## 테스트 5. 자동 확장(HPA)과 같이 쓰기

- 시각: 2026-12-24 05:01~05:09
- 커밋: 4468e3b (test5: frontend 자동 확장)
- HPA 생성 확인: 양쪽 모두 `frontend` HPA (MINPODS 2 / MAXPODS 6) 생성됨
- 부하 적용 중 REPLICAS 변화: Argo CD 2 -> 6 (cpu 110%→50%), Flux 2 -> 5 (cpu 86%→54%, 이벤트 기준). 부하가 있는 동안 두 도구 모두 줄이지 않음
- 합격 여부: 합격
- 오류: 없음
- 캡처: captures/t5-app-argocd.png, captures/t5-app-flux.png (부하 중, Synced/Healthy·Ready 유지)
- DIFF 화면은 테스트 5 뒤에 backend로 다시 촬영: self-heal을 끄고 cd-argocd의 backend를 2->3으로 바꾼 뒤, capture.mjs에서 "Compact diff"를 클릭하도록 고쳐 `node scripts/capture.mjs t4-compact diff`로 재캡처. captures/t4-compact-diff-argocd.png에서 `replicas: 3`(빨강)/`replicas: 2`(초록) 차이 줄 확인됨. 이후 self-heal을 다시 켜 backend가 2개로 복구됨을 확인(시간은 측정 안 함)

## 메모리 기록 (참고)

- 시각: 2026-12-24 05:16~05:22 (부하 끄고 5분 뒤부터 30초 간격 11회)
```
05:16:05 Argo CD=210 Mi, Flux(화면 포함)=210 Mi
05:16:42 Argo CD=205 Mi, Flux(화면 포함)=209 Mi
05:17:18 Argo CD=203 Mi, Flux(화면 포함)=208 Mi
05:17:50 Argo CD=205 Mi, Flux(화면 포함)=209 Mi
05:18:27 Argo CD=201 Mi, Flux(화면 포함)=202 Mi
05:19:03 Argo CD=212 Mi, Flux(화면 포함)=204 Mi
05:19:39 Argo CD=212 Mi, Flux(화면 포함)=204 Mi
05:20:13 Argo CD=215 Mi, Flux(화면 포함)=208 Mi
05:20:49 Argo CD=213 Mi, Flux(화면 포함)=207 Mi
05:21:25 Argo CD=210 Mi, Flux(화면 포함)=210 Mi
05:22:01 Argo CD=212 Mi, Flux(화면 포함)=210 Mi
중앙값: Argo CD 210 Mi, Flux 208 Mi
```

## 테스트 6~8

- 이번 범위에서 제외, 측정 안 함

## 정리 (destroy)

- 완료 시각: 2026-12-24 06:09
- `terraform plan -destroy`: 0 to add, 0 to change, 21 to destroy (모두 이 저장소 infra가 만든 hky-cdtest 자원)
- `terraform apply tfplan`: Apply complete! Resources: 0 added, 0 changed, 21 destroyed.
- 확인 결과: `aws eks list-clusters`에 hky-cdtest-argocd/hky-cdtest-flux 없음(팀 소유 overtheuniverse-ticketservice-eks-main만 남음), ECR에 hky-cdtest-backend/hky-cdtest-frontend 없음, VPC(vpc-02877f80dcaef9d8e) InvalidVpcID.NotFound, hky-cdtest 태그 EC2 인스턴스 없음
- kubeconfig context cd-argocd/cd-flux 삭제 완료
