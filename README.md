# ticket-cd-test

Argo CD와 Flux를 EKS에서 비교하는 테스트용 저장소다. 실제 서비스 배포에는 쓰지 않는다. 비밀값을 올리지 않는다.

| 폴더 | 내용 |
| --- | --- |
| `version` | 앱 버전. 테스트할 때 여기만 바꾼다 |
| `base` | Ticket 저장소 `k8s/base`에서 가져온 앱 YAML |
| `apps` | 1부: AKS와 같은 시험. `ticket1`은 Argo CD, `ticket2`는 Flux |
| `order` | 2부: DB 작업을 먼저 끝내고 앱을 배포하는 구조 |
| `cd` | Argo CD와 Flux 설정 |
| `infra` | 테스트용 EKS 2개와 ECR을 만드는 Terraform |
| `scripts` | 이미지를 ECR로 복사, 비밀값 만들기, 시간·메모리 측정, 상태 확인 |

순서는 [TEST.md](TEST.md)를 따른다. Claude에게 맡길 때의 규칙은 [CLAUDE.md](CLAUDE.md)에 있다.
