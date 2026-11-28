---
tags:
  - glab-s15
  - actuator
  - spring-boot
  - microservicios
fecha: 2026-11-27
estado: completado
---

# 33. Actuator

> [!abstract] Qué es
> **Spring Boot Actuator** agrega endpoints HTTP y JMX para inspeccionar una
> aplicación en ejecución: salud, métricas, configuración, beans, logs, hilos,
> circuit breakers. Es la fuente de datos que Micrometer convierte a formato
> Prometheus. No es un panel visual: devuelve JSON o texto.

## Dependencia (Boot 4)

```xml
<!-- Actuator: health, metrics, circuitbreakers -->
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
```

Se agregó en `producto-service`, `cliente-service`, `categoria-service` y
`pedido-service`. También en `gateway-service` para tener un target más.

> [!info] Boot 4
> No hizo falta ningún starter adicional para Actuator: en Boot 4.1.2 el starter
> sigue llamándose `spring-boot-starter-actuator`. El endpoint `gateway` sí
> cambió: se declara con `defaultAccess = NONE` y hay que habilitarlo con
> `management.endpoint.gateway.access: READ_ONLY` (ya venía de S13).

## Configuración aplicada

En el `application.yml` **local** de cada servicio se fusionó la sección que ya
existía de S14 (no se duplicó la clave raíz `management`):

```yaml
management:
  endpoints:
    web:
      exposure:
        # GLAB-S15: en desarrollo se exponen todos los endpoints.
        # En produccion debe reducirse a health, info y prometheus.
        include: "*"
  endpoint:
    health:
      show-details: always
  health:
    circuitbreakers:
      enabled: true          # solo producto y pedido
  prometheus:
    metrics:
      export:
        enabled: true
```

- `"*"` **entre comillas**: sin comillas, `*` es un alias YAML y el documento falla.
- `show-details: always` muestra el detalle de cada componente de salud (en
  producción se usa `when-authorized` o `never`).
- `management` ya existía en producto y pedido por S14; se **fusionó**.

## Endpoints observados en producto-service

`GET http://localhost:8083/actuator` devolvió estos enlaces (ver
`S15-01-producto-actuator.png`):

| Endpoint | Qué expone | Uso en S15 |
|---|---|---|
| `/actuator` | Índice de endpoints disponibles | Evidencia de que Actuator está activo |
| `/actuator/health` | Estado agregado + componentes | `db`, `clientConfigServer`, `discoveryComposite`, `circuitBreakers`, `diskSpace` |
| `/actuator/metrics` | Lista de métricas (75 en producto) | Descubrir nombres antes de graficar |
| `/actuator/metrics/{name}` | Valor de una métrica concreta | `http.server.requests` |
| `/actuator/prometheus` | **Todas** las métricas en formato Prometheus | Target del scrape |
| `/actuator/circuitbreakers` | Estado y contadores de Resilience4j | Prueba de falla (OPEN → CLOSED) |
| `/actuator/circuitbreakerevents` | Eventos del circuito | Diagnóstico de transiciones |
| `/actuator/retries`, `/retryevents` | Contadores y eventos de Retry | Diagnóstico S14 |
| `/actuator/bulkheads`, `/bulkheadevents` | Concurrencia y rechazos | Diagnóstico S14 |
| `/actuator/beans` | Beans del contexto | Diagnóstico |
| `/actuator/conditions` | Autoconfiguración aplicada | Diagnóstico |
| `/actuator/configprops` | Propiedades de configuración | Diagnóstico (⚠️ puede exponer secretos) |
| `/actuator/env` | Propiedades y variables de entorno | Diagnóstico (⚠️ **riesgo**) |
| `/actuator/loggers` | Niveles de log en caliente | Operación |
| `/actuator/threaddump` | Volcado de hilos | Diagnóstico |
| `/actuator/mappings` | Rutas MVC | Diagnóstico |
| `/actuator/refresh` | Recarga de `@RefreshScope` | S14 (config-repo) |
| `/actuator/serviceregistry` | Registro en Eureka | S12 |
| `/actuator/gateway/routes` | Rutas del gateway | Solo gateway (S13) |

> [!warning] Riesgo de `include: "*"` y `show-details: always`
> En desarrollo es cómodo, pero en producción expone:
> - **`/env` y `/configprops`**: usuarios, URLs internas, a veces credenciales.
> - **`/heapdump`**: volcado completo de memoria (puede contener datos personales).
> - **`/threaddump`, `/beans`, `/mappings`**: superficie de reconocimiento.
> - **`/health` con detalles**: versión de BD, estado de Eureka y del circuito.
>
> Mitigación: exponer solo `health,info,prometheus`; `show-details: when-authorized`;
> proteger con Spring Security y una red de monitoreo; nunca publicar Actuator
> en el gateway público.

## Health con detalles (producto-service)

```json
{
  "status": "UP",
  "components": {
    "circuitBreakers": { "status": "UP" },
    "clientConfigServer": {
      "status": "UP",
      "details": { "propertySources": ["...producto-service-dev.yml", "...producto-service.yml"] }
    },
    "db": { "status": "UP", "details": { "database": "MySQL" } },
    "discoveryComposite": { "status": "UP" },
    "diskSpace": { "status": "UP" },
    "ping": { "status": "UP" },
    "refreshScope": { "status": "UP" },
    "ssl": { "status": "UP" }
  }
}
```

Esto demuestra de una sola llamada que el servicio ve su BD, su Config Server,
Eureka y sus circuit breakers.

## Diferencia con la guía

| Guía (Boot 3) | Proyecto (Boot 4.1.2) |
|---|---|
| Copiar el bloque `management` al final del YAML | Se **fusionó** con la sección de S14 (una sola clave raíz) |
| `include: "*"` sin comillas | `include: "*"` con comillas |
| No menciona `management.prometheus.metrics.export.enabled` | Se agregó explícitamente |
| No menciona el endpoint `gateway` | Ya estaba resuelto en S13 con `access: READ_ONLY` |

## Evidencias

- [[S15-01-producto-actuator.png]]
- [[S15-01-producto-health.png]]
- [[S15-01-producto-metrics.png]]
- [[S15-03-producto-metrica-http.png]]
- [[S15-03-producto-circuitbreakers.png]]
- [[S15-03-pedido-circuitbreakers.png]]

Enlaces: [[32 Observabilidad - los tres pilares]] · [[34 Micrometer y Prometheus]] · [[38 S15 - Pruebas y capturas]]
