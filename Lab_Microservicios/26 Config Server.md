---
tags:
  - glab-s14
  - config-server
  - config-repo
  - microservicios
fecha: 2026-11-19
estado: completado
---

# 26. Config Server

> [!abstract] Qué resuelve
> Antes de S14 cada servicio repetía puerto, datasource y mensajes en su propio
> `application-dev.yml` / `application-prod.yml`. Config Server centraliza esos
> valores en un repositorio Git y los entrega por HTTP en el arranque.

## Componentes

| Pieza | Puerto | Rol |
|---|---:|---|
| `config-server` | 8888 | Sirve la configuración desde un backend Git |
| `config-repo` | — | Repositorio Git con los YAML por servicio y perfil |
| Servicios | 8081–8084 | Clientes que importan la configuración al arrancar |

## `config-server`

`pom.xml`:

- `spring-cloud-config-server` (gestionado por Spring Cloud 2025.1.4)
- Java 25 y Spring Boot 4.1.2, igual que el resto del proyecto
- paquete `com.tecsup` con `@EnableConfigServer`

`application.yaml`:

```yaml
server:
  port: 8888

spring:
  application:
    name: config-server
  cloud:
    config:
      server:
        git:
          uri: file:///C:/Users/Usuario/Documents/config-repo
          default-label: main
```

> [!warning] Repositorio local, no GitHub
> `gh auth status` no tiene autenticación en esta máquina, así que no se pudo
> crear el repositorio remoto. Se usó un repositorio local hermano
> (`C:\Users\Usuario\Documents\config-repo`) y `file:///`. Es el único pendiente
> que depende del usuario; el resto del laboratorio funciona igual.

## `config-repo`

12 archivos con la convención `{spring.application.name}-{perfil}.yml`:

```text
categoria-service.yml        categoria-service-dev.yml   categoria-service-prod.yml
producto-service.yml         producto-service-dev.yml    producto-service-prod.yml
cliente-service.yml          cliente-service-dev.yml     cliente-service-prod.yml
pedido-service.yml           pedido-service-dev.yml      pedido-service-prod.yml
```

Responsabilidad de cada perfil:

| Archivo | Contenido |
|---|---|
| base | `spring.application.name`, `spring.jpa.*`, `mensaje.texto` |
| `-dev` | `server.port`, datasource `bd_*_dev`, `empresa.ambiente: desarrollo` |
| `-prod` | puerto de producción, host `servidor`, `empresa.ambiente: produccion` |

Los secretos no se versionan: `${DB_USERNAME:root}` y `${DB_PASSWORD:}`.

## Verificación

```powershell
curl.exe -s http://localhost:8888/categoria-service/default
curl.exe -s http://localhost:8888/producto-service/dev
curl.exe -s http://localhost:8888/cliente-service/prod
```

La respuesta trae `name`, `profiles`, `version` (commit del `config-repo`) y
`propertySources` con los valores. Evidencias:
`Lab_Microservicios/assets/s14/config-etapa2-*.json`.

Enlaces: [[27 Perfiles centralizados y recarga]] · [[31 S14 - Evidencias]]
