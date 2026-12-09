param(
    [string]$Flutter = "flutter",
    [int]$BuildNumber = 20261211,
    [string]$BuildName = "1.1.0-dev.3"
)
$ErrorActionPreference = "Stop"
$taskRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$taskOutput = Join-Path $taskRoot "entrega-pruebas"
Push-Location (Join-Path $taskRoot "alumvid_mobile")
try {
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
        sha256 = $taskHash
        bytes = (Get-Item -LiteralPath $taskApk).Length
    } | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $taskOutput "AlumVid-centralizado.local.json")
    Write-Output "APK: $taskApk"
    Write-Output "SHA256: $taskHash"
} finally { Pop-Location }
