<#
  두 클러스터를 1초마다 확인하면서 걸린 시간을 잰다. git push 직후에 실행한다.
    .\scripts\measure.ps1 -Until Deployed -App frontend -Tag 3.1   새 버전이 모두 뜰 때까지
    .\scripts\measure.ps1 -Until Failed                            도구가 실패로 표시할 때까지
    .\scripts\measure.ps1 -Until Drift                             frontend를 5개로 바꾸고, 2개로 돌아올 때까지
#>
param(
  [ValidateSet('Deployed', 'Failed', 'Drift')][string]$Until = 'Deployed',
  [string]$App = 'frontend',
  [string]$Tag = '',
  [string]$FluxName = 'ticket2-app',
  [int]$LimitSeconds = 600
)
$head = git rev-parse HEAD
$targets = @(
  @{ Name = 'Argo CD'; Ctx = 'cd-argocd'; Ns = 'ticket1'; Start = Get-Date; Done = $false },
  @{ Name = 'Flux'; Ctx = 'cd-flux'; Ns = 'ticket2'; Start = Get-Date; Done = $false }
)
if ($Until -eq 'Drift') {
  foreach ($t in $targets) {
    kubectl --context $t.Ctx scale deployment frontend -n $t.Ns --replicas=5 | Out-Null
    $t.Start = Get-Date
  }
}
Write-Host "시작 $(Get-Date -Format HH:mm:ss)"
while ($targets | Where-Object { -not $_.Done }) {
  foreach ($t in ($targets | Where-Object { -not $_.Done })) {
    $sec = [math]::Round(((Get-Date) - $t.Start).TotalSeconds, 1)
    $ok = $false
    if ($Until -eq 'Failed') {
      if ($t.Name -eq 'Argo CD') {
        $a = kubectl --context $t.Ctx get application ticket1 -n argocd -o json | ConvertFrom-Json
        # 방금 올린 커밋의 결과만 본다. 이전 배포의 실패 기록을 잘못 읽지 않게 한다
        $op = $a.status.operationState
        $failed = ($op.operation.sync.revision -eq $head) -and (($op.phase -in 'Failed', 'Error') -or ($op.retryCount -ge 1))
        $ok = $failed -or (($a.status.sync.revision -eq $head) -and ($op.operation.sync.revision -eq $head) -and ($a.status.health.status -eq 'Degraded'))
      } else {
        $k = kubectl --context $t.Ctx get kustomization.kustomize.toolkit.fluxcd.io $FluxName -n flux-system -o json | ConvertFrom-Json
        $ok = "$($k.status.lastAttemptedRevision)".EndsWith($head) -and [bool]($k.status.conditions | Where-Object { $_.type -eq 'Ready' -and $_.status -eq 'False' -and $_.reason -ne 'DependencyNotReady' })
      }
    } else {
      $d = kubectl --context $t.Ctx get deployment $App -n $t.Ns --ignore-not-found -o json | ConvertFrom-Json
      if (-not $d) { $ok = $false }   # 아직 배포 전
      elseif ($Until -eq 'Drift') { $ok = $d.spec.replicas -eq 2 }
      else {
        $n = $d.spec.replicas
        $ok = $d.spec.template.spec.containers[0].image.EndsWith(":$Tag") -and $d.status.observedGeneration -ge $d.metadata.generation -and $d.status.updatedReplicas -eq $n -and $d.status.replicas -eq $n -and $d.status.availableReplicas -eq $n
      }
    }
    if ($ok) { $t.Done = $true; Write-Host "$($t.Name): $sec 초" }
    elseif ($sec -gt $LimitSeconds) { $t.Done = $true; Write-Host "$($t.Name): $LimitSeconds 초 안에 끝나지 않음" }
  }
  Start-Sleep -Seconds 1
}
