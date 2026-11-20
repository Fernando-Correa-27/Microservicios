# GLAB-S14 - Bulkhead: pedido-service -> producto-service.
#
# 1. Reinicia producto-service con una demora simulada de 10 s.
# 2. Lanza 5 solicitudes concurrentes a /api/pedidos/1.
# 3. Con maxConcurrentCalls=2 y maxWaitDuration=1s, solo 2 pasan y 3 reciben
#    el fallback ("Producto temporal no disponible").
# 4. Muestra los eventos del bulkhead y restaura producto-service.
#
# Requisito: Eureka, cliente-producto, producto-service y pedido-service arriba.
# Uso: powershell -ExecutionPolicy Bypass -File scripts\s14-bulkhead-demo.ps1

. (Join-Path $PSScriptRoot "_common.ps1")
Add-Type -AssemblyName System.Net.Http

$url = "http://localhost:8084/api/pedidos/1"

Write-Host "[1/4] Reiniciando producto-service con --simulacion.demora-ms=10000" -ForegroundColor Cyan
Stop-LabService "producto-service"
Start-LabService "producto-service" -ExtraArgs @("--simulacion.demora-ms=10000") | Out-Null
Start-Sleep -Seconds 14

Write-Host "[2/4] Lanzando 5 solicitudes concurrentes" -ForegroundColor Cyan
$client = New-Object System.Net.Http.HttpClient
$client.Timeout = [TimeSpan]::FromSeconds(60)
$sw = [Diagnostics.Stopwatch]::StartNew()
$tasks = @()
1..5 | ForEach-Object { $tasks += $client.GetAsync($url) }
[System.Threading.Tasks.Task]::WaitAll($tasks)
$sw.Stop()

Write-Host "[3/4] Resultados" -ForegroundColor Cyan
$i = 0
$lines = @()
foreach ($task in $tasks) {
    $i++
    $resp = $task.Result
    $body = $resp.Content.ReadAsStringAsync().Result
    Save-Evidence "bh-demo-body-$i.json" $body
    $nombre = ($body | ConvertFrom-Json).producto.nombre
    $lines += ("req {0}: HTTP {1} | producto={2}" -f $i, [int]$resp.StatusCode, $nombre)
}
$lines | ForEach-Object { Write-Host "  $_" }
Write-Host ("  tiempo total: {0:N2} s" -f $sw.Elapsed.TotalSeconds) -ForegroundColor Yellow
$lines | Set-Content -Path (Join-Path $script:Assets "bh-demo-resultados.txt") -Encoding UTF8

$eventos = Get-HttpJson "http://localhost:8084/actuator/bulkheadevents"
Save-Evidence "bh-demo-eventos.json" $eventos
Write-Host "  eventos -> $script:Assets\bh-demo-eventos.json" -ForegroundColor DarkGray

Write-Host "`n[4/4] Restaurando producto-service" -ForegroundColor Cyan
Stop-LabService "producto-service"
Start-LabService "producto-service" | Out-Null
Start-Sleep -Seconds 14
1..12 | ForEach-Object { curl.exe -s -o NUL $url }
curl.exe -s $url

Write-Host "`nListo. Deben verse 2 peticiones reales y 3 con fallback." -ForegroundColor Green
