param(
    [int]$DbPort = 3307,
    [switch]$SkipCaptures
)

# GLAB-S15 - Demostracion de falla y recuperacion:
#   1. detiene categoria-service
#   2. espera a que Prometheus marque el target DOWN
#   3. genera trafico (lecturas con fallback y escrituras 503) para abrir el circuito
#   4. toma capturas (Prometheus + Grafana) con la falla
#   5. reinicia categoria-service y confirma la recuperacion
# Ejecutar con los servicios y la observabilidad ya levantados.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$localEnv = Join-Path $root 'run\local-env.ps1'
if (Test-Path $localEnv) { . $localEnv }
$javaHome = Join-Path $root 'run\tools\jdk25\jdk-25.0.5.1+2'
if (-not (Test-Path (Join-Path $javaHome 'bin\java.exe'))) {
    $javaHome = 'C:\Program Files\Microsoft\jdk-25-0.5.21-hotspot'
}
$logDir = Join-Path $root 'run\logs'
$captureDir = Join-Path $root 'scripts\capturas'
$gateway = 'http://localhost:8080'
$prom = 'http://localhost:9090'
$producto = 'http://localhost:8083'

function Get-UpValue([string]$job) {
    try {
        $r = Invoke-RestMethod -Uri "$prom/api/v1/query?query=up%7Bjob%3D%22$job%22%7D" -TimeoutSec 10
        if ($r.data.result.Count -eq 0) { return $null }
        return [double]$r.data.result[0].value[1]
    } catch { return $null }
}

function Wait-Up([string]$job, [double]$expected, [int]$seconds = 90) {
    for ($i = 0; $i -lt $seconds; $i++) {
        $v = Get-UpValue $job
        if ($null -ne $v -and $v -eq $expected) { return $v }
        Start-Sleep -Seconds 1
    }
    return (Get-UpValue $job)
}

function Invoke-Node([string]$phase) {
    if ($SkipCaptures) { return }
    Push-Location $captureDir
    try {
        node s15-captures.mjs "--phase=$phase"
        if ($LASTEXITCODE -ne 0) { throw "Fallo la fase de capturas: $phase" }
    } finally { Pop-Location }
}

function Stop-Categoria {
    $conn = Get-NetTCPConnection -LocalPort 8082 -State Listen -ErrorAction SilentlyContinue
    if (-not $conn) { Write-Host 'categoria-service ya estaba detenido.'; return }
    $procId = ($conn | Select-Object -First 1).OwningProcess
    Stop-Process -Id $procId -Force
    Write-Host "categoria-service detenido (PID $procId)." -ForegroundColor Yellow
}

function Start-Categoria {
    $jar = Join-Path $root 'categoria-service\target\categoria-service-0.0.1-SNAPSHOT.jar'
    if (-not (Test-Path $jar)) { throw "No existe $jar. Ejecuta run\start-all.ps1 primero." }
    $url = "jdbc:mysql://localhost:$DbPort/bd_categoria_dev?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=America/Lima&characterEncoding=UTF-8"
    Start-Process -FilePath (Join-Path $javaHome 'bin\java.exe') `
        -ArgumentList '-jar', "`"$jar`"", "--spring.datasource.url=$url" `
        -RedirectStandardOutput (Join-Path $logDir 'categoria-service.out.log') `
        -RedirectStandardError (Join-Path $logDir 'categoria-service.err.log') `
        -WindowStyle Hidden
    for ($i = 0; $i -lt 180; $i++) {
        if ((Test-NetConnection -ComputerName localhost -Port 8082 -WarningAction SilentlyContinue).TcpTestSucceeded) {
            Write-Host 'categoria-service reiniciado en 8082.' -ForegroundColor Green
            return
        }
        Start-Sleep -Seconds 1
    }
    throw 'categoria-service no volvio a escuchar en 8082.'
}

Write-Host '== 1. Deteniendo categoria-service ==' -ForegroundColor Cyan
Stop-Categoria

Write-Host '== 2. Esperando target DOWN en Prometheus ==' -ForegroundColor Cyan
$v = Wait-Up 'categoria-service' 0 90
Write-Host ('up{job="categoria-service"} = ' + $v) -ForegroundColor $(if ($v -eq 0) { 'Yellow' } else { 'Red' })

Write-Host '== 3. Generando trafico con la falla ==' -ForegroundColor Cyan
$body = '{"nombre":"Producto S15 falla","precio":25.50,"stock":3,"categoriaId":1}'
$codes = @()
for ($i = 0; $i -lt 6; $i++) {
    $codes += & curl.exe -s -o NUL -w '%{http_code}' "$gateway/api/productos/1"
    $file = Join-Path $env:TEMP "s15-producto-$i.json"
    $body | Set-Content -Path $file -Encoding UTF8
    $codes += & curl.exe -s -o NUL -w '%{http_code}' -H 'Content-Type: application/json' --data-binary "@$file" "$gateway/api/productos"
    Start-Sleep -Milliseconds 400
}
Write-Host ("Codigos HTTP (lecturas/escrituras): {0}" -f ($codes -join ' '))
Write-Host 'Estado del circuit breaker en producto-service:' -ForegroundColor Cyan
curl.exe -s "$producto/actuator/circuitbreakers"

Write-Host '== 4. Capturas de la falla ==' -ForegroundColor Cyan
Invoke-Node 'failure'

Write-Host '== 5. Reiniciando categoria-service ==' -ForegroundColor Cyan
Start-Categoria
$v = Wait-Up 'categoria-service' 1 120
Write-Host ('up{job="categoria-service"} = ' + $v)

Write-Host 'Esperando recuperacion del circuito (HALF_OPEN -> CLOSED)...' -ForegroundColor Cyan
for ($i = 0; $i -lt 40; $i++) {
    $state = (curl.exe -s "$producto/actuator/circuitbreakers" | ConvertFrom-Json).circuitBreakers.categoriaService.state
    if ($i % 5 -eq 0) { Write-Host "  state=$state" }
    # Trafico suave para que el circuito pase de OPEN a HALF_OPEN y cierre.
    & curl.exe -s -o NUL "$gateway/api/productos/1"
    if ($state -eq 'CLOSED' -and $i -gt 2) { break }
    Start-Sleep -Seconds 2
}
Write-Host 'Estado final del circuit breaker:' -ForegroundColor Cyan
curl.exe -s "$producto/actuator/circuitbreakers"

Write-Host '== 6. Capturas de la recuperacion ==' -ForegroundColor Cyan
Invoke-Node 'recovery'

Write-Host 'Demostracion de falla y recuperacion completada.' -ForegroundColor Green
