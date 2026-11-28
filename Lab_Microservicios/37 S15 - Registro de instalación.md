---
tags:
  - glab-s15
  - instalacion
  - prometheus
  - grafana
  - registro
fecha: 2026-11-27
estado: completado
---

# 37. S15 — Registro de instalación

> [!abstract] Propósito
> Dejar trazable **qué** se instaló, **de dónde**, **con qué hash**, **dónde** y
> **qué quedó pendiente de intervención manual**. Sin secretos en el repositorio.

## Software instalado en S15

| Componente | Versión | Archivo oficial | SHA-256 verificado | Ruta |
|---|---|---|---|---|
| Prometheus | **3.16.0** (`revision e2e28ade…`) | `prometheus-3.16.0.windows-amd64.zip` | `89c03c2f24400fb58668440b6d7226f68564acda27d657e77acfbda42be32cb3` | `C:\Prometheus` |
| Grafana OSS | **13.3.2** (build `bd75498687`) | `grafana-13.3.2.windows-amd64.zip` | `29137867c59d769b256959b264ee82e02b11cf87e44403bc58ebd2f230302319` | `C:\Grafana` |

Fuentes limpias (sin parámetros de seguimiento):

- https://prometheus.io/download/
- https://github.com/prometheus/prometheus/releases/tag/v3.16.0
- https://grafana.com/grafana/download
- https://dl.grafana.com/oss/release/grafana-13.3.2.windows-amd64.zip

### Verificación de hashes

```powershell
# Prometheus: hash publicado en sha256sums.txt del release
(Get-FileHash .\prometheus-3.16.0.windows-amd64.zip -Algorithm SHA256).Hash.ToLower()
# 89c03c2f...32cb3  ==  línea oficial de sha256sums.txt

# Grafana: archivo .sha256 publicado junto al zip
curl.exe -sL https://dl.grafana.com/oss/release/grafana-13.3.2.windows-amd64.zip.sha256
# 29137867...302319  ==  Get-FileHash del zip descargado
```

Ambos coincidieron **antes** de descomprimir. No se ejecutó ningún binario sin
verificar.

### Instalación realizada

```powershell
# Prometheus
Expand-Archive prometheus-3.16.0.windows-amd64.zip -DestinationPath $env:TEMP\s15\prom
Copy-Item $env:TEMP\s15\prom\prometheus-3.16.0.windows-amd64\* C:\Prometheus -Recurse

# Grafana (el zip trae una carpeta raíz; se aplana)
Expand-Archive grafana-13.3.2.windows-amd64.zip -DestinationPath C:\Grafana
Copy-Item C:\Grafana\grafana-13.3.2\* C:\Grafana -Recurse -Force
```

Comprobación de binarios:

```text
prometheus, version 3.16.0 (branch: HEAD, revision: e2e28ade…)
grafana version 13.3.2
```

## Puertos y procesos

| Puerto | Proceso | Notas |
|---|---|---|
| 8888 | config-server | Spring Boot |
| 8761 | eureka-server | Spring Boot |
| 8080 | gateway-service | Spring Cloud Gateway |
| 8081 | cliente-service | Spring Boot |
| 8082 | categoria-service | Spring Boot |
| 8083 | producto-service | Spring Boot |
| 8084 | pedido-service | Spring Boot |
| 8085–8087 | paciente / medico / cita | clínica S11 (opcional) |
| **9090** | **Prometheus 3.16.0** | UI, API y scrape |
| **3000** | **Grafana 13.3.2** | UI y API |
| 3306 / 3307 | MySQL 8.4 | ver incidencia abajo |

## Configuración versionada

| Archivo | Contenido |
|---|---|
| `observabilidad/prometheus/prometheus.yml` | Scrape de 6 jobs cada 5 s |
| `observabilidad/grafana/dashboard-microservicios.json` | Dashboard de 6 paneles |
| `observabilidad/grafana/grafana.ini` | Puerto 3000, admin de laboratorio, sin telemetría |
| `scripts/s15-start-observability.ps1` | Copia el YAML, arranca ambos con logs |
| `scripts/s15-provision-grafana.ps1` | Data source + dashboard por API |
| `scripts/s15-stop-observability.ps1` | Detiene por puerto 9090/3000 |
| `scripts/s15-load.ps1` | Carga por el gateway |
| `scripts/s15-failure-demo.ps1` | Falla, capturas y recuperación de categoría |
| `scripts/capturas/s15-captures.mjs` | Capturas Playwright |

> [!warning] Credenciales
> `admin/admin` es la contraseña **de laboratorio** de Grafana y está en
> `grafana.ini`. No hay credenciales de BD en archivos versionados: se leen de
> `run\local-env.ps1`, que está en `.gitignore`. El `config-repo` público solo
> contiene `${DB_USERNAME:root}` / `${DB_PASSWORD:}`.

## Incidencia: el puerto 3306 estaba ocupado

- En la máquina hay un **servicio Windows `MySQL84`** escuchando en 3306 con
  datadir `C:\ProgramData\MySQL\MySQL Server 8.4\Data`.
- Ese servicio **no tiene** las bases `bd_*_dev` de S11–S14.
- Detenerlo requiere **UAC/administrador**: `Stop-Service MySQL84` falla con
  "No se puede abrir el servicio" desde una consola no elevada.
- El MySQL portable de S11–S14 (`run\mysql-data`) **sí** tiene las 7 bases.
- **Decisión del usuario:** usar el portable en **3307** durante S15 y volver a
  3306 para la entrega.

Consecuencia técnica: `run\start-all.ps1` acepta `-DbPort`, y los scripts de
regresión leen `LAB_DB_PORT` para reiniciar servicios apuntando al puerto
correcto:

```powershell
# Arranque temporal en 3307
powershell -ExecutionPolicy Bypass -File run\start-all.ps1 -DbPort 3307

# Regresión S14 con reinicios en 3307
$env:LAB_DB_PORT = '3307'
powershell -ExecutionPolicy Bypass -File run\gateway-test.ps1
```

### Acción manual pendiente (para la entrega en 3306)

1. Abrir **PowerShell como administrador**.
2. `Stop-Service MySQL84 -Force` (y opcionalmente
   `Set-Service MySQL84 -StartupType Manual` para que no vuelva a tomarlo).
3. Avisar para levantar el MySQL portable en 3306 y re-ejecutar el arranque sin
   `-DbPort` (ver [[16 Comandos útiles]]).

> [!success] Nada más requirió intervención manual
> Prometheus y Grafana son zips: no hubo UAC, SmartScreen, antivirus ni
> instalador gráfico. Grafana pidió cambiar la contraseña inicial y se usó
> **Skip** de forma automatizada.

## Recursos de la máquina

| Recurso | Valor |
|---|---|
| RAM total | 15.2 GB |
| RAM libre con todo levantado | ~2 GB |
| Disco libre (C:) | ~27.9 GB |
| Procesos Java simultáneos | 10 (config, Eureka, gateway, 4 core, 3 clínica) + Prometheus + Grafana |

> [!note] Consumo
> Con 8 servicios, Prometheus y Grafana la máquina queda al límite de RAM. Para
> S15 basta con `run\start-all.ps1 -CoreOnly` si se necesita liberar memoria
> (omite la clínica 8085–8087).

## Versiones del proyecto (sin cambios)

| Componente | Versión |
|---|---|
| Java | 25.0.5.1 (JDK portable `run\tools\jdk25`) |
| Spring Boot | 4.1.2 |
| Spring Cloud | 2025.1.4 |
| Resilience4j | 2.4.0 (`resilience4j-spring-boot4`) |
| MySQL | 8.4.13 (portable) |
| Maven | 3.9.16 (portable) |

Enlaces: [[35 Prometheus]] · [[36 Grafana]] · [[38 S15 - Pruebas y capturas]]
