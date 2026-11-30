# Prueba de integracion del panel web contra el backend real.
# Requiere: backend levantado (gateway 8080), Chrome y chromedriver en el PATH.
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'mobile-env.ps1')
$taskConfig = @{}
foreach ($taskLine in Get-Content -LiteralPath (Join-Path $taskRoot '.env')) {
    if ($taskLine -match '^([A-Z_]+)=(.*)$') { $taskConfig[$Matches[1]] = $Matches[2].Trim().Trim('"').Trim("'") }
}
$chromedriver = Get-Command chromedriver -ErrorAction SilentlyContinue
if (-not $chromedriver) { throw 'No se encontro chromedriver en el PATH.' }
$driverProcess = Start-Process -FilePath $chromedriver.Source -ArgumentList '--port=4444' -PassThru -WindowStyle Hidden
Push-Location (Join-Path $taskRoot 'alumvid_admin_web')
try {
    $ErrorActionPreference = 'Continue'
    & flutter drive --driver=test_driver/integration_test.dart --target=integration_test/admin_web_test.dart -d chrome `
        "--dart-define=API_HOST=http://localhost:8080" `
        "--dart-define=ALUMVID_QA_IDENTIFIER=$($taskConfig['MASTER_IDENTIFICATION'])" `
        "--dart-define=ALUMVID_QA_PASSWORD=$($taskConfig['MASTER_PASSWORD'])"
    $taskExit = $LASTEXITCODE
    if ($taskExit -ne 0) { throw 'Fallo la prueba web del administrador. Revisa el informe local.' }
} finally {
    Pop-Location
    if ($driverProcess -and -not $driverProcess.HasExited) { Stop-Process -Id $driverProcess.Id -Force }
}
