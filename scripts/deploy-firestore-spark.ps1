param(
    [string]$ProjectId = "stadium-arena-2026"
)

$ErrorActionPreference = "Stop"
$RepositoryRoot = Split-Path -Parent $PSScriptRoot
$FirebaseConfig = Join-Path $RepositoryRoot "firebase.json"

if (-not (Test-Path $FirebaseConfig)) {
    throw "firebase.json was not found at $RepositoryRoot"
}

Push-Location $RepositoryRoot
try {
    Write-Host "Deploying Firestore Rules and indexes only to $ProjectId..." -ForegroundColor Cyan
    firebase deploy --only firestore:rules,firestore:indexes --project $ProjectId
    if ($LASTEXITCODE -ne 0) {
        throw "Firebase deployment failed with exit code $LASTEXITCODE"
    }
    Write-Host "Firestore Rules and indexes deployment completed." -ForegroundColor Green
}
finally {
    Pop-Location
}
