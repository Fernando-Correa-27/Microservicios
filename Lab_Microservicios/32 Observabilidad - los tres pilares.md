---
tags:
  - glab-s15
  - observabilidad
  - conceptos
  - microservicios
fecha: 2026-11-27
estado: completado
---

# 32. Observabilidad — los tres pilares

> [!abstract] Idea clave
> **Monitorear** responde "¿algo está mal?". **Observar** responde "¿por qué está
> mal?" a partir de los datos que el sistema ya emite. Este laboratorio cubre
> **métricas** de punta a punta (Actuator → Micrometer → Prometheus → Grafana) y
> deja preparado el terreno para logs y trazas.

## Los tres pilares

| Pilar | Qué responde | Cómo se representa | Herramientas típicas | ¿Cubierto en S15? |
|---|---|---|---|---|
| **Logs** | ¿Qué pasó exactamente en este evento? | Líneas de texto con nivel, timestamp y contexto | Logback, ELK, Loki, CloudWatch | ❌ Solo los logs de arranque y de los scripts |
| **Métricas** | ¿Cuánto, cuántas veces, cuánto tarda? | Series temporales numéricas con etiquetas | Micrometer, Prometheus, Grafana | ✅ **Sí, completo** |
| **Trazas** | ¿Por dónde pasó una petición y dónde se demoró? | Span tree con `traceId`/`spanId` | Micrometer Tracing, OpenTelemetry, Tempo, Jaeger | ❌ No implementado (ver [[38 S15 - Pruebas y capturas]] · pendientes) |

> [!note] Por qué el laboratorio se centra en métricas
> La guía S15 lista "logging, métricas y tracing" como capacidad, pero su
> procedimiento solo desarrolla Actuator + Prometheus + Grafana. Aquí se
> documenta la diferencia y se propone la ampliación de tracing en un commit
> aparte (no ejecutada para no comprometer la entrega).

## Las métricas en un sistema de microservicios

Cada servicio emite series como:

```text
http_server_requests_seconds_count{job="producto-service",uri="/api/productos/1",status="200"} 42
jvm_memory_used_bytes{job="producto-service",area="heap",id="G1 Old Gen"} 4.86E7
resilience4j_circuitbreaker_state{job="producto-service",name="categoriaService",state="open"} 1
```

- El **nombre** dice *qué* se mide.
- Las **etiquetas** (`job`, `uri`, `status`, `state`...) dicen *de quién* y *en qué dimensión*.
- El **valor + timestamp** forman la serie temporal.

> [!warning] Cardinalidad
> Cada combinación de etiquetas crea una serie. Etiquetar por `userId`, `pedidoId`
> o `traceId` multiplica las series y puede tumbar Prometheus. En S15 solo se
> usan etiquetas acotadas (`uri`, `status`, `job`, `state`).

## Arquitectura de observabilidad del laboratorio

```mermaid
flowchart LR
  subgraph Cliente
    U[Usuario / curl / Postman]
  end

  subgraph Servicios["Microservicios (Boot 4.1.2 · Java 25)"]
    GW[gateway-service<br/>:8080]
    CLI[cliente-service<br/>:8081]
    CAT[categoria-service<br/>:8082]
    PRO[producto-service<br/>:8083]
    PED[pedido-service<br/>:8084]
    ACT["/actuator/prometheus<br/>Micrometer"]
    CAT --- ACT
    PRO --- ACT
    CLI --- ACT
    PED --- ACT
    GW --- ACT
  end

  EUR[eureka-server<br/>:8761]
  CFG[config-server<br/>:8888]
  GH[(config-repo<br/>GitHub)]

  PROM[Prometheus<br/>:9090<br/>pull cada 5 s]
  GRAF[Grafana<br/>:3000<br/>dashboards]

  U --> GW
  GW --> CLI & CAT & PRO & PED
  PRO --> CAT
  PED --> CLI & PRO
  CLI & CAT & PRO & PED & GW -. registro .-> EUR
  CFG --> GH
  CLI & CAT & PRO & PED & GW -. config .-> CFG
  ACT -->|scrape HTTP| PROM
  PROM -->|PromQL| GRAF
```

> [!tip] Modelo pull
> Prometheus **no espera** a que los servicios le envíen nada: cada 5 s hace
> `GET /actuator/prometheus` a cada target. Si el servicio está caído, el target
> queda `DOWN` y `up == 0`. Eso es precisamente lo que se usó como evidencia de
> falla en la Parte 5. Ver [[34 Micrometer y Prometheus]].

## Qué se puede diagnosticar con lo implementado

| Síntoma | Consulta | Panel |
|---|---|---|
| ¿El servicio está vivo? | `up` | Estado de los servicios |
| ¿Cuánto tráfico recibe? | `sum by (job) (rate(http_server_requests_seconds_count[1m]))` | Peticiones HTTP por segundo |
| ¿Está lento? | `sum(rate(..._sum[1m])) / clamp_min(sum(rate(..._count[1m])),1)` | Latencia media HTTP |
| ¿Se está quedando sin memoria? | `sum by (job) (jvm_memory_used_bytes{area="heap"})` | Memoria JVM heap |
| ¿Hay errores? | `sum by (job) (rate(http_server_requests_seconds_count{status=~"5.."}[1m]))` | Errores 5xx |
| ¿El circuito está abierto? | `resilience4j_circuitbreaker_state{state=~"closed\|open\|half_open"}` | Estado del circuit breaker |

## Lo que falta para una observabilidad "de producción"

1. **Logs estructurados** (JSON) con `traceId`/`spanId` y envío a Loki/ELK.
2. **Trazas distribuidas** con Micrometer Tracing + OpenTelemetry (sin Zipkin,
   exportando a un colector OTLP) para ver gateway → pedido → cliente/producto.
3. **Alertas** en Prometheus/Alertmanager (p. ej. `up == 0` durante 1 m, 5xx > 1 %).
4. **Retención y HA** del TSDB, y dashboards por SLO.
5. **Seguridad**: Actuator expuesto solo a la red de monitoreo (ver [[33 Actuator]]).

Enlaces: [[33 Actuator]] · [[34 Micrometer y Prometheus]] · [[35 Prometheus]] · [[36 Grafana]] · [[38 S15 - Pruebas y capturas]]
