# Argo CD와 Flux에 앱 배포 설정을 넣는다. ECR 주소의 AWS 계정 번호는 공개 저장소에 적지 않고 여기서 채운다
#   .\scripts\apply-app.ps1 -Stage basic   1부
#   .\scripts\apply-app.ps1 -Stage order   2부
param([Parameter(Mandatory)][ValidateSet('basic', 'order')][string]$Stage)
$account = aws sts get-caller-identity --profile terraform-apply --query Account --output text
if ($LASTEXITCODE -ne 0 -or $account -notmatch '^\d{12}$') { throw 'AWS 계정 번호를 읽지 못했다. aws login --profile hky를 다시 실행한다' }
$registry = "$account.dkr.ecr.ap-northeast-2.amazonaws.com"
foreach ($t in @(@('cd-argocd', 'argocd'), @('cd-flux', 'flux'))) {
  $file = Join-Path $PSScriptRoot "../cd/$($t[1])/app-$Stage.yaml"
  (Get-Content $file -Raw -Encoding utf8).Replace('ECR_REGISTRY', $registry) | kubectl --context $t[0] apply -f -
}
