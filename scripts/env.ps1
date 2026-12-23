# terraform-apply 역할의 임시 자격 증명을 이 터미널에 넣는다. 먼저 aws login --profile hky를 직접 해야 한다
# 사용: . .\scripts\env.ps1   (맨 앞의 점과 띄어쓰기까지 입력)
Remove-Item Env:AWS_ACCESS_KEY_ID, Env:AWS_SECRET_ACCESS_KEY, Env:AWS_SESSION_TOKEN -ErrorAction SilentlyContinue
aws configure export-credentials --profile terraform-apply --format powershell | Invoke-Expression
$arn = aws sts get-caller-identity --query Arn --output text
if ($arn -like '*assumed-role/terraform-apply/*') { Write-Host 'AWS 로그인 확인: terraform-apply 역할' }
else { throw 'terraform-apply 역할이 아니다. aws login --profile hky를 다시 실행한다' }
