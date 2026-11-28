# Microservicios Tecsup · GLAB-S11 a S15

Laboratorio individual de **Desarrollo de Aplicaciones Web Avanzado**. Implementa 7 microservicios Spring Boot independientes, cada uno con su propia base de datos MySQL, arquitectura por capas, DTO + Bean Validation, manejo global de excepciones y comunicación HTTP entre servicios.

Sobre esa base, **GLAB-S14** añade configuración centralizada (Config Server + `config-repo`) y resiliencia (Resilience4j: Circuit Breaker, Retry y Bulkhead). **GLAB-S15** añade observabilidad con Actuator + Micrometer, Prometheus y Grafana.

## Requisitos del entorno

| Herramienta | Versión usada | Verificación |
|---|---|---|
| Java | **25.0.5** (Microsoft OpenJDK) | `java -version` |
| Maven | 3.9.16 | `mvn -version` |
| MySQL | 8.4.9 en `localhost:3306`, `root` sin contraseña | `mysql -u root -e "SELECT VERSION();"` |
| Spring Boot | 4.1.2 (guía: 4.1.0; se conserva el patch más reciente) | `pom.xml` |
| Prometheus | 3.16.0 en `C:\Prometheus` (S15) | `prometheus.exe --version` |
| Grafana OSS | 13.3.2 en `C:\Grafana` (S15) | `grafana.exe --version` |
| SO | Windows 11 | — |

## Servicios, puertos y bases de datos

### Parte 1 — Catálogo, clientes y pedidos

| Servicio | Puerto dev | Puerto prod | BD dev | BD prod (ejemplo) |
|---|---:|---:|---|---|
| cliente-service | 8081 | 9091 | bd_cliente_dev | bd_cliente_prod |
| categoria-service | 8082 | 9092 | bd_categoria_dev | bd_categoria_prod |
| producto-service | 8083 | 9093 | bd_producto_dev | bd_producto_prod |
| pedido-service | 8084 | 9094 | bd_pedido_dev | bd_pedido_prod |

### Parte 3 — Clínica Salud Integral

| Servicio | Puerto dev | Puerto prod | BD dev | BD prod (ejemplo) |
|---|---:|---:|---|---|
| paciente-service | 8085 | 9096 | bd_paciente_dev | bd_paciente |
| medico-service | 8086 | 9097 | bd_medico_dev | bd_medico |
| cita-service | 8087 | 9098 | bd_cita_dev | bd_cita |

> Los puertos de producción de los servicios distintos de categoría son una propuesta de consistencia (la guía solo fija 9092 para categoría). El perfil `prod` apunta a `jdbc:mysql://servidor/...`, un host inexistente a propósito: sirve para demostrar la selección de perfil y el fallo controlado de conexión.

## Cómo levantar todo

```powershell
# 1. Crear las bases de datos (MySQL debe estar iniciado)
mysql -u root < sql/init-databases.sql

# 2. Compilar y arrancar los 7 servicios
powershell -ExecutionPolicy Bypass -File run\start-all.ps1

# 3. Detener todo
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

`start-all.ps1` compila cada proyecto con Maven, arranca los jars en segundo plano y espera a que los puertos respondan. Los logs quedan en `run\logs\`.

Para un solo servicio:

```powershell
cd categoria-service
mvn spring-boot:run
# o
java -jar target\categoria-service-0.0.1-SNAPSHOT.jar
```

Perfil de producción (ejemplo, falla porque `servidor` no existe — es lo esperado):

```powershell
java -jar categoria-service\target\categoria-service-0.0.1-SNAPSHOT.jar --spring.profiles.active=prod
```

## GLAB-S14 — Config Server y resiliencia

### Orden de arranque

```text
config-server (8888) → eureka-server (8761) → servicios (8081-8084) → gateway (8080)
```

Los servicios usan `spring.config.import: optional:configserver:http://localhost:8888` y
obtienen de `config-repo` el puerto, el datasource y `mensaje.texto`. Eureka y
Resilience4j se quedan en el `application.yml` local de cada servicio.

### `config-repo`

El repositorio de configuración es **local y hermano** del proyecto:

```text
C:\Users\Usuario\Documents\config-repo
```

`config-server` lo consume con `file:///C:/Users/Usuario/Documents/config-repo` y
`default-label: main`. Contiene 12 archivos (base, `-dev` y `-prod` para
categoria, producto, cliente y pedido). No se versionan secretos: el usuario y
la contraseña de MySQL salen de `${DB_USERNAME:root}` y `${DB_PASSWORD:}`.

> Pendiente solo para el usuario: crear el repositorio remoto en GitHub.
> `gh auth status` no tiene autenticación en esta máquina, por eso se usó el
> repositorio local. Para migrarlo: crear `config-repo` en GitHub, hacer push y
> cambiar la URI en `config-server/src/main/resources/application.yaml`.

### Endpoints nuevos

- `GET /api/{categorias|productos|clientes|pedidos}/mensaje`: devuelve el
  `mensaje.texto` recibido del Config Server.
- Actuator en producto (8083) y pedido (8084):
  `health`, `circuitbreakers`, `circuitbreakerevents`, `retries`,
  `retryevents`, `bulkheads`, `bulkheadevents`.

### Resilience4j

Dependencias: `io.github.resilience4j:resilience4j-spring-boot4:2.4.0`,
`spring-boot-starter-aspectj` y `spring-boot-starter-actuator`.

| Patrón | Instancias | Configuración |
|---|---|---|
| Circuit Breaker | `categoriaService`, `clienteService`, `productoService` | `slidingWindowSize 5`, `minimumNumberOfCalls 3`, `failureRateThreshold 50`, `waitDurationInOpenState 10s` |
| Retry | `categoriaRetry`, `clienteRetry`, `productoRetry` | `maxAttempts 3`, `waitDuration 2s` |
| Bulkhead | `categoriaBulkhead`, `clienteBulkhead`, `productoBulkhead` | `maxConcurrentCalls 2`, `maxWaitDuration 1s` |

Decisiones:

- Los patrones viven en beans separados (`CategoriaCircuitService`,
  `ClienteCircuitService`, `ProductoCircuitService`) porque una llamada dentro
  de la misma clase no pasa por el proxy AOP.
- El fallback se declara **solo** en la anotación más externa (`@Retry`). Orden
  real: `Retry → CircuitBreaker → Bulkhead → método`.
- `ignoreExceptions`: `FeignException$NotFound`, `BulkheadFullException` y
  `CallNotPermittedException`. Un 404 de negocio no abre el circuito y un
  rechazo de un patrón no contamina a otro.
- **Lecturas** (`obtener...`) tienen fallback con dato temporal.
- **Escrituras** (`validarCategoria/validarCliente/validarProducto`) no tienen
  fallback: un 404 sigue siendo 404 y una caída termina en **503 JSON**, para no
  guardar referencias inválidas.
- Timeouts Feign por cliente (en milisegundos): producto→categoría
  `2000/3000`; pedido→cliente `2000/3000`; pedido→producto `2000/15000`.
  El Retry necesita `read-timeout` menor que la demora simulada; el Bulkhead
  necesita `read-timeout` mayor que la demora para que las llamadas admitidas
  terminen.
- Demora configurable solo para pruebas: `--simulacion.demora-ms=N` (por
  defecto `0`).

### Scripts reproducibles

```powershell
powershell -ExecutionPolicy Bypass -File scripts\s14-config-check.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-cb-demo.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-retry-demo.ps1
powershell -ExecutionPolicy Bypass -File scripts\s14-bulkhead-demo.ps1
```

Cada script levanta o detiene lo necesario, ejecuta el escenario y guarda
evidencias en `Lab_Microservicios/assets/s14/`.

También se mantienen las regresiones de S11–S13. Ahora son idempotentes: si
faltan datos base (cliente, producto, paciente, especialidad o médico) los
siembran por HTTP y capturan los IDs reales en lugar de usar IDs fijos.

```powershell
powershell -ExecutionPolicy Bypass -File run\smoke-test.ps1     # 47/47
powershell -ExecutionPolicy Bypass -File run\gateway-test.ps1   # 42/42
```

### Mejoras aplicadas

1. `run\start-all.ps1` arranca `config-server` primero y compila con
   `clean package` para no dejar `application-dev.yml`/`-prod.yml` viejos en
   `target\classes`.
2. Timeouts explícitos en el `RestClient` de `cita-service`
   (`RestClientFactory`: conexión 2 s, lectura 5 s).
3. Reducción de N+1 en `ProductoService.listar()` y `PedidoService.listar()`:
   se cachean por id las llamadas remotas dentro de una misma petición.

### Pendientes para producción

- Repositorio `config-repo` remoto en GitHub y credenciales fuera del código.
- Config Server con autenticación y cifrado (`{cipher}`) para secretos.
- Actuator restringido (no exponer `health` con detalles en producción).
- Observabilidad real (Micrometer + Prometheus/Grafana) en lugar de logs.
- Pruebas automatizadas de integración para los escenarios de resiliencia.

## Endpoints principales

### categoria-service (8082)
- `GET /api/categorias`
- `GET /api/categorias/{id}`
- `POST /api/categorias` → 201
- `PUT /api/categorias/{id}`
- `DELETE /api/categorias/{id}`

### producto-service (8083)
- CRUD `/api/productos`
- Al crear/actualizar valida `categoriaId` contra `categoria-service` (404 si no existe, 503 si está caído).

### cliente-service (8081)
- CRUD `/api/clientes`
- DNI de 8 dígitos, único (409 si se duplica).

### pedido-service (8084)
- CRUD `/api/pedidos`
- Valida `idCliente` y cada `idProducto` por HTTP.
- El total se recalcula en el servidor a partir de los detalles.
- Al actualizar, los detalles se reemplazan (`orphanRemoval`).

### paciente-service (8085)
- CRUD `/api/pacientes`
- DNI único de 8 dígitos, correo válido, fecha de nacimiento pasada.

### medico-service (8086)
- CRUD `/api/medicos` (CMP único, especialidad existente en la misma BD).
- CRUD `/api/especialidades`.
- `GET|POST /api/medicos/{id}/horarios`, `DELETE /api/horarios/{id}`.

### cita-service (8087)
- `GET /api/citas`, `GET /api/citas/{id}`
- `POST /api/citas` → 201 (estado inicial `PROGRAMADA`)
- `PUT /api/citas/{id}/estado` → cambia estado; si es `ATENDIDA`, registra la atención 1:1.
- `PUT /api/citas/{id}/cancelar` → cambia a `CANCELADA` (no borra).
- `GET /api/citas/{id}/atencion`

Transiciones válidas:

```text
PROGRAMADA → CONFIRMADA | CANCELADA
CONFIRMADA → ATENDIDA   | CANCELADA
ATENDIDA   → (terminal)
CANCELADA  → (terminal)
```

## Colecciones Postman

- `postman/GLAB-S11-Microservicios.postman_collection.json`
- `postman/GLAB-S11-Clinica.postman_collection.json`
- `postman/GLAB-S12-Microservicios.postman_collection.json`
- `postman/GLAB-S13-Microservicios.postman_collection.json`
- `postman/GLAB-S14-Microservicios.postman_collection.json` (Config Server, `/mensaje`, resiliencia y escrituras sin fallback)
- `postman/bodies/` contiene los JSON de ejemplo usados en las pruebas con `curl`.

Importar en Postman: **Import → File** y seleccionar el archivo. Las variables `baseUrl`, `configUrl`, `productoUrl`, etc. ya están definidas.

## Decisiones y cambios respecto a la guía

1. **Spring Boot 4.1.2** en lugar de 4.1.0: los proyectos ya venían con el patch más reciente; no se bajó la versión. Se usa `spring-boot-starter-webmvc` (nombre del starter web en Boot 4) y se añadió `spring-boot-starter-validation`.
2. **Carpeta `categoría-service` renombrada a `categoria-service`**: el acento rompía rutas y codificación en Windows. El `artifactId` ya era `categoria-service`.
3. **Recursión Pedido ↔ DetallePedido**: se resolvió con `@JsonIgnore` en `DetallePedido.pedido`. El pedido serializa sus detalles sin repetir el padre.
4. **YAML**: `jpa:` se movió dentro de `spring:` (en la guía estaba al mismo nivel). `password: ""` explícito para evitar nulos.
5. **Excepciones**: `PedidoService`/`PedidoController` ya no lanzan `RuntimeException`; usan `ResourceNotFoundException` (404). Hay `GlobalExceptionHandler` en los 7 servicios con 400, 404, 409, 500 y 503.
6. **DTO + `@Valid`** en los 7 servicios. En pedidos se añadió `PedidoDTO` y `DetallePedidoDTO`; el total se calcula en el servidor.
7. **Chequeos `== null` eliminados** en los controllers: el service lanza la excepción.
8. **`PedidoService.actualizar`**: ahora actualiza cabecera y reemplaza los detalles (clear + orphanRemoval). Antes no tocaba los detalles.
9. **Integridad entre microservicios**: producto → categoría; pedido → cliente/producto; cita → paciente/médico. Se usa `RestClient` con URLs en `application-dev.yml`. Si el servicio remoto no existe: 404; si está caído: 503 JSON sin stack trace.
10. **Clínica sin FK cruzadas**: `cita.id_paciente` e `cita.id_medico` son columnas simples porque cada servicio tiene su BD. Las FK internas (`medico → especialidad`, `horario_medico → medico`, `atencion → cita`) sí se mantienen.
11. **Atención 1:1**: se crea al pasar la cita a `ATENDIDA`; exige diagnóstico. `GET /api/citas/{id}/atencion` la consulta.
12. **Cancelar = cambiar estado**, no borrar. `ATENDIDA` y `CANCELADA` son terminales.
13. **Formato de dinero**: `BigDecimal` en producto/pedido para evitar errores de redondeo de `Double`.

## Pruebas

Las pruebas se ejecutaron contra los servicios reales con `curl.exe` y cuerpos JSON en `postman/bodies/`. Resultados principales:

| Caso | Endpoint | Esperado | Obtenido |
|---|---|---|---|
| Crear categoría | POST /api/categorias | 201 | 201 |
| Categoría inválida | POST /api/categorias | 400 | 400 |
| Categoría inexistente | GET /api/categorias/999 | 404 | 404 |
| Crear producto con categoría válida | POST /api/productos | 201 | 201 |
| Producto con categoría inexistente | POST /api/productos | 404 | 404 |
| Categoría caída | POST /api/productos | 503 | 503 |
| Crear cliente | POST /api/clientes | 201 | 201 |
| DNI duplicado | POST /api/clientes | 409 | 409 |
| Crear pedido | POST /api/pedidos | 201 | 201 |
| Pedido con cliente inexistente | POST /api/pedidos | 404 | 404 |
| Producto caído | POST /api/pedidos | 503 | 503 |
| Crear paciente | POST /api/pacientes | 201 | 201 |
| Paciente inválido | POST /api/pacientes | 400 | 400 |
| DNI duplicado | POST /api/pacientes | 409 | 409 |
| Crear cita | POST /api/citas | 201 | 201 |
| Cita con fecha pasada | POST /api/citas | 400 | 400 |
| Cita con paciente inexistente | POST /api/citas | 404 | 404 |
| Confirmar cita | PUT /api/citas/1/estado | 200 | 200 |
| Atender cita | PUT /api/citas/1/estado | 200 | 200 |
| Consultar atención | GET /api/citas/1/atencion | 200 | 200 |
| Transición inválida | PUT /api/citas/3/estado | 409 | 409 |
| Cancelar cita terminal | PUT /api/citas/1/cancelar | 409 | 409 |
| Paciente caído | POST /api/citas | 503 | 503 |

### Pruebas GLAB-S14

| Escenario | Cómo se probó | Resultado |
|---|---|---|
| Config centralizada | `GET :8888/{servicio}/{default,dev,prod}` | 200 en los 12 casos |
| Mensaje desde Config Server | `GET /api/*/mensaje` | Texto de `config-repo` |
| Recarga de configuración | cambiar `mensaje.texto`, reiniciar | Nuevo texto servido |
| `optional:` sin Config Server | arrancar categoria sin 8888 | Arranca y usa valor local |
| Circuit Breaker producto→categoría | detener categoria | Fallback 200, circuito OPEN, recuperación a CLOSED |
| Retry producto→categoría | detener categoria | 3 intentos cada 2 s, fallback |
| Bulkhead producto→categoría | 5 concurrentes, demora 10 s | 2 reales + 3 fallback |
| Circuit Breaker pedido→cliente/producto | detener cada dependencia | Fallbacks y recuperación |
| Retry pedido→cliente | demora 5 s, timeout 3 s | 3 intentos, 13.25 s, fallback |
| Bulkhead pedido→producto | 5 concurrentes, demora 10 s | 2 reales + 3 fallback |
| Escritura 404 | categoria/cliente/producto 9999 | 404 sin abrir circuito |
| Escritura con dependencia caída | POST válido | 503 JSON controlado |
| Resiliencia vía gateway | `GET :8080/api/productos/1` con categoria caída | Fallback 200; POST → 503 |

## GLAB-S15 — Observabilidad (Actuator + Prometheus + Grafana)

### Componentes y puertos

| Componente | Puerto | Ruta / imagen | Función |
|---|---:|---|---|
| Actuator (5 servicios) | 8080–8084 | `/actuator` | Health, métricas, circuit breakers |
| Micrometer Prometheus | 8080–8084 | `/actuator/prometheus` | Expone métricas en formato Prometheus |
| Prometheus | 9090 | `C:\Prometheus` | Scrape cada 5 s + TSDB + PromQL |
| Grafana | 3000 | `C:\Grafana` | Data source + dashboard |

### Configuración aplicada

En `producto`, `cliente`, `categoria` y `pedido` (y también `gateway`):

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
<dependency>
    <groupId>io.micrometer</groupId>
    <artifactId>micrometer-registry-prometheus</artifactId>
</dependency>
```

```yaml
management:
  endpoints:
    web:
      exposure:
        include: "*"          # SOLO desarrollo
  endpoint:
    health:
      show-details: always    # SOLO desarrollo
  prometheus:
    metrics:
      export:
        enabled: true
```

> [!WARNING]
> `include: "*"` y `show-details: always` exponen `/env`, `/configprops`,
> `/heapdump` y detalles de BD. En producción: `health,info,prometheus`,
> `show-details: when-authorized` y Actuator aislado en la red de monitoreo.

### Orden de arranque completo

```text
config-server (8888) → eureka-server (8761) → categoria (8082) → producto (8083)
→ cliente (8081) → pedido (8084) → [clínica 8085-8087] → gateway (8080)
→ Prometheus (9090) → Grafana (3000)
```

```powershell
# 1) Servicios (añade -DbPort 3307 si el servicio MySQL84 ocupa 3306)
powershell -ExecutionPolicy Bypass -File run\start-all.ps1

# 2) Prometheus + Grafana
powershell -ExecutionPolicy Bypass -File scripts\s15-start-observability.ps1

# 3) Data source Prometheus + dashboard "Microservicios Tecsup"
powershell -ExecutionPolicy Bypass -File scripts\s15-provision-grafana.ps1

# 4) Carga real por el gateway
powershell -ExecutionPolicy Bypass -File scripts\s15-load.ps1 -Seconds 120

# 5) Falla y recuperación de categoria-service (captura evidencias)
powershell -ExecutionPolicy Bypass -File scripts\s15-failure-demo.ps1 -DbPort 3307
```

### Scripts de S15

| Script | Qué hace |
|---|---|
| `scripts/s15-start-observability.ps1` | Copia `prometheus.yml`, arranca Prometheus y Grafana con logs en `run\logs` |
| `scripts/s15-stop-observability.ps1` | Detiene los procesos de 9090 y 3000 |
| `scripts/s15-provision-grafana.ps1` | Crea/actualiza data source y dashboard por API |
| `scripts/s15-load.ps1` | Genera tráfico por el gateway durante N segundos |
| `scripts/s15-failure-demo.ps1` | Detiene categoría, espera `up=0`, captura, reinicia y verifica recuperación |
| `scripts/capturas/s15-captures.mjs` | Capturas Playwright (`--phase=all\|base\|prometheus\|grafana\|failure\|recovery`) |

Para regenerar capturas: `cd scripts\capturas; npm install; node s15-captures.mjs --phase=all`.

### `prometheus.yml`

Copia versionada en `observabilidad/prometheus/prometheus.yml`; se copia a
`C:\Prometheus\prometheus.yml`. Define `scrape_interval: 5s`,
`metrics_path: /actuator/prometheus` y 6 jobs: `gateway-service` (8080),
`cliente-service` (8081), `categoria-service` (8082), `producto-service` (8083),
`pedido-service` (8084) y `prometheus` (9090).

### Dashboard

`observabilidad/grafana/dashboard-microservicios.json` — 6 paneles:

1. `up` por servicio (stat UP/DOWN)
2. Peticiones HTTP/s: `sum by (job) (rate(http_server_requests_seconds_count[1m]))`
3. Latencia media: `rate(..._sum[1m]) / clamp_min(rate(..._count[1m]), 1)`
4. Heap JVM: `sum by (job) (jvm_memory_used_bytes{area="heap"})`
5. Errores 5xx: `..._count{status=~"5.."}`
6. Circuit breaker: `resilience4j_circuitbreaker_state{state=~"closed|open|half_open"}`

### Resultados S15

| Prueba | Resultado |
|---|---|
| Actuator (`/actuator`, health, metrics, prometheus) | 200 en los 5 servicios |
| Prometheus `/targets` | 6/6 UP |
| Carga real (120 s por gateway) | 1536 peticiones, 0 no-2xx |
| Data source Grafana | Save & test OK |
| Falla de categoría | `up=0`, target DOWN ≤ 10 s, CB `OPEN` |
| Recuperación | `up=1`, CB `CLOSED` |
| Regresión S11–S14 | 47/47, 42/42, 12/12 |

### Instalación y hashes

| Herramienta | Versión | SHA-256 | Ruta |
|---|---|---|---|
| Prometheus | 3.16.0 | `89c03c2f24400fb58668440b6d7226f68564acda27d657e77acfbda42be32cb3` | `C:\Prometheus` |
| Grafana OSS | 13.3.2 | `29137867c59d769b256959b264ee82e02b11cf87e44403bc58ebd2f230302319` | `C:\Grafana` |

Fuentes oficiales: `https://prometheus.io/download/` (release `v3.16.0` de
`prometheus/prometheus`) y `https://grafana.com/grafana/download`
(`grafana-13.3.2.windows-amd64.zip`). Ambos hashes se verificaron antes de
descomprimir.

### Nota sobre MySQL (3306 → 3307)

El servicio Windows **`MySQL84`** ocupa el puerto 3306 y no contiene las bases
`bd_*_dev`; detenerlo requiere administrador/UAC. Durante S15 se usó el MySQL
portable de S11–S14 en **3307**:

```powershell
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -DbPort 3307
$env:LAB_DB_PORT = '3307'   # para los scripts de regresión que reinician servicios
```

Para la entrega final: detener `MySQL84` como administrador, arrancar el
portable en 3306 y ejecutar `run\start-all.ps1` sin `-DbPort`.

### Detener todo

```powershell
powershell -ExecutionPolicy Bypass -File scripts\s15-stop-observability.ps1
powershell -ExecutionPolicy Bypass -File run\stop-all.ps1
```

## Bitácora

Vault de Obsidian: `C:\Users\Usuario\Documents\Microservicios\Lab_Microservicios` (abrir como vault). Empieza por `00 Índice (MOC).md`. Las evidencias de S14 están en `Lab_Microservicios/assets/s14/` y la nota de evidencias es `31 S14 - Evidencias.md`; las de S15 están en `Lab_Microservicios/attachments/S15/` y la nota es `38 S15 - Pruebas y capturas.md`.
