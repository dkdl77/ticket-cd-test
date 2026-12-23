# 테스트용 비밀값을 만들어 두 클러스터에 넣는다. 값은 화면에도 Git에도 남기지 않는다
function New-Pw { -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 20 | ForEach-Object { [char]$_ }) }
$root = New-Pw; $owner = New-Pw; $app = New-Pw; $redis = New-Pw
foreach ($t in @(@('cd-argocd', 'ticket1'), @('cd-flux', 'ticket2'))) {
  kubectl --context $t[0] create namespace $t[1]
  kubectl --context $t[0] create secret generic ticketing-secret -n $t[1] "--from-literal=MYSQL_ROOT_PASSWORD=$root" "--from-literal=DB_OWNER_PASSWORD=$owner" "--from-literal=DB_APP_PASSWORD=$app" "--from-literal=REDIS_PASSWORD=$redis"
}
