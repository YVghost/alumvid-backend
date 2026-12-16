param(
    [string]$Flutter = "flutter",
    [int]$BuildNumber = 20261216,
    [string]$BuildName = "1.2.2-qa.1",
    [ValidateSet("release", "debug")][string]$Mode = "release"
)
$ErrorActionPreference = "Stop"
if ($BuildName -notmatch '^[a-zA-Z0-9][a-zA-Z0-9.-]*$' -or $BuildNumber -le 0) { throw "Invalid version/build number" }
$taskRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$taskOutput = Join-Path $taskRoot "entrega-pruebas/apks/$BuildName+$BuildNumber"
$taskName = if ($Mode -eq "release") { "AlumVid-production-release.apk" } else { "AlumVid-local-debug.apk" }
$taskApk = Join-Path $taskOutput $taskName
if (Test-Path -LiteralPath $taskApk) { throw "Version already archived: $taskApk. Increase BuildNumber; APKs are never overwritten." }
Push-Location (Join-Path $taskRoot "alumvid_mobile")
try {
    $taskFirebaseFile = "android/app/google-services.json"
    if (!(Test-Path -LiteralPath $taskFirebaseFile)) { throw "Missing local Firebase Android configuration" }
    $taskFirebase = Get-Content -Raw -LiteralPath $taskFirebaseFile | ConvertFrom-Json
    if ($taskFirebase.project_info.project_id -ne "alumvid-967f7" -or @($taskFirebase.client | Where-Object { $_.client_info.android_client_info.package_name -eq "com.alumvid.mobile" }).Count -eq 0) { throw "Firebase project/package mismatch" }
    $taskApi = if ($Mode -eq "release") { "https://api.mateovghost.com" } else { "http://10.0.2.2:8080" }
    $taskEnv = if ($Mode -eq "release") { "production" } else { "development" }
    & $Flutter build apk "--$Mode" "--build-name=$BuildName" "--build-number=$BuildNumber" "--dart-define=APP_ENV=$taskEnv" "--dart-define=API_BASE_URL=$taskApi"
    if ($LASTEXITCODE -ne 0) { throw "APK build failed" }
    New-Item -ItemType Directory -Force -Path $taskOutput | Out-Null
    Copy-Item -LiteralPath "build/app/outputs/flutter-apk/app-$Mode.apk" -Destination $taskApk
    $taskHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $taskApk).Hash.ToLowerInvariant()
    [ordered]@{
        apk = $taskName
        version = $BuildName
        buildNumber = $BuildNumber
        mode = $Mode
        api = $taskApi
        createdAt = [DateTimeOffset]::UtcNow.ToString("o")
        sourceCommit = (& git rev-parse HEAD)
        sourceHasLocalChanges = [bool](& git status --porcelain -- ../alumvid_mobile ../alumvid_admin_web)
        sha256 = $taskHash
        bytes = (Get-Item -LiteralPath $taskApk).Length
    } | ConvertTo-Json | Set-Content -Encoding UTF8 ($taskApk + ".manifest.json")
    Write-Output "APK: $taskApk"
    Write-Output "SHA256: $taskHash"
} finally { Pop-Location }
