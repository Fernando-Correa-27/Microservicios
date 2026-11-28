---
tags:
  - glab-s15
  - evidencias
  - pruebas
  - capturas
  - microservicios
fecha: 2026-11-27
estado: completado
---

# 38. S15 — Pruebas y capturas

> [!abstract] Cómo leer esta nota
> Todas las capturas se generaron contra los servicios **reales** con Playwright
> (Chromium de Chrome) y viewport 1400×900 (los dashboards, 1400×1250 para que
> entren los 6 paneles). Están en
> `Lab_Microservicios/attachments/S15/`. Cada imagen se abre con `![[...]]` y
> lleva una leyenda de lo que demuestra.

## Reproducir

```powershell
# 1) Servicios (MySQL portable en 3307 durante S15)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -DbPort 3307

# 2) Prometheus + Grafana
powershell -ExecutionPolicy Bypass -File scripts\s15-start-observability.ps1
powershell -ExecutionPolicy Bypass -File scripts\s15-provision-grafana.ps1

# 3) Carga real por el gateway (1536 peticiones en 120 s)
powershell -ExecutionPolicy Bypass -File scripts\s15-load.ps1 -Seconds 120

# 4) Capturas base + Prometheus + Grafana
cd scripts\capturas
npm install            # solo la primera vez (playwright-core)
node s15-captures.mjs --phase=all

# 5) Falla y recuperación (detiene/reinicia categoría y captura)
powershell -ExecutionPolicy Bypass -File scripts\s15-failure-demo.ps1 -DbPort 3307
```

## Resultados de las pruebas

### Actuator y Prometheus (8 servicios × 4 endpoints)

| Servicio | `/actuator` | `/actuator/health` | `/actuator/metrics` | `/actuator/prometheus` | Tamaño |
|---|---|---|---|---|---|
| cliente (8081) | 200 | 200 | 200 | 200 | 16 945 B |
| categoria (8082) | 200 | 200 | 200 | 200 | 17 580 B |
| producto (8083) | 200 | 200 | 200 | 200 | 22 853 B |
| pedido (8084) | 200 | 200 | 200 | 200 | 32 563 B |
| gateway (8080) | 200 | 200 | 200 | 200 | 68 588 B |

Producto-service listó **75 métricas** en `/actuator/metrics`. El health de
producto incluyó `db`, `clientConfigServer`, `discoveryComposite`,
`circuitBreakers`, `diskSpace`, `ping`, `refreshScope` y `ssl`.

### Circuit breakers

```text
producto → categoriaService : CLOSED (0 fallos de 5 llamadas)
pedido   → clienteService   : CLOSED
pedido   → productoService  : CLOSED
```

Durante la falla, producto llegó a:

```json
{"categoriaService":{"bufferedCalls":5,"failedCalls":3,"failureRate":"60.0%",
 "failureRateThreshold":"50.0%","notPermittedCalls":11,"state":"OPEN"}}
```

Tras reiniciar categoría volvió a `CLOSED` con `failedCalls: 0`.

### Carga real

```text
Generando carga durante 120 s contra http://localhost:8080 ...
Carga terminada: OK=1536  no-2xx=0
```

### Regresión S11–S14 (ejecutada después de S15)

| Prueba | Comando | Resultado |
|---|---|---|
| Smoke S11 (7 servicios) | `run\smoke-test.ps1` | **47/47** |
| Gateway S13 (CRUD, 4xx, UTF-8, locator, caída) | `run\gateway-test.ps1` | **42/42** |
| Config Server (4 servicios × 3 perfiles) | `scripts\s14-config-check.ps1` | **12/12** |
| Circuit Breaker | `scripts\s14-cb-demo.ps1` | `OPEN` → `CLOSED` |
| Retry | `scripts\s14-retry-demo.ps1` | 3 intentos, 13.11 s, fallback |
| Bulkhead | `scripts\s14-bulkhead-demo.ps1` | 2 reales + 3 fallback (10.45 s) |

### Secuencia de la falla (Parte 5)

| Paso | Observación |
|---|---|
| Detener `categoria-service` | PID terminado; el puerto 8082 deja de escuchar |
| Prometheus (≤ 10 s) | `up{job="categoria-service"} = 0`, target **DOWN** |
| Lecturas `GET /api/productos/1` | **200** con fallback "Categoría temporal no disponible" |
| Escrituras `POST /api/productos` | **503** controlado (sin fallback) |
| Circuit breaker | `OPEN` con `failedCalls=3`, `failureRate=60%`, `notPermittedCalls=11` |
| Reinicio de categoría | `up = 1`; el circuito pasa `OPEN → HALF_OPEN → CLOSED` |
| Dashboard | `categoria-service` de rojo a verde; 5xx baja a 0 |

---

## 1–2. Actuator y `/actuator/prometheus` por servicio

### producto-service (8083)

> Base del laboratorio: aquí se hizo primero el Lab 01.

![[S15-01-producto-actuator.png]]

*Índice `/actuator`: lista todos los endpoints expuestos (bulkheads, circuitbreakers, env, metrics, prometheus, etc.). Demuestra que `include: "*"` está activo.*

![[S15-01-producto-health.png]]

*`/actuator/health` con `show-details: always`: `db`, `clientConfigServer`, `discoveryComposite`, `circuitBreakers`, `diskSpace`, todos UP.*

![[S15-01-producto-metrics.png]]

*`/actuator/metrics`: catálogo de métricas disponibles (75 en producto).*

![[S15-02-producto-prometheus.png]]

*`/actuator/prometheus`: texto en formato Prometheus con métricas JVM, HTTP y Resilience4j (vista recortada a 55 líneas; el archivo completo pesa ~22 KB).*

### cliente-service (8081)

![[S15-01-cliente-actuator.png]]

*Actuator activo en cliente-service.*

![[S15-01-cliente-health.png]]

*Health con componentes de BD, Config Server y Eureka.*

![[S15-01-cliente-metrics.png]]

*Métricas disponibles en cliente-service.*

![[S15-02-cliente-prometheus.png]]

*Endpoint Prometheus de cliente-service (~17 KB).*

### categoria-service (8082)

![[S15-01-categoria-actuator.png]]

*Actuator activo en categoria-service.*

![[S15-01-categoria-health.png]]

*Health de categoría con su BD y registro en Eureka.*

![[S15-01-categoria-metrics.png]]

*Métricas disponibles en categoría.*

![[S15-02-categoria-prometheus.png]]

*Endpoint Prometheus de categoría; incluye `http_server_requests_seconds_*`.*

### pedido-service (8084)

![[S15-01-pedido-actuator.png]]

*Actuator activo en pedido-service.*

![[S15-01-pedido-health.png]]

*Health con dos circuit breakers (`clienteService`, `productoService`).*

![[S15-01-pedido-metrics.png]]

*Métricas disponibles en pedido-service.*

![[S15-02-pedido-prometheus.png]]

*Endpoint Prometheus de pedido (~32 KB).*

### 3. Métrica concreta y circuit breakers

![[S15-03-producto-metrica-http.png]]

*`/actuator/metrics/http.server.requests`: la métrica HTTP existe y tiene valor (COUNT/TOTAL_TIME).*

![[S15-03-producto-circuitbreakers.png]]

*`/actuator/circuitbreakers` de producto: `categoriaService` en CLOSED con sus contadores.*

![[S15-03-pedido-circuitbreakers.png]]

*`/actuator/circuitbreakers` de pedido: `clienteService` y `productoService` en CLOSED.*

---

## 4. Prometheus

![[S15-04-prometheus-targets-up.png]]

*`/targets`: los 6 jobs (categoria, cliente, gateway, pedido, producto, prometheus) en **UP**, con el endpoint `/actuator/prometheus` y el job correcto.*

![[S15-04-prometheus-query-up.png]]

*Consulta `up` en la pestaña Table: una serie por job, todas con valor 1.*

![[S15-04-prometheus-query-http.png]]

*Consulta `sum by (job) (rate(http_server_requests_seconds_count[1m]))` durante la carga: pico de tráfico real por servicio.*

---

## 5. Grafana

![[S15-05-grafana-home.png]]

*Pantalla de inicio de Grafana 13.3.2 tras iniciar sesión (admin).*

![[S15-05-grafana-datasource-save-test.png]]

*Data source `Prometheus` (`http://localhost:9090`, uid `prometheus-s15`) con el mensaje verde **"Successfully queried the Prometheus API."** al pulsar **Save & test**.*

![[S15-05-grafana-dashboard.png]]

*Dashboard "Microservicios Tecsup" con datos reales de la carga: estado `up`, req/s, latencia, heap, 5xx (sin datos porque no hubo errores) y circuit breaker.*

---

## 6. Falla de categoria-service

![[S15-06-prometheus-target-down.png]]

*Prometheus con el target `categoria-service` en **DOWN** y el error de conexión (`dial tcp … connectex`). Los demás jobs siguen UP.*

![[S15-06-grafana-dashboard-falla.png]]

*Dashboard durante la falla (rango 5 min): `categoria-service` en rojo/DOWN, el panel de 5xx muestra los 503 de escritura y el circuit breaker pasa de `closed` a `open`.*

---

## 7. Recuperación

![[S15-07-grafana-dashboard-recuperado.png]]

*Tras reiniciar categoría y generar tráfico suave: los 6 servicios vuelven a UP y el circuito regresa a `closed` (se ven las transiciones al final de la ventana).*

> [!success] Evidencia que une S14 con S15
> La misma falla que en S14 abría el circuito ahora se ve **en métricas**:
> `up=0`, `resilience4j_circuitbreaker_state{state="open"}=1` y un pico de 5xx.
> Al recuperar, las tres señales vuelven a la normalidad.

## Capturas faltantes

Ninguna. Las 28 capturas mínimas solicitadas están tomadas y verificadas
(todas > 5 KB y con contenido esperado).

Enlaces: [[35 Prometheus]] · [[36 Grafana]] · [[15 Conclusiones]] · [[31 S14 - Evidencias]]
