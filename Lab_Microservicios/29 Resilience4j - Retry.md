---
tags:
  - glab-s14
  - resilience4j
  - retry
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 29. Resilience4j — Retry

> [!abstract] Qué es
> Repite automáticamente una llamada que falló por una causa **transitoria**
> (timeout, conexión rechazada). No debe usarse para errores de negocio como un
> 404, porque repetirlos no cambia el resultado y multiplica la carga.

## Configuración usada

```yaml
resilience4j:
  retry:
    instances:
      categoriaRetry:
        maxAttempts: 3
        waitDuration: 2s
        ignoreExceptions:
          - feign.FeignException$NotFound
          - io.github.resilience4j.bulkhead.BulkheadFullException
          - io.github.resilience4j.circuitbreaker.CallNotPermittedException
```

`maxAttempts: 3` significa **3 intentos en total**, no 1 + 3.

## Relación con el timeout de Feign

Para que el Retry se active, el `read-timeout` debe ser **menor** que la demora
que se quiere detectar:

| Escenario | Demora simulada | `read-timeout` | Resultado |
|---|---:|---:|---|
| producto → categoría | 0 (caído) | 3000 ms | 3 intentos de conexión |
| pedido → cliente | 5000 ms | 3000 ms | timeout por intento |

Si el `read-timeout` fuera mayor que la demora, la primera llamada terminaría
bien y el Retry nunca se activaría.

> [!warning] Los timeouts de Feign son milisegundos
> Escribir `read-timeout: 2s` produce
> `NumberFormatException: For input string: "2s"`. Hay que usar `2000`.

## Orden de los aspectos

```text
Retry → CircuitBreaker → Bulkhead → método
```

El fallback se declara **solo** en la anotación más externa (`@Retry`). Si cada
anotación tuviera su propio fallback, la más interna convertiría el error en una
respuesta normal y el Retry exterior nunca vería la excepción.

## Pruebas reales

### producto → categoría (servicio caído)

- 3 líneas `Llamando a categoria-service...` separadas ~2 s.
- Tiempo total: **4.19 s**.
- Fallback `Categoría temporal no disponible`.
- Evidencia: `retry-log.txt`, `retry-producto.json`.

### pedido → cliente (demora 5 s, timeout 3 s)

- 3 intentos: ~3 s de timeout + 2 s de espera entre cada uno.
- Tiempo total: **13.25 s**.
- Fallback `Cliente temporal no disponible`.
- Evidencia: `retry-pedido-log.txt`, `retry-pedido-cliente.json`.

> [!important] Retry no es "reintentar para siempre"
> Con `maxAttempts: 3` el peor caso es acotado y conocido. Combinado con el
> Circuit Breaker, si la dependencia sigue caída el circuito se abre y deja de
> multiplicar los reintentos.

Enlaces: [[28 Resilience4j - Circuit Breaker]] · [[30 Resilience4j - Bulkhead]] · [[31 S14 - Evidencias]]
