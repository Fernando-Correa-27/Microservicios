# GLAB-S14 - Verifica que Config Server entrega la configuracion de los 4 servicios
# para los perfiles default, dev y prod.
#
# Requisito: config-server levantado en 8888.
# Uso: powershell -ExecutionPolicy Bypass -File scripts\s14-config-check.ps1

. (Join-Path $PSScriptRoot "_common.ps1")

$services = @("categoria-service", "producto-service", "cliente-service", "pedido-service")
$profiles = @("default", "dev", "prod")

foreach ($svc in $services) {
    foreach ($profile in $profiles) {
        $url = "http://localhost:8888/$svc/$profile"
        $json = Get-HttpJson $url
        Save-Evidence "check-$svc-$profile.json" $json
        $ok = $json -match '"name"'
        $color = if ($ok) { "Green" } else { "Red" }
        Write-Host ("  {0,-18} {1,-8} {2}" -f $svc, $profile, $(if ($ok) { "OK" } else { "ERROR" })) -ForegroundColor $color
    }
}

Write-Host "`nConfig check terminado." -ForegroundColor Cyan
