# GLAB-S14 - Retry: pedido-service -> cliente-service.
#
# 1. Reinicia cliente-service con una demora simulada de 5 s.
# 2. Llama /api/pedidos/1. El read-timeout de Feign es 3 s, asi que cada
#    intento expira y Retry lo repite (maxAttempts=3, waitDuration=2s).
# 3. Muestra el fallback y el numero de intentos en el log.
# 4. Restaura cliente-service sin demora.
#
# Requisito: Eureka, cliente-producto, producto-service y pedido-service arriba.
# Uso: powershell -ExecutionPolicy Bypass -File scripts\s14-retry-demo.ps1

. (Join-Path $PSScriptRoot "_common.ps1")

$log = Join-Path $script:LogDir "pedido-service.out.log"
$url = "http://localhost:8084/api/pedidos/1"

Write-Host "[1/4] Reiniciando cliente-service con --simulacion.demora-ms=5000" -ForegroundColor Cyan
Stop-LabService "cliente-service"
Start-LabService "cliente-service" -ExtraArgs @("--simulacion.demora-ms=5000") | Out-Null
Start-Sleep -Seconds 14

Write-Host "[2/4] Llamando $url" -ForegroundColor Cyan
$before = if (Test-Path $log) { (Get-Content $log | Measure-Object -Line).Lines } else { 0 }
$sw = [Diagnostics.Stopwatch]::StartNew()
$body = curl.exe -s -w "`nHTTP=%{http_code}" $url
$sw.Stop()
Save-Evidence "retry-demo-respuesta.txt" $body
$body
Write-Host ("  tiempo total: {0:N2} s" -f $sw.Elapsed.TotalSeconds) -ForegroundColor Yellow

Write-Host "[3/4] Intentos registrados en el log" -ForegroundColor Cyan
$new = Get-Content $log | Select-Object -Skip $before
$attempts = @($new | Where-Object { $_ -match "Llamando a cliente-service" })
Write-Host ("  intentos: {0} (esperado 3)" -f $attempts.Count) -ForegroundColor Yellow
$attempts + @($new | Where-Object { $_ -match "Fallback ejecutado \(cliente\)" }) |
    Set-Content -Path (Join-Path $script:Assets "retry-demo-log.txt") -Encoding UTF8
$attempts | ForEach-Object { Write-Host "  $_" }

Write-Host "`n[4/4] Restaurando cliente-service" -ForegroundColor Cyan
Stop-LabService "cliente-service"
Start-LabService "cliente-service" | Out-Null
Start-Sleep -Seconds 14
1..12 | ForEach-Object { curl.exe -s -o NUL $url }
curl.exe -s $url

Write-Host "`nListo. El fallback debe decir 'Cliente temporal no disponible'." -ForegroundColor Green
