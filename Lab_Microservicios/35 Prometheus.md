---
tags:
  - glab-s15
  - prometheus
  - promql
  - observabilidad
fecha: 2026-11-27
estado: completado
---

# 35. Prometheus

> [!abstract] Qué es
> Base de datos de **series temporales** y sistema de **scraping** con su propio
> lenguaje de consulta, **PromQL**. En S15 es el intermediario entre los
> `/actuator/prometheus` de los servicios y Grafana.

## Instalación (resumen)

| Dato | Valor |
|---|---|
| Versión | **3.16.0** |
| Fuente | GitHub oficial `prometheus/prometheus` (release `v3.16.0`) |
| Archivo | `prometheus-3.16.0.windows-amd64.zip` |
| SHA-256 | `89c03c2f24400fb58668440b6d7226f68564acda27d657e77acfbda42be32cb3` |
| Destino | `C:\Prometheus` |
| Puertos | `9090` (UI/API), scrape saliente a 8080–8084 |
| Datos | `C:\Prometheus\data` (TSDB) |

El detalle completo del registro de instalación está en
[[37 S15 - Registro de instalación]].

```powershell
# Verificación del hash contra el sha256sums.txt oficial
(Get-FileHash .\prometheus-3.16.0.windows-amd64.zip -Algorithm SHA256).Hash.ToLower()

# Arranque en segundo plano con logs a archivo
Start-Process C:\Prometheus\prometheus.exe `
  -ArgumentList '--config.file="C:\Prometheus\prometheus.yml"',
                '--storage.tsdb.path="C:\Prometheus\data"' `
  -RedirectStandardOutput run\logs\prometheus.out.log `
  -RedirectStandardError  run\logs\prometheus.err.log `
  -WindowStyle Hidden
```

`prometheus.exe --version` confirmó `3.16.0` y `promtool.exe` validó el YAML.

## `prometheus.yml` (la guía lo omite)

La guía solo dice "detener y volver a ejecutar", sin explicar qué configurar.
La copia versionada está en
`observabilidad/prometheus/prometheus.yml` y se copia a `C:\Prometheus`:

```yaml
global:
  scrape_interval: 5s
  evaluation_interval: 15s
  scrape_timeout: 4s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ["localhost:9090"]

  - job_name: gateway-service
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ["localhost:8080"]

  - job_name: cliente-service
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ["localhost:8081"]

  - job_name: categoria-service
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ["localhost:8082"]

  - job_name: producto-service
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ["localhost:8083"]

  - job_name: pedido-service
    metrics_path: /actuator/prometheus
    static_configs:
      - targets: ["localhost:8084"]
```

Claves:

- `scrape_interval: 5s`: frecuencia de recolección (la guía no la fija).
- `metrics_path`: por defecto Prometheus usa `/metrics`; aquí debe ser
  `/actuator/prometheus`.
- `scrape_timeout: 4s`: menor que el intervalo para no solapar scrapes.
- Un `job_name` por servicio: así las consultas pueden agrupar con `by (job)`.

> [!tip] Comprobar
> `http://localhost:9090/-/ready` → `Prometheus Server is Ready.`
> `http://localhost:9090/targets` → los 6 targets en **UP**.
> `http://localhost:9090/api/v1/targets` → JSON para scripts.

## PromQL básico usado

### 1. Estado de los targets

```promql
up
```

Una serie por target (`job`, `instance`); `1` = último scrape correcto,
`0` = fallo. Es la consulta más importante para alertar.

### 2. Peticiones por segundo

```promql
sum by (job) (rate(http_server_requests_seconds_count[1m]))
```

`rate()` calcula la variación por segundo de un contador en una ventana de 1 m.
**Solo se aplica a contadores**; necesita al menos 2 muestras (con scrape de 5 s
hay 12).

### 3. Latencia media

```promql
sum by (job) (rate(http_server_requests_seconds_sum[1m]))
/
clamp_min(sum by (job) (rate(http_server_requests_seconds_count[1m])), 1)
```

`_sum` acumula segundos; `_count` acumula llamadas. La división da **segundos
medios por petición**. `clamp_min(..., 1)` evita dividir por cero cuando no hay
tráfico (el panel mostraría `No data` en vez de `Inf`).

### 4. Memoria heap

```promql
sum by (job) (jvm_memory_used_bytes{area="heap"})
```

Suma Eden + Old + Survivor por servicio. Se expresa en bytes; Grafana lo muestra
como MiB.

### 5. Errores 5xx

```promql
sum by (job) (rate(http_server_requests_seconds_count{status=~"5.."}[1m]))
```

El matcher `=~"5.."` usa regex: cualquier status que empiece por 5. Durante la
falla de categoría, las escrituras a producto devolvieron **503** y aparecieron
en este panel (además del 503 del gateway).

### 6. Estado del circuit breaker

```promql
resilience4j_circuitbreaker_state{state=~"closed|open|half_open"}
```

Resilience4j exporta **una serie por estado** con valor `1` en el estado actual
y `0` en los demás (`disabled`, `forced_open`, `metrics_only` también existen;
se filtraron para no ensuciar el panel). Durante la prueba: `closed=0`,
`open=1`; tras reiniciar: `open=0`, `half_open=1`, luego `closed=1`.

### Consultas auxiliares útiles

```promql
# ¿Qué targets están caídos?
up == 0

# Top de endpoints por tráfico
topk(5, sum by (job, uri) (rate(http_server_requests_seconds_count[5m])))

# Porcentaje de errores
sum(rate(http_server_requests_seconds_count{status=~"5.."}[5m]))
/ sum(rate(http_server_requests_seconds_count[5m]))

# Peticiones concurrentes en curso
http_server_requests_active_seconds_active_count
```

## Resultados reales

| Consulta | Resultado observado |
|---|---|
| `up` | `prometheus=1`, `gateway=1`, `cliente=1`, `categoria=1`, `producto=1`, `pedido=1` |
| `rate(..._count[1m])` | Pico de ~13 req/s repartido entre gateway, producto y pedido durante la carga |
| Latencia media | 20–80 ms; pico de ~100 ms en la falla (timeouts/fallback) |
| Heap | 40–160 MiB por servicio |
| 5xx | 0 en régimen normal; ~0.10–0.13 req/s de 503 durante la falla |
| CB | `closed=1` normal; `open=1` con categoría caída; `closed=1` tras recuperar |

> [!note] Carga real
> `scripts/s15-load.ps1 -Seconds 120` hizo **1536 peticiones** por el gateway
> (0 respuestas no-2xx) recorriendo categorías, productos, clientes y pedidos.

## Operación

```powershell
# Iniciar Prometheus + Grafana
powershell -ExecutionPolicy Bypass -File scripts\s15-start-observability.ps1

# Detener ambos (por puerto)
powershell -ExecutionPolicy Bypass -File scripts\s15-stop-observability.ps1
```

Los logs quedan en `run\logs\prometheus.out.log` y `prometheus.err.log`.

> [!warning] Persistencia
> El TSDB vive en `C:\Prometheus\data`. Si se borra, se pierde el histórico. El
> zip no registra un servicio de Windows; el arranque es manual/por script.

## Evidencias

- [[S15-04-prometheus-targets-up.png]]
- [[S15-04-prometheus-query-up.png]]
- [[S15-04-prometheus-query-http.png]]
- [[S15-06-prometheus-target-down.png]]

Enlaces: [[34 Micrometer y Prometheus]] · [[36 Grafana]] · [[37 S15 - Registro de instalación]]
