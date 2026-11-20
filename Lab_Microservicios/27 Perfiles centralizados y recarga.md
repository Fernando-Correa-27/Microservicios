---
tags:
  - glab-s14
  - config-client
  - perfiles
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 27. Perfiles centralizados y recarga

> [!abstract] Idea
> El servicio deja de traer puerto, datasource y mensaje en su propio YAML.
> Solo declara su nombre, su perfil activo, la URI del Config Server y lo que
> **no** es configuración de negocio (Eureka y Resilience4j).

## `application.yml` local (ejemplo: producto)

```yaml
spring:
  application:
    name: producto-service
  profiles:
    active: dev
  config:
    import: optional:configserver:http://localhost:8888

eureka:
  client:
    service-url:
      defaultZone: http://localhost:8761/eureka

resilience4j:
  # ... instancias de producto
```

Después de S14, los servicios **no tienen** `application-dev.yml` ni
`application-prod.yml`. Eso lo aporta `config-repo`.

## ¿Por qué `optional:`?

- Con `optional:`, el servicio arranca aunque el Config Server esté caído y usa
  los valores por defecto locales (`${mensaje.texto:...}`).
- Sin `optional:`, el arranque falla si el Config Server no responde.

Prueba real: se detuvo `config-server`, se levantó `categoria-service` en 8089
con datasource por línea de comandos y `/api/categorias/mensaje` devolvió
`Configuración local (Config Server no disponible)`. En el log aparece:

```text
WARN ... ConfigServerConfigDataLoader : Could not locate PropertySource (... optional = true, profiles = 'default')
```

> [!note] Matiz importante
> `optional:` permite arrancar **sin** Config Server, pero si tampoco hay
> datasource local el servicio falla más adelante al inicializar JPA. Es decir,
> `optional:` evita el fallo inmediato de configuración, no sustituye la
> configuración de infraestructura.

## Demostración de recarga

1. Cambiar `mensaje.texto` en `config-repo/categoria-service.yml`.
2. Hacer commit en `config-repo` (el Config Server sirve el nuevo `version`).
3. Reiniciar `categoria-service` (no hay `@RefreshScope`, así que la recarga es
   al arrancar).
4. `GET /api/categorias/mensaje` devuelve el texto nuevo.

Evidencias: `mensaje-categoria-dev.json` y `mensaje-categoria-actualizado.json`.

> [!tip] Recarga en caliente
> Para evitar reiniciar haría falta `spring-boot-starter-actuator` con
> `refresh` expuesto, `@RefreshScope` en el bean que lee `mensaje.texto` y un
> `POST /actuator/refresh`. Se dejó fuera porque la guía pide reinicio y así se
> mantiene el alcance del laboratorio.

## Comparación con S11–S13

| Antes | Después (S14) |
|---|---|
| `application-dev.yml` por servicio | `config-repo/*-dev.yml` |
| Puerto repetido en cada proyecto | Puerto centralizado |
| Cambio de mensaje = recompilar | Cambio de mensaje = editar repo + reiniciar |
| Sin versión de configuración | `version` = commit del `config-repo` |

Enlaces: [[26 Config Server]] · [[14 Guía original y problemas detectados]] · [[31 S14 - Evidencias]]
