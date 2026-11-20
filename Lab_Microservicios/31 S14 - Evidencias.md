---
tags:
  - glab-s14
  - evidencias
  - pruebas
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 31. S14 — Evidencias

> [!abstract] Cómo leer esta nota
> Cada evidencia se guardó ejecutando los servicios reales con `curl.exe`. La
> carpeta es `Lab_Microservicios/assets/s14/`. Los `.json` son respuestas
> literales; los `.txt` combinan cuerpo + código HTTP o logs recortados.

## Config Server

| Archivo | Qué demuestra |
|---|---|
| `config-etapa1-categoria-default.json` | Etapa 1: categoría servida por Config Server |
| `config-etapa1-producto-default.json` | Etapa 1: producto servido por Config Server |
| `config-etapa2-*-default.json` | Los 4 servicios con perfil default |
| `config-etapa2-*-dev.json` | Los 4 servicios con perfil dev (puerto + datasource) |
| `config-etapa2-*-prod.json` | Los 4 servicios con perfil prod |
| `mensaje-*-dev.json` | `/api/*/mensaje` con el texto del `config-repo` |
| `mensaje-categoria-actualizado.json` | Cambio de `mensaje.texto` + reinicio |
| `mensaje-categoria-sin-config.json` | Arranque sin Config Server usando `optional:` |

## Circuit Breaker

| Archivo | Qué demuestra |
|---|---|
| `cb-antes-producto.json` / `cb-antes-estado.json` | Línea base con categoría arriba |
| `cb-despues-producto.json` | Fallback con categoría caída (4.4 s) |
| `cb-open-estado.json` | `OPEN`, `failedCalls: 3`, `failureRate: 60%` |
| `cb-open-segunda.json` | Segunda llamada en 0.11 s por `CallNotPermitted` |
| `cb-halfopen-estado.json` | Estado `HALF_OPEN` tras `waitDurationInOpenState` |
| `cb-recuperado-producto.json` | Respuesta real tras recuperar categoría |
| `cb-closed-estado.json` | Vuelta a `CLOSED` |
| `cb-pedido-sin-cliente.json` / `cb-pedido-sin-cliente-estado.json` | Fallback de cliente + `OPEN` |
| `cb-pedido-sin-producto.json` / `cb-pedido-sin-producto-estado.json` | Fallback de producto + `OPEN` |
| `cb-pedido-*-log.txt` | Secuencia de llamadas y fallback |

## Retry

| Archivo | Qué demuestra |
|---|---|
| `retry-producto.json` | Fallback de categoría tras 3 intentos |
| `retry-log.txt` | 3 líneas `Llamando a categoria-service...` cada ~2 s |
| `retry-pedido-cliente.json` | Fallback de cliente con demora de 5 s |
| `retry-pedido-log.txt` | 3 intentos, timeout 3 s + espera 2 s (13.25 s) |
| `retry-pedido-estado.json` | Circuito de cliente abierto como consecuencia |

## Bulkhead

| Archivo | Qué demuestra |
|---|---|
| `bh-resultados.txt` | 2 reales + 3 fallback en producto |
| `bh-body-*.json` | Cuerpos de las 5 respuestas |
| `bh-eventos.json` | 2 `CALL_PERMITTED`, 3 `CALL_REJECTED`, 2 `CALL_FINISHED` |
| `bh-pedido-resultados.txt` | 2 reales + 3 fallback en pedido |
| `bh-pedido-eventos.json` | Eventos del `productoBulkhead` |

## Escrituras sin fallback

| Archivo | Qué demuestra |
|---|---|
| `write-producto-404.txt` | Categoría 9999 → 404 real |
| `write-producto-404-estado.json` | El 404 **no** cuenta en el circuito |
| `write-producto-503.txt` | Categoría caída → 503 JSON |
| `write-producto-503-estado.json` | 3 fallas reales → `OPEN` |
| `write-pedido-404-cliente.txt` / `write-pedido-404-producto.txt` | Referencias inexistentes → 404 |
| `write-pedido-404-estado.json` | Los 404 no abren los circuitos |
| `write-pedido-503.txt` | Cliente caído → 503 JSON |

## Gateway

| Archivo | Qué demuestra |
|---|---|
| `gw-antes-producto.json` | `GET :8080/api/productos/1` normal |
| `gw-fallback-producto.json` | Fallback a través del gateway (200) |
| `gw-write-503.txt` | 503 de escritura a través del gateway |
| `gw-fallback-estado.json` | Estado del circuito tras la prueba |

## Mejora N+1

| Archivo | Qué demuestra |
|---|---|
| `nmas1-producto-log.txt` | 2 productos de la misma categoría → 1 sola llamada remota |

## Reproducir

```powershell
powershell -ExecutionPolicy Bypass -File scripts\s14-config-check.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-cb-demo.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-retry-demo.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-bulkhead-demo.ps1
```

> [!tip] Orden recomendado
> 1. `run\start-all.ps1` (config-server → Eureka → servicios → gateway).
> 2. `s14-config-check.ps1` sin detener nada.
> 3. Los demos de resiliencia (cada uno restaura el servicio al final).

Enlaces: [[26 Config Server]] · [[28 Resilience4j - Circuit Breaker]] · [[29 Resilience4j - Retry]] · [[30 Resilience4j - Bulkhead]]
