# 도구가 쓰는 메모리 합계를 30초 간격으로 11번 재고 중앙값을 보여 준다
$a = @(); $f = @()
function Get-Mem($ctx, $ns) {
  $sum = 0
  kubectl --context $ctx top pods -n $ns --no-headers | ForEach-Object { $sum += [int](($_ -split '\s+')[2] -replace 'Mi', '') }
  $sum
}
1..11 | ForEach-Object {
  $x = Get-Mem 'cd-argocd' 'argocd'; $y = Get-Mem 'cd-flux' 'flux-system'
  $a += $x; $f += $y
  Write-Host "$(Get-Date -Format HH:mm:ss) Argo CD=$x Mi, Flux(화면 포함)=$y Mi"
  if ($_ -lt 11) { Start-Sleep -Seconds 30 }
}
Write-Host "중앙값: Argo CD $(($a | Sort-Object)[5]) Mi, Flux $(($f | Sort-Object)[5]) Mi"
