---
tags:
  - glab-s14
  - resilience4j
  - circuit-breaker
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 28. Resilience4j — Circuit Breaker

> [!abstract] Qué es
> Un interruptor automático. Cuando una dependencia falla repetidamente, el
> circuito pasa a `OPEN` y las llamadas siguientes **no se intentan**: se
> responde de inmediato (fallback o 503). Así se evita castigar a un servicio
> que ya está caído y se liberan hilos.

## Estados

| Estado | Comportamiento |
|---|---|
| `CLOSED` | Llama normalmente y acumula métricas en la ventana deslizante |
| `OPEN` | No llama; ejecuta el fallback o lanza `CallNotPermittedException` |
| `HALF_OPEN` | Deja pasar pocas llamadas de prueba para decidir si cierra |

## Configuración usada

```yaml
resilience4j:
  circuitbreaker:
    instances:
      categoriaService:
        registerHealthIndicator: true
        slidingWindowSize: 5
        minimumNumberOfCalls: 3
        failureRateThreshold: 50
        waitDurationInOpenState: 10s
        ignoreExceptions:
          - feign.FeignException$NotFound
          - io.github.resilience4j.bulkhead.BulkheadFullException
          - io.github.resilience4j.circuitbreaker.CallNotPermittedException
```

Se repite para `clienteService` y `productoService`.

## Dónde vive

En un **bean separado** del servicio de negocio:

- `producto-service`: `CategoriaCircuitService`
- `pedido-service`: `ClienteCircuitService` y `ProductoCircuitService`

> [!warning] AOP y auto-invocación
> Si la anotación estuviera en un método llamado desde la misma clase, Spring
> no pasaría por el proxy y el Circuit Breaker no se aplicaría. Por eso el bean
> dedicado.

## Lecturas vs escrituras

```java
// Lectura: con fallback (dato temporal)
@Retry(name = "categoriaRetry", fallbackMethod = "categoriaFallback")
@CircuitBreaker(name = "categoriaService")
@Bulkhead(name = "categoriaBulkhead")
public CategoriaDTO obtenerCategoria(Long id) { ... }

// Escritura: sin fallback
@Retry(name = "categoriaRetry")
@CircuitBreaker(name = "categoriaService")
public CategoriaDTO validarCategoria(Long id) { ... }
```

- En lecturas es aceptable devolver `Categoría temporal no disponible` porque el
  listado sigue siendo útil.
- En escrituras **no**: guardar un producto o pedido con una referencia que no
  se pudo validar produciría datos huérfanos. Un 404 sigue siendo 404 y una
  caída termina en **503 JSON**.

## `ignoreExceptions`

- `FeignException$NotFound`: un 404 de negocio no es una falla del circuito.
- `BulkheadFullException`: un rechazo del bulkhead no debe abrir el circuito.
- `CallNotPermittedException`: un circuito ya abierto no debe contar como falla
  de otro patrón.

## Prueba real (producto → categoría)

1. `GET /api/productos/1` con categoría arriba → 200 con datos reales.
2. Detener `categoria-service`.
3. `GET /api/productos/1` → 200 con fallback en **4.4 s** (3 intentos).
4. `GET /actuator/circuitbreakers` → `state: OPEN`, `failedCalls: 3`,
   `failureRate: 60%`.
5. Segunda llamada → **0.11 s** por `CallNotPermitted`.
6. Reiniciar categoría; tras `waitDurationInOpenState` pasa a `HALF_OPEN`.
7. Tras ~10 llamadas exitosas vuelve a `CLOSED`.

> [!note] `HALF_OPEN` no cierra con una sola llamada
> El valor por defecto de `permittedNumberOfCallsInHalfOpenState` es 10. Se
> necesitaron 10 llamadas exitosas para volver a `CLOSED`.

Evidencias: `cb-antes-*`, `cb-open-*`, `cb-halfopen-*`, `cb-closed-*`,
`cb-pedido-*`.

Enlaces: [[29 Resilience4j - Retry]] · [[30 Resilience4j - Bulkhead]] · [[31 S14 - Evidencias]]
