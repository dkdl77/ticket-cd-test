# 두 클러스터의 현재 버전과 도구 상태를 한 번에 보여 준다. 기록할 때 이 화면을 캡처한다
foreach ($t in @(@('Argo CD', 'cd-argocd', 'ticket1'), @('Flux', 'cd-flux', 'ticket2'))) {
  Write-Host "`n===== $($t[0]) ($($t[2])) $(Get-Date -Format HH:mm:ss) ====="
  kubectl --context $t[1] get deployment backend frontend -n $t[2] -o custom-columns=NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image,WANT:.spec.replicas,READY:.status.readyReplicas,CREATED:.metadata.creationTimestamp
  kubectl --context $t[1] get job migrate -n $t[2] -o custom-columns=NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image,SUCCEEDED:.status.succeeded,FAILED:.status.failed,START:.status.startTime,END:.status.completionTime
}
Write-Host "`n===== Argo CD 상태 ====="
kubectl --context cd-argocd get application ticket1 -n argocd
Write-Host "`n===== Flux 상태 ====="
kubectl --context cd-flux get kustomization.kustomize.toolkit.fluxcd.io -n flux-system
