param(
    [string]$Flutter = "flutter",
    [int]$BuildNumber = 20261214,
    [string]$BuildName = "1.2.1-qa.1"
)
$ErrorActionPreference = "Stop"
$taskRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$taskOutput = Join-Path $taskRoot "entrega-pruebas"
Push-Location (Join-Path $taskRoot "alumvid_mobile")
try {
    $taskFirebaseFile = "android/app/google-services.json"
    if (!(Test-Path -LiteralPath $taskFirebaseFile)) { throw "Missing local Firebase Android configuration" }
    $taskFirebase = Get-Content -Raw -LiteralPath $taskFirebaseFile | ConvertFrom-Json
    if ($taskFirebase.project_info.project_id -ne "alumvid-967f7" -or @($taskFirebase.client | Where-Object { $_.client_info.android_client_info.package_name -eq "com.alumvid.mobile" }).Count -eq 0) { throw "Firebase project/package mismatch" }
    & $Flutter build apk --release "--build-name=$BuildName" "--build-number=$BuildNumber" --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.mateovghost.com
    if ($LASTEXITCODE -ne 0) { throw "APK build failed" }
    New-Item -ItemType Directory -Force -Path $taskOutput | Out-Null
    $taskApk = Join-Path $taskOutput "AlumVid-centralizado-release.apk"
    Copy-Item -LiteralPath "build/app/outputs/flutter-apk/app-release.apk" -Destination $taskApk -Force
    $taskHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $taskApk).Hash.ToLowerInvariant()
    [ordered]@{
        apk = "AlumVid-centralizado-release.apk"
        version = $BuildName
        buildNumber = $BuildNumber
        api = "https://api.mateovghost.com"
        sourceCommit = (& git rev-parse HEAD)
        sourceHasLocalChanges = [bool](& git status --porcelain)
        sha256 = $taskHash
        bytes = (Get-Item -LiteralPath $taskApk).Length
    } | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $taskOutput "AlumVid-centralizado.local.json")
    Write-Output "APK: $taskApk"
    Write-Output "SHA256: $taskHash"
} finally { Pop-Location }
