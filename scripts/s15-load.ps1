param(
    [int]$Seconds = 60,
    [string]$BaseUrl = 'http://localhost:8080'
)

$ErrorActionPreference = 'Continue'
$endpoints = @(
    '/api/categorias',
    '/api/productos',
    '/api/productos/1',
    '/api/clientes',
    '/api/pedidos',
    '/api/pedidos/1'
)

$ok = 0
$fail = 0
$end = (Get-Date).AddSeconds($Seconds)
Write-Host "Generando carga durante $Seconds s contra $BaseUrl ..."
while ((Get-Date) -lt $end) {
    foreach ($path in $endpoints) {
        try {
            $code = & curl.exe -s -o NUL -w '%{http_code}' "$BaseUrl$path"
            if ($code -match '^2') { $ok++ } else { $fail++ }
        } catch { $fail++ }
    }
    Start-Sleep -Milliseconds 250
}
Write-Host "Carga terminada: OK=$ok  no-2xx=$fail"
