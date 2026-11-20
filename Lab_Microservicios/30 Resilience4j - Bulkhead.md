---
tags:
  - glab-s14
  - resilience4j
  - bulkhead
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 30. Resilience4j — Bulkhead

> [!abstract] Qué es
> Un límite de concurrencia por dependencia. Si llegan más llamadas de las
> permitidas, las adicionales esperan un tiempo máximo y, si no hay cupo,
> reciben un rechazo inmediato (`BulkheadFullException`) que se resuelve con el
> fallback. Evita que una dependencia lenta consuma todos los hilos y tumbe al
> servicio completo.

## Configuración usada

```yaml
resilience4j:
  bulkhead:
    instances:
      categoriaBulkhead:
        maxConcurrentCalls: 2
        maxWaitDuration: 1s
```

Se repite para `clienteBulkhead` y `productoBulkhead`.

> [!note] Bulkhead semáforo vs thread pool
> Se usó el Bulkhead de semáforo (el que activa `@Bulkhead` por defecto). No
> crea hilos nuevos: limita cuántas llamadas concurrentes entran al método.

## Cómo se ve en la práctica

Con `maxConcurrentCalls: 2` y 5 solicitudes concurrentes:

1. Las 2 primeras reciben `CALL_PERMITTED` y ejecutan la llamada real.
2. Las otras 3 esperan hasta `maxWaitDuration: 1s`; al no liberarse cupo,
   reciben `CALL_REJECTED` y van al fallback.
3. Cuando las 2 primeras terminan, se registran `CALL_FINISHED`.

## Prueba real (producto → categoría)

Preparación:

```powershell
# categoria responde con 10 s de demora
java -jar categoria-service\target\categoria-service-0.0.1-SNAPSHOT.jar --simulacion.demora-ms=10000

# producto debe esperar mas de 10 s: se reinicia con read-timeout 15000
java -jar producto-service\target\producto-service-0.0.1-SNAPSHOT.jar --spring.cloud.openfeign.client.config.categoria-service.read-timeout=15000
```

Resultado con 5 llamadas concurrentes:

| Métrica | Valor |
|---|---|
| Peticiones | 5 |
| Reales | 2 (`Categoria Gateway Editada`) |
| Fallback | 3 (`Categoría temporal no disponible`) |
| Tiempo total | 10.18 s |
| Eventos | 2 `CALL_PERMITTED`, 3 `CALL_REJECTED` a +1 s, 2 `CALL_FINISHED` a +10 s |

Evidencias: `bh-resultados.txt`, `bh-eventos.json`, `bh-body-*.json`.

## Prueba real (pedido → producto)

Mismo patrón con `producto-service` demorando 10 s y `pedido-service` con
`read-timeout: 15000`. Resultado: **2 reales + 3 fallback**, 11.24 s, eventos en
`bh-pedido-eventos.json`.

## Retry vs Bulkhead: la diferencia clave

| Aspecto | Retry | Bulkhead |
|---|---|---|
| Pregunta que responde | "¿Vale la pena intentarlo otra vez?" | "¿Cuántas llamadas simultáneas tolero?" |
| Cuándo actúa | Ante un fallo | Ante exceso de concurrencia |
| Efecto en el tiempo | Suma esperas (2 s entre intentos) | Corta rápido (`maxWaitDuration: 1s`) |
| Riesgo si no existe | Un fallo transitorio se propaga | Una dependencia lenta agota los hilos |
| Riesgo si está mal configurado | Tormenta de reintentos | Rechazar tráfico legítimo |

En la actividad 3.5 se pidió Retry para cliente (demora 5 s) y Bulkhead para
producto (demora 10 s). El Retry **multiplica** la espera (13.25 s en total),
mientras que el Bulkhead **acota** la concurrencia y deja que las llamadas
admitidas terminen. Son complementarios: el Retry ayuda con fallos breves; el
Bulkhead protege al servicio de una lentitud sostenida.

Enlaces: [[28 Resilience4j - Circuit Breaker]] · [[29 Resilience4j - Retry]] · [[12 Pruebas HTTP]]
