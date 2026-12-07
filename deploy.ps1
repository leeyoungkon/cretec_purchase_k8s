param(
    [string]$Namespace = 'default',
    [string]$Image = 'cretec-purchase-sim:1.0',
    [switch]$Push
)
$ErrorActionPreference = 'Stop'
function Check([string]$Step) {
    if ($LASTEXITCODE -ne 0) { throw "$Step failed." }
}
Push-Location $PSScriptRoot
try {
    $k = @('--context','docker-desktop','-n',$Namespace)
    kubectl @k get namespace $Namespace
    Check 'Kubernetes context/namespace check'
    docker build -t $Image .
    Check 'Docker build'
    if ($Push) {
        docker push $Image
        Check 'Docker push'
    }
    $credential = Get-Credential -UserName root -Message 'Enter the existing MySQL account password'
    if ($null -eq $credential) { throw 'Credential entry cancelled.' }
    $secret = @{
        apiVersion = 'v1'; kind = 'Secret'
        metadata = @{name = 'cretec-sim-db'}
        type = 'Opaque'
        stringData = @{DB_USER = $credential.UserName; DB_PASSWORD = $credential.GetNetworkCredential().Password}
    } | ConvertTo-Json -Depth 5
    $secret | kubectl @k apply --server-side --field-manager=cretec-deploy -f -
    Check 'Secret setup'
    (Get-Content k8s/deployment.yaml -Raw).Replace('cretec-purchase-sim:1.0',$Image) | kubectl @k apply -f -
    Check 'Deployment apply'
    kubectl @k rollout restart deployment/cretec-sim
    Check 'Pod restart'
    kubectl @k rollout status deployment/cretec-sim --timeout=180s
    Check 'Rollout (see README for diagnostics)'
} finally {
    Pop-Location
}
