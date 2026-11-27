param(
    [string]$GrafanaUrl = 'http://localhost:3000',
    [string]$AdminUser = 'admin',
    # GLAB-S15: por defecto la contrasena del laboratorio (admin/admin).
    # Se puede sobreescribir con la variable de entorno GRAFANA_ADMIN_PASSWORD.
    [string]$AdminPassword = $(if ($env:GRAFANA_ADMIN_PASSWORD) { $env:GRAFANA_ADMIN_PASSWORD } else { 'admin' })
)

# Crea (o actualiza) el data source Prometheus y el dashboard "Microservicios Tecsup"
# usando la API HTTP de Grafana, de modo que la configuracion sea reproducible.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pair = "${AdminUser}:${AdminPassword}"
$auth = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($pair))
$headers = @{ Authorization = $auth; 'Content-Type' = 'application/json' }

function Wait-Grafana([int]$Seconds = 90) {
    for ($i = 0; $i -lt $Seconds; $i++) {
        try {
            $r = Invoke-RestMethod -Uri "$GrafanaUrl/api/health" -TimeoutSec 3
            if ($r.database -eq 'ok') { return $true }
        } catch { }
        Start-Sleep -Seconds 1
    }
    return $false
}

if (-not (Wait-Grafana 90)) {
    throw "Grafana no responde en $GrafanaUrl. Ejecuta scripts\s15-start-observability.ps1."
}
Write-Host "Grafana OK en $GrafanaUrl" -ForegroundColor Green

$datasource = @{
    name      = 'Prometheus'
    uid       = 'prometheus-s15'
    type      = 'prometheus'
    access    = 'proxy'
    url       = 'http://localhost:9090'
    isDefault = $true
    editable  = $true
    jsonData  = @{ timeInterval = '5s'; httpMethod = 'POST' }
} | ConvertTo-Json -Depth 6

$existing = $null
try {
    $existing = Invoke-RestMethod -Uri "$GrafanaUrl/api/datasources/uid/prometheus-s15" -Headers $headers -TimeoutSec 10
} catch { $existing = $null }

if ($existing) {
    Invoke-RestMethod -Uri "$GrafanaUrl/api/datasources/uid/prometheus-s15" -Method Put -Headers $headers -Body $datasource -TimeoutSec 20 | Out-Null
    Write-Host 'Data source Prometheus actualizado (uid=prometheus-s15).' -ForegroundColor Green
} else {
    Invoke-RestMethod -Uri "$GrafanaUrl/api/datasources" -Method Post -Headers $headers -Body $datasource -TimeoutSec 20 | Out-Null
    Write-Host 'Data source Prometheus creado (uid=prometheus-s15).' -ForegroundColor Green
}

# Verifica el data source con el mismo endpoint que usa el boton "Save & test".
$test = Invoke-RestMethod -Uri "$GrafanaUrl/api/datasources/uid/prometheus-s15/health" -Headers $headers -TimeoutSec 30
Write-Host ("Data source health: {0} - {1}" -f $test.status, $test.message) -ForegroundColor Green

$dashboardPath = Join-Path $root 'observabilidad\grafana\dashboard-microservicios.json'
$dashboard = Get-Content $dashboardPath -Raw | ConvertFrom-Json
$payload = @{
    dashboard = $dashboard
    overwrite = $true
    folderId  = 0
    message   = 'GLAB-S15 dashboard de observabilidad'
} | ConvertTo-Json -Depth 50

$result = Invoke-RestMethod -Uri "$GrafanaUrl/api/dashboards/db" -Method Post -Headers $headers -Body $payload -TimeoutSec 30
Write-Host ("Dashboard importado: {0} (version {1}) -> {2}{3}" -f $result.slug, $result.version, $GrafanaUrl, $result.url) -ForegroundColor Green
