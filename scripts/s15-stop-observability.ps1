param()

$ErrorActionPreference = 'Continue'

foreach ($port in 9090, 3000) {
    $conn = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
    if ($conn) {
        $procId = ($conn | Select-Object -First 1).OwningProcess
        try {
            Stop-Process -Id $procId -Force -ErrorAction Stop
            Write-Host "Detenido proceso $procId en puerto $port."
        } catch {
            Write-Warning "No se pudo detener el proceso $procId del puerto $port`: $($_.Exception.Message)"
        }
    } else {
        Write-Host "Puerto $port ya estaba libre."
    }
}
