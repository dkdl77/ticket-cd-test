# Docker Hub의 티켓 앱 이미지를 테스트용 ECR로 복사한다. Docker가 켜져 있어야 한다
# 먼저 실행: . .\scripts\env.ps1
$ErrorActionPreference = 'Stop'
function Test-Last($what) { if ($LASTEXITCODE -ne 0) { throw "$what 실패" } }

$account = aws sts get-caller-identity --query Account --output text
Test-Last 'AWS 로그인 확인'
$registry = "$account.dkr.ecr.ap-northeast-2.amazonaws.com"
aws ecr get-login-password --region ap-northeast-2 | docker login --username AWS --password-stdin $registry
Test-Last 'ECR 로그인'

foreach ($app in 'backend', 'frontend') {
  $have = @((aws ecr list-images --region ap-northeast-2 --repository-name "hky-cdtest-$app" --query 'imageIds[].imageTag' --output text) -split '\s+')
  Test-Last 'ECR 조회'
  foreach ($tag in '3.0', '3.1', '4.0') {
    if ($have -contains $tag) { Write-Host "$app $tag 이미 있음"; continue }
    docker pull --platform linux/amd64 "harpda/ticketing-${app}:$tag"
    Test-Last "$app $tag 내려받기"
    docker tag "harpda/ticketing-${app}:$tag" "$registry/hky-cdtest-${app}:$tag"
    docker push "$registry/hky-cdtest-${app}:$tag"
    Test-Last "$app $tag 올리기"
  }
}
foreach ($app in 'backend', 'frontend') {
  Write-Host "hky-cdtest-${app}:"
  aws ecr list-images --region ap-northeast-2 --repository-name "hky-cdtest-$app" --query 'imageIds[].imageTag' --output text
}
