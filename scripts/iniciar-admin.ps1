# Ejecuta el panel web del administrador en modo desarrollo (Chrome).
# El backend (gateway en 8080) debe estar levantado con Docker.
# Para la version compilada usar el contenedor admin-web: http://localhost:8090
param(
    [string]$Device = 'chrome',
    [string]$ApiHost = 'http://localhost:8080'
)
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'mobile-env.ps1')
$configFile = Join-Path $taskRoot 'config/flutter.local.json'
$defineArgs = @("--dart-define=API_HOST=$ApiHost")
if (Test-Path -LiteralPath $configFile) {
    $defineArgs += '--dart-define-from-file=../config/flutter.local.json'
}
Push-Location (Join-Path $taskRoot 'alumvid_admin_web')
try {
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'No se resolvieron las dependencias.' }
    & flutter run -d $Device --web-port=7357 @defineArgs
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo iniciar el panel web del administrador.' }
} finally { Pop-Location }
