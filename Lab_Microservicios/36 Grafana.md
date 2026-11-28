---
tags:
  - glab-s15
  - grafana
  - dashboards
  - observabilidad
fecha: 2026-11-27
estado: completado
---

# 36. Grafana

> [!abstract] Qué es
> Plataforma de visualización y alertado. Se conecta a Prometheus como **data
> source** y consulta con PromQL. En S15 sirve el dashboard
> **"Microservicios Tecsup"** con 6 paneles.

## Instalación (resumen)

| Dato | Valor |
|---|---|
| Versión | **13.3.2** (build `bd75498687`) |
| Fuente | `https://dl.grafana.com/oss/release/grafana-13.3.2.windows-amd64.zip` |
| SHA-256 | `29137867c59d769b256959b264ee82e02b11cf87e44403bc58ebd2f230302319` |
| Destino | `C:\Grafana` |
| Ejecutable | `C:\Grafana\bin\grafana.exe` |
| Puerto | `3000` |
| Usuario | `admin` / `admin` (laboratorio) |
| Datos | `C:\Grafana\data` |

Se usó el **zip standalone** (no el MSI) para no requerir administrador ni UAC.

```powershell
# Arranque en segundo plano
Start-Process C:\Grafana\bin\grafana.exe `
  -ArgumentList 'server', '--homepath', 'C:\Grafana',
                '--config', 'C:\Users\Usuario\Documents\Microservicios\observabilidad\grafana\grafana.ini' `
  -RedirectStandardOutput run\logs\grafana.out.log `
  -RedirectStandardError  run\logs\grafana.err.log `
  -WorkingDirectory C:\Grafana -WindowStyle Hidden
```

`grafana.ini` fija `http_port = 3000`, `admin_user = admin`, desactiva el envío
de analíticas y el chequeo de actualizaciones.

> [!note] Primer inicio
> Grafana 13 pide cambiar la contraseña inicial aunque
> `disable_initial_password_change = true` esté puesto. En la automatización se
> pulsa **Skip**; la contraseña se mantiene en `admin` solo para el laboratorio.
> En un entorno real: cambiarla y no versionarla (usar `GRAFANA_ADMIN_PASSWORD`
> o un secret manager).

## Data source Prometheus

Creado con la **API HTTP** para que sea reproducible
(`scripts/s15-provision-grafana.ps1`):

```powershell
$auth = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('admin:admin'))
$ds = @{
  name='Prometheus'; uid='prometheus-s15'; type='prometheus'
  access='proxy'; url='http://localhost:9090'; isDefault=$true
  jsonData=@{ timeInterval='5s'; httpMethod='POST' }
} | ConvertTo-Json -Depth 5
Invoke-RestMethod -Uri 'http://localhost:3000/api/datasources' -Method Post `
  -Headers @{Authorization=$auth; 'Content-Type'='application/json'} -Body $ds
```

| Campo | Valor |
|---|---|
| Nombre | `Prometheus` |
| UID | `prometheus-s15` (lo referencian los paneles) |
| Tipo | `prometheus` |
| URL | `http://localhost:9090` |
| Access | `proxy` (Grafana consulta del lado servidor; evita CORS) |
| Scrape interval | `5s` (coincide con Prometheus) |
| Default | Sí |

Verificación (equivale a **Save & test**):

```powershell
Invoke-RestMethod 'http://localhost:3000/api/datasources/uid/prometheus-s15/health' `
  -Headers @{Authorization=$auth}
# status: OK — "Successfully queried the Prometheus API."
```

## Dashboard "Microservicios Tecsup"

- UID: `microservicios-tecsup-s15`
- JSON versionado: `observabilidad/grafana/dashboard-microservicios.json`
- Importación: `POST /api/dashboards/db` con `overwrite: true`
- Refresco: `5s`, rango por defecto: últimos 15 minutos
- 6 paneles, todos con métricas que existen realmente

| # | Panel | Tipo | Consulta | Unidad |
|---|---|---|---|---|
| 1 | Estado de los servicios (up) | Stat | `up` (instantánea) + value mappings UP/DOWN | — |
| 2 | Peticiones HTTP por segundo | Time series | `sum by (job) (rate(http_server_requests_seconds_count[1m]))` | req/s |
| 3 | Latencia media HTTP (s) | Time series | `sum by (job)(rate(..._sum[1m])) / clamp_min(sum by (job)(rate(..._count[1m])),1)` | s |
| 4 | Memoria JVM heap usada | Time series | `sum by (job) (jvm_memory_used_bytes{area="heap"})` | bytes |
| 5 | Errores HTTP 5xx por segundo | Time series | `sum by (job) (rate(http_server_requests_seconds_count{status=~"5.."}[1m]))` | req/s |
| 6 | Estado del circuit breaker | Time series | `resilience4j_circuitbreaker_state{state=~"closed\|open\|half_open"}` | short |

Detalles de diseño:

- El panel 1 usa **instant = true** y `lastNotNull`: muestra el último valor, no
  una línea. Los *value mappings* convierten `1 → UP` (verde) y `0 → DOWN` (rojo).
- Los paneles 2–6 son series temporales; leyendas `{{job}}` y, en el 6,
  `{{job}} / {{name}} / {{state}}`.
- `clamp_min(..., 1)` en latencia evita `Inf` cuando no hay tráfico.
- El panel 5 puede mostrar **"No data"** si no hubo errores: es correcto, no es
  un panel roto. Durante la falla sí aparecieron los 503.

> [!tip] Importar el dashboard a mano
> Grafana → Dashboards → **New → Import** → subir
> `observabilidad/grafana/dashboard-microservicios.json` → seleccionar el data
> source `Prometheus` → Import. El script de provisioning hace lo mismo por API.

## Lo que se ve en el dashboard

- **Normal:** 6 servicios en verde, tráfico estable, latencia de decenas de ms,
  heap creciente y GC en dientes de sierra, 5xx sin datos, circuit breaker
  `closed`.
- **Falla de categoría:** el panel 1 muestra `categoria-service` en rojo
  (`DOWN`); el 5xx se llena con los 503 de escritura; el panel 6 pasa de
  `closed` a `open`.
- **Tras reiniciar:** `categoria-service` vuelve a verde y el circuito pasa por
  `half_open` y termina en `closed`.

## Operación

```powershell
# Levantar Prometheus + Grafana (idempotente)
powershell -ExecutionPolicy Bypass -File scripts\s15-start-observability.ps1

# Recrear data source + dashboard
powershell -ExecutionPolicy Bypass -File scripts\s15-provision-grafana.ps1

# Regenerar capturas del dashboard
cd scripts\capturas
node s15-captures.mjs --phase=grafana
```

## Evidencias

- [[S15-05-grafana-home.png]]
- [[S15-05-grafana-datasource-save-test.png]]
- [[S15-05-grafana-dashboard.png]]
- [[S15-06-grafana-dashboard-falla.png]]
- [[S15-07-grafana-dashboard-recuperado.png]]

Enlaces: [[35 Prometheus]] · [[37 S15 - Registro de instalación]] · [[38 S15 - Pruebas y capturas]]
