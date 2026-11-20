# GLAB-S14 - Circuit Breaker: producto-service -> categoria-service.
#
# 1. Comprueba la respuesta normal (categoria arriba).
# 2. Detiene categoria-service.
# 3. Llama /api/productos/1: el fallback debe devolver
#    "Categoria temporal no disponible" con HTTP 200.
# 4. Muestra el estado del circuito (OPEN).
# 5. Restaura categoria-service.
#
# Requisito: Eureka, categoria-producto y producto-service arriba.
# Uso: powershell -ExecutionPolicy Bypass -File scripts\s14-cb-demo.ps1

. (Join-Path $PSScriptRoot "_common.ps1")

$url = "http://localhost:8083/api/productos/1"

Write-Host "[1/5] Estado normal" -ForegroundColor Cyan
$normal = curl.exe -s -w "`nHTTP=%{http_code}" $url
Save-Evidence "cb-demo-normal.txt" $normal
$normal

Write-Host "`n[2/5] Deteniendo categoria-service" -ForegroundColor Cyan
Stop-LabService "categoria-service"

Write-Host "[3/5] Llamada con la dependencia caida (retry + fallback)" -ForegroundColor Cyan
$sw = [Diagnostics.Stopwatch]::StartNew()
$down = curl.exe -s -w "`nHTTP=%{http_code}" $url
$sw.Stop()
Save-Evidence "cb-demo-fallback.txt" $down
$down
Write-Host ("  tiempo: {0:N2} s" -f $sw.Elapsed.TotalSeconds) -ForegroundColor Yellow

Write-Host "`n[4/5] Estado del circuito (esperado OPEN)" -ForegroundColor Cyan
$state = Get-HttpJson "http://localhost:8083/actuator/circuitbreakers"
Save-Evidence "cb-demo-estado.json" $state
$state

Write-Host "`n[5/5] Restaurando categoria-service" -ForegroundColor Cyan
Start-LabService "categoria-service" | Out-Null
Start-Sleep -Seconds 12
1..12 | ForEach-Object { curl.exe -s -o NUL $url }
$final = Get-HttpJson "http://localhost:8083/actuator/circuitbreakers"
Save-Evidence "cb-demo-estado-final.json" $final
$final

Write-Host "`nListo. Compare cb-demo-estado.json (OPEN) con cb-demo-estado-final.json (CLOSED)." -ForegroundColor Green
