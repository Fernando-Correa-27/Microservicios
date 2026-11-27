param(
    [string]$PrometheusHome = 'C:\Prometheus',
    [string]$GrafanaHome = 'C:\Grafana'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path $root 'run\logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

function Wait-Http([string]$Url, [int]$Seconds = 60) {
    for ($i = 0; $i -lt $Seconds; $i++) {
        try {
            $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 3
            if ($r.StatusCode -ge 200 -and $r.StatusCode -lt 400) { return $true }
        } catch { }
        Start-Sleep -Seconds 1
    }
    return $false
}

# --- Prometheus ---
if (-not (Test-NetConnection -ComputerName localhost -Port 9090 -WarningAction SilentlyContinue).TcpTestSucceeded) {
    if (-not (Test-Path (Join-Path $PrometheusHome 'prometheus.exe'))) {
        throw "No se encontro $PrometheusHome\prometheus.exe. Ejecuta la instalacion documentada en S15."
    }
    Copy-Item (Join-Path $root 'observabilidad\prometheus\prometheus.yml') (Join-Path $PrometheusHome 'prometheus.yml') -Force
    $args = @(
        "--config.file=`"$PrometheusHome\prometheus.yml`"",
        "--storage.tsdb.path=`"$PrometheusHome\data`""
    )
    Start-Process -FilePath (Join-Path $PrometheusHome 'prometheus.exe') -ArgumentList $args `
        -RedirectStandardOutput (Join-Path $logDir 'prometheus.out.log') `
        -RedirectStandardError (Join-Path $logDir 'prometheus.err.log') `
        -WindowStyle Hidden
    if (Wait-Http 'http://localhost:9090/-/ready' 60) { Write-Host 'Prometheus OK -> http://localhost:9090' }
    else { Write-Warning 'Prometheus no respondio en 60 s; revisa run\logs\prometheus.err.log' }
} else {
    Write-Host 'Prometheus ya estaba escuchando en 9090.'
}

# --- Grafana ---
if (-not (Test-NetConnection -ComputerName localhost -Port 3000 -WarningAction SilentlyContinue).TcpTestSucceeded) {
    $grafanaExe = Join-Path $GrafanaHome 'bin\grafana.exe'
    if (-not (Test-Path $grafanaExe)) {
        throw "No se encontro $grafanaExe. Ejecuta la instalacion documentada en S15."
    }
    $config = Join-Path $root 'observabilidad\grafana\grafana.ini'
    $args = @('server', '--homepath', "`"$GrafanaHome`"", '--config', "`"$config`"")
    Start-Process -FilePath $grafanaExe -ArgumentList $args -WorkingDirectory $GrafanaHome `
        -RedirectStandardOutput (Join-Path $logDir 'grafana.out.log') `
        -RedirectStandardError (Join-Path $logDir 'grafana.err.log') `
        -WindowStyle Hidden
    if (Wait-Http 'http://localhost:3000/api/health' 90) { Write-Host 'Grafana OK -> http://localhost:3000 (admin/admin)' }
    else { Write-Warning 'Grafana no respondio en 90 s; revisa run\logs\grafana.err.log' }
} else {
    Write-Host 'Grafana ya estaba escuchando en 3000.'
}

Write-Host ''
Write-Host 'Prometheus: http://localhost:9090/targets'
Write-Host 'Grafana   : http://localhost:3000'
