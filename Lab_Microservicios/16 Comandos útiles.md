---
tags: [lab, comandos, cheatsheet, glab-s11, glab-s12, glab-s13, glab-s14, glab-s15, powershell, mysql, maven, git]
created: 2026-11-01
updated: 2026-11-27
---

# 16. Comandos útiles — GLAB-S11

> [!note] Chuleta de comandos usados durante el laboratorio. Ejecutar desde `C:\Users\lenovo\Downloads\microservicios` salvo que se indique.

---

## 16.1 Entorno y build

```powershell
# Verificar versiones
java -version                    # JDK 25.0.5
mvn -version                     # Maven 3.9.16
Get-Command mysql                # MySQL 8.4.9

# Compilar un servicio (perfil dev)
cd categoria-service
mvn -q -DskipTests package       # JAR en target/*-SNAPSHOT.jar

# Compilar todos (script)
.\run\start-all.ps1              # Build + start 7 servicios (dev)
.\run\start-all.ps1 -SkipBuild   # Solo start (jars ya compilados)
.\run\stop-all.ps1               # Mata procesos en puertos 8081-8087 y 9092-9098
```

---

## 16.2 MySQL (instancia local en `C:\Users\lenovo\AppData\Local\mysql-lab\data`)

```powershell
# Iniciar mysqld (ventana aparte o background)
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysqld.exe' `
  --basedir='C:\Program Files\MySQL\MySQL Server 8.4' `
  --datadir='C:\Users\lenovo\AppData\Local\mysql-lab\data' `
  --port=3306 --bind-address=127.0.0.1 --console

# Conectar como root (sin password)
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root -e "SHOW DATABASES;"

# Crear esquemas (dev + prod)
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root < sql\init-databases.sql

# Ver tablas de un servicio
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root -e "USE bd_categoria_dev; SHOW TABLES; DESCRIBE categoria; SELECT * FROM categoria;"

# Matar mysqld si se cuelga
Get-Process mysqld -ErrorAction SilentlyContinue | Stop-Process -Force
```

---

## 16.3 Levantar / probar servicios individualmente

```powershell
# Variables
$JAVA_HOME = "C:\Program Files\Microsoft\jdk-25.0.5.21-hotspot"
$JAR = "categoria-service\target\categoria-service-0.0.1-SNAPSHOT.jar"

# Perfil dev (puerto 8082)
& $JAVA_HOME\bin\java.exe -jar $JAR --spring.profiles.active=dev

# Perfil prod (puerto 9092, falla a propósito por host 'servidor')
& $JAVA_HOME\bin\java.exe -jar $JAR --spring.profiles.active=prod

# Health check rápido
Invoke-WebRequest http://localhost:8082/api/categorias -UseBasicParsing | Select-Object StatusCode
```

---

## 16.4 Pruebas HTTP (PowerShell)

```powershell
# GET listado
Invoke-RestMethod http://localhost:8081/api/clientes

# GET por ID
Invoke-RestMethod http://localhost:8081/api/clientes/1

# POST JSON (UTF-8 seguro)
$body = @{ nombre="Juan"; apellidos="Perez"; direccion="Av. X 1"; telefono="987654321"; nroDni="11111111"; estado="ACTIVO" } | ConvertTo-Json -Depth 3
Invoke-RestMethod -Uri http://localhost:8081/api/clientes -Method POST -ContentType 'application/json; charset=utf-8' -Body $body

# PUT actualizar
$body = @{ nombre="Juan Modificado"; apellidos="Perez"; direccion="Av. X 1"; telefono="987654321"; nroDni="11111111"; estado="ACTIVO" } | ConvertTo-Json
Invoke-RestMethod -Uri http://localhost:8081/api/clientes/1 -Method PUT -ContentType 'application/json' -Body $body

# DELETE
Invoke-RestMethod -Uri http://localhost:8081/api/clientes/1 -Method DELETE

# Probar 404
Invoke-WebRequest http://localhost:8081/api/clientes/99999 -UseBasicParsing
# (catch para ver status 404)

# Probar 400 (path no numérico)
Invoke-WebRequest http://localhost:8081/api/clientes/abc -UseBasicParsing

# Probar 409 (DNI duplicado)
$body = @{ nombre="X"; apellidos="Y"; direccion="Z"; telefono="900000000"; nroDni="12345678"; estado="ACTIVO" } | ConvertTo-Json
Invoke-WebRequest -Uri http://localhost:8081/api/clientes -Method POST -ContentType 'application/json' -Body $body
```

> [!tip] **JSON con `curl.exe` (evita escaping PowerShell)**
> ```powershell
> curl.exe -X POST http://localhost:8082/api/categorias `
>   -H "Content-Type: application/json" `
>   --data-binary "@postman\bodies\categoria-create.json"
> ```

---

## 16.5 Scripts de smoke test

```powershell
# Ejecutar suite completa (42 pruebas)
powershell -ExecutionPolicy Bypass -File .\run\smoke-test.ps1

# Ver resultados JSON generados
Get-Content .\run\smoke-results.json | ConvertFrom-Json | Format-Table Prueba, Metodo, Esperado, Obtenido, OK -AutoSize
```

---

## 16.6 Postman / Newman

```bash
# Instalar Newman (requiere Node.js)
npm install -g newman

# Ejecutar colección core
newman run postman/GLAB-S11-Microservicios.postman_collection.json `
  -e postman/environment-dev.json `
  --reporters cli,json `
  --reporter-json-export run/newman-core-results.json

# Ejecutar colección clínica
newman run postman/GLAB-S11-Clinica.postman_collection.json `
  -e postman/environment-dev.json
```

---

## 16.7 Git (commits locales, sin push)

```powershell
# Estado
git status --short

# Ver diff
git diff
git diff --staged

# Commit incremental
git add -A
git commit -m "feat: descripción del avance"

# Log compacto
git log --oneline -10

# Ver archivos rastreados
git ls-files
```

---

## 16.8 Obsidian Vault

```powershell
# Abrir vault (requiere Obsidian instalado)
start "C:\Users\lenovo\Downloads\microservicios\Lab_Microservicios\00 Índice (MOC).md"

# O desde Obsidian: File → Open vault → C:\Users\lenovo\Downloads\microservicios\Lab_Microservicios
```

---

## 16.9 Puertos y procesos

```powershell
# Ver qué escucha en puertos del lab
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -ge 8081 -and $_.LocalPort -le 8087 } | Select-Object LocalPort, OwningProcess
Get-NetTCPConnection -State Listen | Where-Object { $_.LocalPort -ge 9092 -and $_.LocalPort -le 9098 } | Select-Object LocalPort, OwningProcess

# Matar proceso por puerto
$pid = (Get-NetTCPConnection -LocalPort 8082 -State Listen).OwningProcess
Stop-Process -Id $pid -Force

# Ver procesos Java activos
Get-CimInstance Win32_Process -Filter "Name='java.exe'" | Select-Object ProcessId, CommandLine | Format-List
```

---

## 16.10 Logs

```powershell
# Ver logs de un servicio (últimas 50 líneas)
Get-Content .\run\logs\categoria-service.out.log -Tail 50
Get-Content .\run\logs\categoria-service.err.log -Tail 50

# Seguir log en tiempo real (PowerShell 7+)
Get-Content .\run\logs\cliente-service.out.log -Wait -Tail 20
```

---

## 16.11 Limpieza de datos de prueba (reset BD dev)

```powershell
@"
DELETE FROM bd_cita_dev.atencion WHERE id_cita IN (SELECT id_cita FROM bd_cita_dev.cita WHERE id_cita > 4);
DELETE FROM bd_cita_dev.cita WHERE id_cita > 4;
DELETE FROM bd_pedido_dev.detalle_pedido WHERE id_pedido > 1;
DELETE FROM bd_pedido_dev.pedido WHERE id_pedido > 1;
DELETE FROM bd_cliente_dev.cliente WHERE id > 2;
DELETE FROM bd_producto_dev.producto WHERE id > 3;
DELETE FROM bd_categoria_dev.categoria WHERE id > 3;
DELETE FROM bd_paciente_dev.paciente WHERE id_paciente > 2;
DELETE FROM bd_medico_dev.horario_medico WHERE id_horario > 1;
DELETE FROM bd_medico_dev.medico WHERE id_medico > 2;
DELETE FROM bd_medico_dev.especialidad WHERE id_especialidad > 2;
"@ | & 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root
```

---

## 16.12 Resilience4j / Actuator (si se habilita)

```powershell
# Ver estado CircuitBreaker (requiere actuator expuesto)
Invoke-RestMethod http://localhost:8083/actuator/circuitbreakers
Invoke-RestMethod http://localhost:8083/actuator/circuitbreakerevents
Invoke-RestMethod http://localhost:8083/actuator/health
```

---

## 16.13 Variables de entorno útiles

```powershell
# JAVA_HOME persistente (solo sesión actual)
$env:JAVA_HOME = "C:\Program Files\Microsoft\jdk-25.0.5.21-hotspot"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"

# Perfil Spring Boot por variable de entorno
$env:SPRING_PROFILES_ACTIVE = "dev"
# o prod
$env:SPRING_PROFILES_ACTIVE = "prod"
```

---

> [!check] **Todos los comandos probados en Windows 11 + PowerShell 5.1** — ajustar rutas si tu instalación difiere.

## Comandos GLAB-S12

### Arranque (Eureka primero)

```powershell
# Compila todo y levanta Eureka + 7 servicios en orden
powershell -ExecutionPolicy Bypass -File run\start-all.ps1

# Solo los 4 servicios base (sin clínica)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -CoreOnly

# Sin recompilar (jars ya construidos)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -SkipBuild

# Detener todo
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

> [!warning] Antes de compilar
> Detén los servicios: en Windows el jar en ejecución bloquea el `repackage` de Maven.

### Eureka

```powershell
Invoke-WebRequest http://localhost:8761/ -UseBasicParsing
Invoke-WebRequest http://localhost:8761/eureka/apps -Headers @{Accept='application/json'} -UseBasicParsing
Invoke-WebRequest http://localhost:8761/eureka/apps/PEDIDO-SERVICE -Headers @{Accept='application/json'} -UseBasicParsing
```

### OpenFeign / flujo

```powershell
curl.exe -s http://localhost:8083/api/productos
curl.exe -s http://localhost:8084/api/pedidos/1
curl.exe -s -X PUT http://localhost:8084/api/pedidos/1/atender
curl.exe -s -X PUT http://localhost:8084/api/pedidos/1/anular
```

### Enviar JSON con tildes (UTF-8 sin BOM)

```powershell
$dir = "$env:TEMP\s12"
[System.IO.File]::WriteAllText("$dir\cat.json", '{"nombre":"Tecnología","estado":"ACTIVO"}', (New-Object System.Text.UTF8Encoding($false)))
curl.exe -s -X POST http://localhost:8082/api/categorias -H "Content-Type: application/json; charset=utf-8" --data-binary "@$dir\cat.json"
```

### MySQL

```powershell
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root -e "SELECT VERSION();"
& 'C:\Program Files\MySQL\MySQL Server 8.4\bin\mysql.exe' -u root -e "SELECT table_schema,table_name,table_collation FROM information_schema.tables WHERE table_schema LIKE 'bd_%_dev';"
```

### Regresión

```powershell
powershell -ExecutionPolicy Bypass -File run\smoke-test.ps1
```

Enlaces: [[18 Eureka y service discovery]] · [[12 Pruebas HTTP]]


## Comandos GLAB-S13

### Arranque (Eureka → servicios → gateway)

```powershell
# Compila y levanta Eureka, los 7 servicios y el gateway (gateway al final)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1

# Solo los 4 servicios base + gateway (sin clínica)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -CoreOnly

# Sin gateway (util para comparar S12 vs S13)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -NoGateway

# Sin recompilar
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -SkipBuild

# Detener todo (incluye 8080)
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

### Build y arranque manual del gateway

```powershell
cd gateway-service
mvn -q -DskipTests package

$java = 'C:\Program Files\Microsoft\jdk-25.0.5.21-hotspot\bin\java.exe'
$jar  = (Resolve-Path 'target\gateway-service-0.0.1-SNAPSHOT.jar').Path
Start-Process -FilePath $java -ArgumentList '-jar', "`"$jar`"" `
  -RedirectStandardOutput ..\run\logs\gateway-service.out.log `
  -RedirectStandardError  ..\run\logs\gateway-service.err.log `
  -WindowStyle Hidden
```

> [!warning] Comillas obligatorias
> La ruta del proyecto contiene espacios. Sin comillas dobles alrededor de la variable `$jar`, el proceso falla con `Unable to access jarfile C:\Users\lenovo\Documents\Tecsup`.

### Probar por el gateway

```powershell
curl.exe -s http://localhost:8080/api/categorias
curl.exe -s http://localhost:8080/api/productos
curl.exe -s http://localhost:8080/api/clientes
curl.exe -s http://localhost:8080/api/pedidos/1

# Ruta inexistente → 404 del gateway
curl.exe -s -w "`nHTTP %{http_code}`n" http://localhost:8080/api/inexistente

# Discovery locator
curl.exe -s http://localhost:8080/categoria-service/api/categorias
```

### Rutas y actuator

```powershell
curl.exe -s http://localhost:8080/actuator/health
curl.exe -s http://localhost:8080/actuator/gateway/routes

# Solo ids de ruta
(Invoke-RestMethod http://localhost:8080/actuator/gateway/routes).route_id
```

> [!note] Requisito
> `/actuator/gateway/routes` solo responde si el YAML tiene `management.endpoint.gateway.access: READ_ONLY`.

### Logs del gateway

```powershell
Get-Content run\logs\gateway-service.out.log -Tail 80
Get-Content run\logs\gateway-service.err.log -Tail 40

# Enrutamiento y balanceo
Select-String -Path run\logs\gateway-service.out.log -Pattern 'Route matched|lb://|No servers available'
```

### Pruebas automatizadas

```powershell
# 42 pruebas por el gateway (incluye detener/reiniciar producto-service)
powershell -ExecutionPolicy Bypass -File run\gateway-test.ps1

# Colección Postman con Newman (carpetas 00-04, 06, 07 y 08)
powershell -ExecutionPolicy Bypass -File run\newman-s13.ps1

# Regresión S11/S12 contra puertos directos
powershell -ExecutionPolicy Bypass -File run\smoke-test.ps1
```

### Eureka

```powershell
Invoke-WebRequest http://localhost:8761/eureka/apps -Headers @{Accept='application/json'} -UseBasicParsing
(Invoke-RestMethod http://localhost:8761/eureka/apps -Headers @{Accept='application/json'}).applications.application.name
```

### UTF-8 por el gateway

```powershell
$f = "$env:TEMP\cat-utf8.json"
[System.IO.File]::WriteAllText($f, '{"nombre":"Tecnología","estado":"ACTIVO"}', ([System.Text.UTF8Encoding]::new($false)))
curl.exe -s -X POST http://localhost:8080/api/categorias -H "Content-Type: application/json; charset=utf-8" --data-binary "@$f"
```

Enlaces: [[24 gateway-service]] · [[12 Pruebas HTTP]]


## Comandos GLAB-S14

### Arranque (config-server → Eureka → servicios → gateway)

```powershell
# Compila con clean y levanta config-server (8888), Eureka, servicios y gateway
powershell -ExecutionPolicy Bypass -File run\start-all.ps1

# Detener todo (incluye 8888 y 9091)
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

> [!warning] Orden obligatorio
> `config-server` primero. Si se arranca un servicio sin Config Server y con `optional:` en la URI, arranca con valores locales y puede fallar después por falta de datasource.

### Config Server

```powershell
# Estado de cada servicio y perfil
curl.exe -s http://localhost:8888/categoria-service/default
curl.exe -s http://localhost:8888/producto-service/default
curl.exe -s http://localhost:8888/cliente-service/default
curl.exe -s http://localhost:8888/pedido-service/default

# Perfiles
curl.exe -s http://localhost:8888/producto-service/dev
curl.exe -s http://localhost:8888/producto-service/prod

# Qué configuración recibió un servicio
curl.exe -s http://localhost:8083/api/productos/mensaje
```

### `config-repo` local

```powershell
cd C:\Users\Usuario\Documents\config-repo
git status
git log --oneline
git add .
git commit -m "config: ..."
```

> [!tip] Cambio de mensaje y recarga
> Edita `mensaje.texto` en el YAML del servicio, haz commit y reinicia el servicio. No hay recarga en caliente sin actuator `refresh`.

### Actuator de resiliencia (perfil dev)

```powershell
# Circuit Breaker
curl.exe -s http://localhost:8083/actuator/circuitbreakers
curl.exe -s http://localhost:8083/actuator/circuitbreakerevents
curl.exe -s http://localhost:8084/actuator/circuitbreakers

# Retry
curl.exe -s http://localhost:8083/actuator/retries
curl.exe -s http://localhost:8083/actuator/retryevents

# Bulkhead
curl.exe -s http://localhost:8083/actuator/bulkheads
curl.exe -s http://localhost:8083/actuator/bulkheadevents

# Salud
curl.exe -s http://localhost:8083/actuator/health
```

### Provocar demoras (solo por línea de comandos)

```powershell
# Categoría lenta para Bulkhead (10 s)
java -jar categoria-service\target\categoria-service-0.0.1-SNAPSHOT.jar --simulacion.demora-ms=10000

# Cliente lento para Retry (5 s)
java -jar cliente-service\target\cliente-service-0.0.1-SNAPSHOT.jar --simulacion.demora-ms=5000

# Producto con timeout de lectura mayor que la demora del Bulkhead
java -jar producto-service\target\producto-service-0.0.1-SNAPSHOT.jar `
  --spring.cloud.openfeign.client.config.categoria-service.read-timeout=15000
```

> [!important] `simulacion.demora-ms` vale 0 por defecto
> No hay `Thread.sleep` fijo en el código: la demora existe solo cuando se pasa el argumento.

### Pruebas reproducibles

```powershell
# Config Server y perfiles
powershell -ExecutionPolicy Bypass -File scripts\s14-config-check.ps1

# Circuit Breaker producto → categoría (detiene y reinicia categoría)
powershell -ExecutionPolicy Bypass -File scripts\s14-cb-demo.ps1

# Retry con timeouts
powershell -ExecutionPolicy Bypass -File scripts\s14-retry-demo.ps1

# Bulkhead con 5 solicitudes concurrentes
powershell -ExecutionPolicy Bypass -File scripts\s14-bulkhead-demo.ps1
```

### JSON por archivo (evita problemas de quoting)

```powershell
[System.IO.File]::WriteAllText("$env:TEMP\producto.json",
  '{"nombre":"Mouse","precio":50,"stock":10,"categoriaId":1}',
  ([System.Text.UTF8Encoding]::new($false)))
curl.exe -s -X POST http://localhost:8083/api/productos `
  -H "Content-Type: application/json; charset=utf-8" --data-binary "@$env:TEMP\producto.json"
```

### Resiliencia por el gateway

```powershell
# Fallback de lectura a través del gateway
curl.exe -s -w "`nHTTP %{http_code} en %{time_total}s`n" http://localhost:8080/api/productos/1

# Escritura con dependencia caída → 503 JSON
curl.exe -s -X POST http://localhost:8080/api/productos `
  -H "Content-Type: application/json; charset=utf-8" --data-binary "@$env:TEMP\producto.json"
```

## GLAB-S15 — Observabilidad

### Arranque y parada

```powershell
# Servicios (MySQL portable en 3307 mientras MySQL84 ocupe 3306)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -DbPort 3307

# Solo los 4 servicios del catálogo + gateway (ahorra RAM)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -CoreOnly -DbPort 3307

# Prometheus (9090) + Grafana (3000)
powershell -ExecutionPolicy Bypass -File scripts\s15-start-observability.ps1

# Data source + dashboard por API
powershell -ExecutionPolicy Bypass -File scripts\s15-provision-grafana.ps1

# Detener observabilidad
powershell -ExecutionPolicy Bypass -File scripts\s15-stop-observability.ps1

# Detener todo
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

### Actuator

```powershell
# Índice, salud, catálogo y métrica concreta
curl.exe -s http://localhost:8083/actuator
curl.exe -s http://localhost:8083/actuator/health
curl.exe -s http://localhost:8083/actuator/metrics
curl.exe -s http://localhost:8083/actuator/metrics/http.server.requests

# Texto Prometheus
curl.exe -s http://localhost:8083/actuator/prometheus | Select-String '^jvm_memory_used_bytes'

# Circuit breakers de producto y pedido
curl.exe -s http://localhost:8083/actuator/circuitbreakers
curl.exe -s http://localhost:8084/actuator/circuitbreakers
```

### Prometheus

```powershell
# Estado
curl.exe -s http://localhost:9090/-/ready
curl.exe -s http://localhost:9090/api/v1/targets
curl.exe -s "http://localhost:9090/api/v1/query?query=up"

# PromQL directo por API
curl.exe -s "http://localhost:9090/api/v1/query?query=sum%20by%20(job)%20(rate(http_server_requests_seconds_count%5B1m%5D))"

# Vista web
Start-Process http://localhost:9090/targets
Start-Process "http://localhost:9090/graph?g0.expr=up&g0.tab=1"
```

### Grafana

```powershell
Start-Process http://localhost:3000          # admin / admin
# API con Basic auth
$auth = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('admin:admin'))
Invoke-RestMethod http://localhost:3000/api/health
Invoke-RestMethod http://localhost:3000/api/datasources/uid/prometheus-s15/health -Headers @{Authorization=$auth}
```

### Carga, falla y capturas

```powershell
# Carga real por el gateway
powershell -ExecutionPolicy Bypass -File scripts\s15-load.ps1 -Seconds 120

# Falla de categoría + capturas + recuperación
powershell -ExecutionPolicy Bypass -File scripts\s15-failure-demo.ps1 -DbPort 3307

# Capturas (requiere npm install una vez)
cd scripts\capturas
node s15-captures.mjs --phase=all
node s15-captures.mjs --phase=failure
node s15-captures.mjs --phase=recovery
```

### Regresión con MySQL en 3307

```powershell
$env:LAB_DB_PORT = '3307'
powershell -ExecutionPolicy Bypass -File run\smoke-test.ps1
powershell -ExecutionPolicy Bypass -File run\gateway-test.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-config-check.ps1
```

> [!tip] Tuberías y procesos en segundo plano
> Si un script reinicia un servicio Java, evita `powershell ... | Tee-Object`:
> el proceso hijo hereda el handle y la tubería no termina. Usa
> `cmd /c "powershell ... > salida.txt 2>&1"`.

Enlaces: [[26 Config Server]] · [[28 Resilience4j - Circuit Breaker]] · [[30 Resilience4j - Bulkhead]] · [[31 S14 - Evidencias]] · [[33 Actuator]] · [[35 Prometheus]] · [[36 Grafana]]
