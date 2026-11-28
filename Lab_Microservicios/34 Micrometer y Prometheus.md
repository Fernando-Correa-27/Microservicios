---
tags:
  - glab-s15
  - micrometer
  - prometheus
  - observabilidad
fecha: 2026-11-27
estado: completado
---

# 34. Micrometer y Prometheus (modelo pull y scrape)

> [!abstract] Resumen
> **Micrometer** es la fachada de métricas de Spring Boot: instrumenta JVM, HTTP,
> pools, cachés, etc. **`micrometer-registry-prometheus`** traduce esas métricas
> al formato de texto de Prometheus y las publica en `/actuator/prometheus`.
> **Prometheus** las *recoge* (pull) cada `scrape_interval`.

## Dependencia (una sola vez)

```xml
<dependency>
    <groupId>io.micrometer</groupId>
    <artifactId>micrometer-registry-prometheus</artifactId>
</dependency>
```

> [!bug] La guía la declara dos veces
> El pom de la guía repite `micrometer-registry-prometheus`. Maven acepta el
> duplicado, pero es ruido y puede confundir. Aquí se declaró **una sola vez** en
> cada pom (producto, cliente, categoría, pedido y gateway).

La versión la administra el BOM de Spring Boot 4.1.2. No se fijó `<version>`.

## Cómo se habilitó

```yaml
management:
  prometheus:
    metrics:
      export:
        enabled: true
```

Con el registry en el classpath, Boot expone automáticamente
`/actuator/prometheus`. En el proyecto **no hizo falta** agregar
`micrometer-registry-prometheus` aparte de Actuator: el starter de Actuator ya
trae Micrometer core, y el registry se declara explícitamente. Ambos endpoints
(`/actuator/metrics` y `/actuator/prometheus`) respondieron 200 desde el primer
arranque, así que no se necesitó ningún módulo extra de Boot 4.

## Modelo pull y scrape

```mermaid
sequenceDiagram
  participant P as Prometheus (:9090)
  participant S as producto-service (:8083)
  P->>S: GET /actuator/prometheus  (cada 5 s)
  S-->>P: texto Métricas (text/plain;version=0.0.4)
  P->>P: parsea, añade job="producto-service", instance="localhost:8083"
  P->>P: guarda en TSDB local
  Note over P: Si no responde → up=0 y target DOWN
```

| Concepto | En S15 |
|---|---|
| **Pull** | Prometheus inicia la conexión; los servicios no empujan |
| **Target** | `localhost:8081..8084`, `8080` y `9090` |
| **Job** | Agrupa targets; se usa el nombre del servicio |
| **Instance** | `localhost:<puerto>` |
| **Scrape** | `scrape_interval: 5s`, `scrape_timeout: 4s` |
| **TSDB** | `C:\Prometheus\data` |

Ventaja del pull: si un servicio muere, el fallo se ve como `up=0` sin depender
de que el servicio alcance a enviar nada. Desventaja: Prometheus debe tener
alcance de red a todos los targets.

## Del nombre Micrometer al nombre Prometheus

| Micrometer (Actuator) | Prometheus |
|---|---|
| `http.server.requests` | `http_server_requests_seconds_count`, `_sum`, `_bucket` |
| `jvm.memory.used` | `jvm_memory_used_bytes` |
| `resilience4j.circuitbreaker.state` | `resilience4j_circuitbreaker_state` |
| `system.cpu.usage` | `system_cpu_usage` |

Reglas: los puntos se vuelven `_`, se agrega unidad (`_seconds`, `_bytes`), y
los contadores terminan en `_total` (o usan el sufijo `_count` de un summary).
Los **timers** se exportan como `summary`/histograma: `_count` (llamadas) y
`_sum` (tiempo total).

## Familias de métricas observadas

| Familia | Ejemplo | Para qué sirve |
|---|---|---|
| JVM | `jvm_memory_used_bytes{area="heap"}` | Memoria, GC, hilos |
| HTTP servidor | `http_server_requests_seconds_count{uri,status}` | Tráfico, latencia, errores |
| Process | `process_cpu_usage`, `process_uptime_seconds` | Salud del proceso |
| System | `system_cpu_usage`, `system_load_average_1m` | Host |
| Resilience4j | `resilience4j_circuitbreaker_state`, `..._calls_seconds_count` | Resiliencia |
| Tomcat | `tomcat_threads_busy_threads` | Saturación del pool |
| Logback | `logback_events_total` | Errores/warnings de log |

En producto-service `/actuator/metrics` listó **75 métricas**; el texto de
`/actuator/prometheus` pesó ~19–21 KB.

> [!note] Etiquetas reales
> `http_server_requests_seconds_count` incluye `uri="/api/productos/{id}"` (la
> plantilla, no el id) y `status="200"`. Eso mantiene baja la cardinalidad. Nunca
> se etiqueta con el id concreto.

## Comprobar a mano

```powershell
curl.exe -s http://localhost:8083/actuator/prometheus | Select-String '^jvm_memory_used_bytes'
curl.exe -s http://localhost:8083/actuator/metrics/http.server.requests
curl.exe -s "http://localhost:9090/api/v1/targets"
```

## Alternativa: centralizar `management` en `config-repo`

En vez de repetir el bloque en 5 `application.yml`, se puede poner una sola vez
en el `application.yml` compartido del `config-repo`:

```yaml
# config-repo/application.yml (se aplica a todos los clientes)
management:
  endpoints:
    web:
      exposure:
        include: "health,info,prometheus"
  endpoint:
    health:
      show-details: when-authorized
  prometheus:
    metrics:
      export:
        enabled: true
```

Ventajas: una sola fuente de verdad y cambio sin recompilar (con `/actuator/refresh`
o reinicio). Desventajas: si un servicio necesita una exposición distinta,
la sobreescribe en su YAML local; y un error en el compartido afecta a todos.

> [!tip] Decisión tomada en S15
> Se dejó en local para que cada servicio sea autocontenido y para no publicar
> `include: "*"` en el repositorio Git central. La alternativa queda documentada
> como mejora para producción (con lista reducida y `when-authorized`).

## Evidencias

- [[S15-02-producto-prometheus.png]]
- [[S15-02-cliente-prometheus.png]]
- [[S15-02-categoria-prometheus.png]]
- [[S15-02-pedido-prometheus.png]]
- [[S15-03-producto-metrica-http.png]]

Enlaces: [[33 Actuator]] · [[35 Prometheus]] · [[36 Grafana]]
