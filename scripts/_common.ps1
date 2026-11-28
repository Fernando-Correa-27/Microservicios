# Helpers compartidos por los scripts de GLAB-S14.
# Uso: . (Join-Path $PSScriptRoot "_common.ps1")

$ErrorActionPreference = "Stop"

$script:Root = Split-Path -Parent $PSScriptRoot
$script:LogDir = Join-Path $script:Root "run\logs"
$script:Assets = Join-Path $script:Root "Lab_Microservicios\assets\s14"

$portableJavaHome = Join-Path $script:Root "run\tools\jdk25\jdk-25.0.5.1+2"
$script:JavaHome = if (Test-Path (Join-Path $portableJavaHome "bin\java.exe")) {
    $portableJavaHome
} else {
    "C:\Program Files\Microsoft\jdk-25.0.5.21-hotspot"
}

New-Item -ItemType Directory -Force -Path $script:LogDir | Out-Null
New-Item -ItemType Directory -Force -Path $script:Assets | Out-Null

function Get-ServicePort {
    param([string]$Name)
    switch ($Name) {
        "config-server"    { 8888 }
        "eureka-server"    { 8761 }
        "gateway-service"  { 8080 }
        "cliente-service"  { 8081 }
        "categoria-service"{ 8082 }
        "producto-service" { 8083 }
        "pedido-service"   { 8084 }
        default            { throw "Servicio desconocido: $Name" }
    }
}

# GLAB-S15: si LAB_DB_PORT esta definido (p. ej. 3307 porque el servicio MySQL84
# ocupa 3306), los reinicios de los scripts usan ese puerto. Sin la variable,
# todo sigue apuntando a la configuracion de S11-S14 (3306).
function Get-DbOverrideArgs {
    param([string]$Name)
    if (-not $env:LAB_DB_PORT) { return @() }
    $db = $Name -replace '-service$', ''
    $url = "jdbc:mysql://localhost:$($env:LAB_DB_PORT)/bd_${db}_dev?useSSL=false&allowPublicKeyRetrieval=true&serverTimezone=America/Lima&characterEncoding=UTF-8"
    return @("--spring.datasource.url=$url")
}

function Wait-Port {
    param([int]$Port, [int]$Seconds = 120)
    for ($i = 0; $i -lt ($Seconds * 2); $i++) {
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $client.Connect("127.0.0.1", $Port)
            $client.Close()
            $client.Dispose()
            return $true
        } catch {
            Start-Sleep -Milliseconds 500
        } finally {
            if ($client) { $client.Dispose() }
        }
    }
    return $false
}

function Start-LabService {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string[]]$ExtraArgs = @()
    )
    $port = Get-ServicePort $Name
    $jar = Join-Path $script:Root "$Name\target\$Name-0.0.1-SNAPSHOT.jar"
    if (-not (Test-Path $jar)) {
        throw "No existe $jar. Ejecute 'mvn -f $Name\pom.xml clean package -DskipTests'."
    }
    Start-Process -FilePath "$script:JavaHome\bin\java.exe" `
        -ArgumentList (@("-jar", "`"$jar`"") + (Get-DbOverrideArgs $Name) + $ExtraArgs) `
        -RedirectStandardOutput (Join-Path $script:LogDir "$Name.out.log") `
        -RedirectStandardError  (Join-Path $script:LogDir "$Name.err.log") `
        -WindowStyle Hidden
    if (-not (Wait-Port $port 240)) { throw "$Name no levanto en el puerto $port" }
    return $port
}

function Stop-LabService {
    param([Parameter(Mandatory)][string]$Name)
    $port = Get-ServicePort $Name
    $conn = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
    if ($conn) {
        Stop-Process -Id $conn.OwningProcess -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
}

function Get-HttpJson {
    param([string]$Url)
    return (curl.exe -s $Url)
}

function Save-Evidence {
    param([string]$Name, [string]$Content)
    $path = Join-Path $script:Assets $Name
    Set-Content -Path $path -Value $Content -Encoding UTF8
    Write-Host "  evidencia -> $path" -ForegroundColor DarkGray
}

function Show-CircuitBreakers {
    param([int]$Port)
    Write-Host (Get-HttpJson "http://localhost:$Port/actuator/circuitbreakers") -ForegroundColor Yellow
}
