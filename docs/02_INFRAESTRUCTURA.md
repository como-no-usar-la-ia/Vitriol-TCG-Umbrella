# Infraestructura MTCG

## Requisitos

- Docker Engine 20.10+
- Docker Compose v2+
- ~500MB de espacio en disco

## Inicio Rápido

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# (Opcional) Copiar y configurar variables de entorno
cp .env.example .env
# Editar .env para cambiar credenciales (obligatorio en producción)

# Levantar infraestructura base (postgres, nats, redis)
docker compose up -d

# Verificar estado (deben mostrar "healthy")
docker compose ps

# Ver logs en tiempo real
docker compose logs -f
```

> 📌 **Importante**: Los contenedores usan `restart: unless-stopped`, por lo que **se reinician automáticamente** al reiniciar Docker o el servidor. Solo se detienen si ejecutas `docker compose stop` o `docker compose down` manualmente.

## Servicios

### NATS JetStream

Message broker para comunicación event-driven. Autenticación habilitada con usuario/contraseña.

| Puerto | Protocolo | Uso |
|--------|-----------|-----|
| 4222 | NATS | Conexiones de clientes |
| 8222 | HTTP | Monitoreo y métricas |

**Conexión (con credenciales por defecto):**
```
__REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@localhost:4222
```

**Monitoreo:**
```
http://localhost:8222
http://localhost:8222/jsz    # JetStream info
http://localhost:8222/varz   # Variables del servidor
```

### PostgreSQL + pgvector

Base de datos relacional con extensión para búsqueda vectorial.

| Puerto | Protocolo | Uso |
|--------|-----------|-----|
| 5432 | PostgreSQL | Conexiones de clientes |

**Conexión:**
```
Host:     localhost
Puerto:   5432
Database: mtcg
Usuario:  mtcg
Password: __REDACTADO_CLAVE_EN_DATABASE_URL__
```

**Connection String:**
```
postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg
```

### Redis

Cache y rate limiting para el BFF. Autenticación habilitada con contraseña.

| Puerto | Protocolo | Uso |
|--------|-----------|-----|
| 6380 | Redis | Conexiones de clientes (mapeado desde 6379 interno) |

**Conexión (con credenciales por defecto):**
```
redis://:__REDACTADO_REDIS_PASSWORD__@localhost:6380
```

## NATS Streams

El sistema usa 4 streams de JetStream:

| Stream | Subjects | Retención | Propósito |
|--------|----------|-----------|-----------|
| `S_CMD` | `cmd.>` | WorkQueue, 24h | Comandos (solicitudes de trabajo) |
| `S_EVT` | `evt.>` | Limits, 7 días | Eventos de negocio |
| `S_SYS` | `sys.>` | Limits, 7 días | Eventos de sistema |
| `S_DLQ` | `dlq.>` | Limits, 30 días | Dead Letter Queue |

### Verificar Streams

```bash
# Listar streams (con credenciales por defecto)
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222

# Info de un stream específico
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats stream info S_EVT -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222
```

### Publicar Mensaje de Prueba

```bash
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats pub "evt.test.hello.v1" '{"message": "Hello MTCG!"}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222
```

### Suscribirse a Eventos

```bash
# Escuchar todos los eventos
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats sub "evt.>" -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222
```

## Esquema de Base de Datos

### Extensiones Habilitadas

| Extensión | Propósito |
|-----------|-----------|
| `vector` | Búsqueda por similitud vectorial (pgvector) |
| `uuid-ossp` | Generación de UUIDs |
| `pg_trgm` | Búsqueda fuzzy por trigramas |

### Tablas Principales

```
┌─────────────────────┐     ┌─────────────────────┐
│       game          │     │     game_format     │
│  (mtg, pokemon...)  │────▶│ (standard, modern)  │
└─────────────────────┘     └─────────────────────┘
          │
          ▼
┌─────────────────────┐     ┌─────────────────────┐
│   catalog_item      │────▶│ catalog_embedding   │
│  (cartas globales)  │     │   (vectores)        │
└─────────────────────┘     └─────────────────────┘
          │
          ▼
┌─────────────────────┐     ┌─────────────────────┐
│   user_library      │────▶│   library_item      │
│  (colecciones)      │     │ (cartas del usuario)│
└─────────────────────┘     └─────────────────────┘
```

### Conectar y Explorar

```bash
# Conectar con psql
docker exec -it mtcg-postgres psql -U mtcg -d mtcg

# Comandos útiles dentro de psql:
\dt                    # Listar tablas
\d+ catalog_item       # Describir tabla
SELECT * FROM game;    # Ver juegos
SELECT * FROM tenant;  # Ver tenants
```

### Datos Precargados

**Juegos:**
- `mtg` - Magic: The Gathering

**Formatos MTG:**
- Standard, Modern, Legacy, Vintage, Commander, Pioneer, Pauper

**Tenant:**
- `default` - Tenant de desarrollo

## Políticas de Reinicio Automático

**Todos los contenedores de infraestructura usan `restart: unless-stopped`**. Esto significa:

✅ **Se reinician automáticamente si:**
- El contenedor falla o se cierra inesperadamente
- El Docker daemon se reinicia
- El servidor se reinicia

❌ **NO se reinician si:**
- Los detienes manualmente con `docker compose stop` o `docker compose down`

### Verificar Estado al Reiniciar Servidor

Después de reiniciar tu máquina/servidor, verifica que los contenedores hayan arrancado:

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose ps

# Si no están corriendo, levántalos:
docker compose up -d

# Verificar salud específica de cada servicio
docker ps --filter "name=mtcg" --format "table {{.Names}}\t{{.Status}}"
```

### Resumen de Comandos Docker Compose

| Comando | Efecto | Datos | Reinicio Automático |
|---------|--------|-------|---------------------|
| `docker compose up -d` | Crea e inicia contenedores | ✅ Mantiene | ✅ Habilitado |
| `docker compose stop` | Detiene contenedores | ✅ Mantiene | ❌ Deshabilitado |
| `docker compose start` | Inicia contenedores detenidos | ✅ Mantiene | ✅ Habilitado |
| `docker compose restart` | Reinicia contenedores | ✅ Mantiene | ✅ Habilitado |
| `docker compose down` | Detiene y elimina contenedores | ✅ Mantiene volúmenes | ❌ Deshabilitado |
| `docker compose down -v` | Detiene, elimina todo | ❌ **BORRA DATOS** | ❌ Deshabilitado |

**Recomendación:**
- Para **detener temporalmente**: usa `docker compose stop`
- Para **desarrollo diario**: usa `docker compose up -d` / `docker compose down`
- Para **reset completo**: usa `docker compose down -v` (⚠️ borra base de datos)

## Operaciones Comunes

### Levantar Infraestructura Base

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Solo infraestructura base (postgres, nats, redis)
docker compose up -d

# Verificar que estén saludables
docker compose ps
```

### Levantar Servicios Adicionales (Perfiles)

El proyecto usa perfiles de Docker Compose para organizar los servicios en grupos:

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Servicios HTTP API (bff, catalog, library, ingest, search, nginx)
docker compose --profile services up -d

# Workers NATS (consumers, outbox relays) - __REDACTADO_AUTH__s para flujo E2E completo
docker compose --profile workers up -d

# Observabilidad (prometheus, grafana, loki, tempo, etc.)
docker compose --profile observability up -d

# Todo junto (infra + services + workers + observability)
docker compose --profile all up -d

# O usar el Makefile (si existe)
make dev      # infra + services
make e2e      # infra + services + workers
make full     # todo
```

**Contenedores por Perfil:**

| Perfil | Contenedores | Descripción |
|--------|--------------|-------------|
| **(base)** | postgres, nats, redis, nats-setup | Infraestructura crítica (siempre necesaria) |
| `services` | bff, catalog, library, ingest, search, nginx | APIs HTTP |
| `workers` | ingest-outbox, catalog-consumer, catalog-outbox, library-consumer, library-outbox | Procesamiento asíncrono NATS |
| `observability` | prometheus, grafana, loki, promtail, tempo, alertmanager, cadvisor, node-exporter, postgres-exporter, pyroscope, uptime-kuma | Monitoreo y métricas |

**Arquitectura de Dependencias:**
```
Infraestructura Base (postgres, nats, redis)
    ↓
Servicios HTTP (bff, catalog, library, etc.)
    ↓
Workers NATS (consumers, outbox relays)
    ↓
Observabilidad (opcional - monitoreo)
```

### Detener Contenedores

```bash
# Detener sin eliminar contenedores (puedes reiniciar con 'up')
docker compose stop

# Detener y eliminar contenedores (mantiene volúmenes/datos)
docker compose down

# Detener servicios específicos
docker compose stop postgres nats redis
```

### Reiniciar Servicios

```bash
# Reiniciar todos los servicios
docker compose restart

# Reiniciar servicios específicos
docker compose restart postgres
docker compose restart nats
```

### Ver Logs de un Servicio

```bash
docker compose logs -f nats      # Solo NATS
docker compose logs -f postgres  # Solo PostgreSQL
docker compose logs -f redis     # Solo Redis

# Ver logs de todos los servicios
docker compose logs -f

# Ver últimas 100 líneas
docker compose logs --tail=100
```

### Reset Completo (⚠️ Borra Datos)

```bash
# Detener y eliminar todo (contenedores + volúmenes)
docker compose down -v

# Levantar de nuevo desde cero
docker compose up -d

# Recrear streams de NATS
docker compose up nats-setup
```

### Recrear Streams de NATS

```bash
docker compose up nats-setup
```

### Verificar Salud de Contenedores

```bash
# Vista general de todos los contenedores MTCG
docker ps -a --filter "name=mtcg" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# Contar contenedores por estado
echo "=== Resumen de Estado ==="
echo "Healthy: $(docker ps --filter 'name=mtcg' --filter 'health=healthy' | wc -l)"
echo "Unhealthy: $(docker ps --filter 'name=mtcg' --filter 'health=unhealthy' | wc -l)"
echo "Starting: $(docker ps --filter 'name=mtcg' --filter 'health=starting' | wc -l)"
echo "Total corriendo: $(docker ps --filter 'name=mtcg' | wc -l)"

# Verificar infraestructura base específicamente
docker ps --filter "name=mtcg-postgres" --filter "name=mtcg-nats" --filter "name=mtcg-redis"

# Ver healthcheck detallado de un contenedor
docker inspect mtcg-postgres --format='{{.State.Health.Status}}'
```

### Diagnosticar Contenedores que No Inician

```bash
# Ver últimos logs de un contenedor problemático
docker compose logs --tail=50 bff

# Ver logs en tiempo real de múltiples servicios
docker compose logs -f bff catalog library

# Inspeccionar configuración de un contenedor
docker inspect mtcg-bff

# Ver variables de entorno de un contenedor
docker exec mtcg-bff env | grep -E "(DATABASE|NATS|REDIS)"
```

## Troubleshooting

### Los servicios no arrancan o están en "Restarting"

**Síntoma:** `mtcg-bff`, `mtcg-catalog`, u otros servicios están en estado `Restarting` o `Unhealthy`

**Causa:** Probablemente la infraestructura base (postgres, nats, redis) no está corriendo.

```bash
# 1. Verificar qué contenedores están corriendo
docker ps -a | grep mtcg

# 2. Buscar específicamente la infraestructura base
docker ps | grep -E "mtcg-(postgres|nats|redis)"

# 3. Si no aparecen, levantarlos:
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose up -d

# 4. Esperar a que estén saludables (30-60 segundos)
docker compose ps

# 5. Verificar logs si hay problemas
docker compose logs postgres nats redis
```

### PostgreSQL no acepta conexiones

```bash
# Verificar que está corriendo
docker compose ps

# Ver logs
docker compose logs postgres

# Verificar healthcheck
docker inspect mtcg-postgres | grep -A 10 Health

# Reiniciar solo PostgreSQL
docker compose restart postgres

# Si persiste, recrear el contenedor
docker compose up -d --force-recreate postgres
```

### NATS no tiene streams

```bash
# Verificar streams existentes
docker run --rm --network infra_mtcg-network natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@nats:4222

# Re-ejecutar setup
docker compose rm -f nats-setup
docker compose up nats-setup

# Verificar que se crearon
docker run --rm --network infra_mtcg-network natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@nats:4222
```

### Redis no responde

```bash
# Verificar estado
docker compose ps redis

# Test de conexión (debe responder "PONG")
docker exec mtcg-redis redis-cli -a __REDACTADO_REDIS_PASSWORD__ ping

# Ver logs
docker compose logs redis

# Reiniciar
docker compose restart redis
```

### Listar todos los contenedores del proyecto

```bash
# Solo contenedores MTCG corriendo
docker ps --filter "name=mtcg"

# Todos los contenedores MTCG (incluyendo detenidos)
docker ps -a --filter "name=mtcg"

# Con formato de tabla limpio
docker ps -a --filter "name=mtcg" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
```

### Limpiar todo y empezar de nuevo

```bash
# Opción 1: Mantener datos
docker compose down
docker compose up -d

# Opción 2: Reset completo (⚠️ borra todos los datos)
docker compose down -v --remove-orphans
docker compose up -d

# Recrear streams de NATS después del reset
docker compose up nats-setup
```

## Variables de Entorno

Todas las credenciales se configuran mediante variables de entorno con valores por defecto para desarrollo.
Copiar `infra/.env.example` a `infra/.env` y modificar los valores para cada entorno.

### Infraestructura

| Variable | Default | Descripción |
|----------|---------|-------------|
| `POSTGRES_USER` | `mtcg` | Usuario de PostgreSQL |
| `POSTGRES_PASSWORD` | `__REDACTADO_CLAVE_EN_DATABASE_URL__` | Contraseña de PostgreSQL |
| `POSTGRES_DB` | `mtcg` | Nombre de la base de datos |
| `REDIS_PASSWORD` | `__REDACTADO_REDIS_PASSWORD__` | Contraseña de Redis |
| `NATS_USER` | `mtcg` | Usuario de NATS |
| `NATS_PASSWORD` | `__REDACTADO_NATS_PASSWORD__` | Contraseña de NATS |

### BFF / Seguridad

| Variable | Default | Descripción |
|----------|---------|-------------|
| `BFF_JWT_SECRET_KEY` | `dev-secret-...` | Clave para firmar JWT (**cambiar en prod**) |
| `BFF_CORS_ORIGINS` | `["http://localhost:3000",...]` | Orígenes CORS permitidos |

### Observabilidad

| Variable | Default | Descripción |
|----------|---------|-------------|
| `GF_SECURITY_ADMIN_USER` | `admin` | Usuario admin de Grafana |
| `GF_SECURITY_ADMIN_PASSWORD` | `admin` | Contraseña admin de Grafana |
| `GF_SERVER_ROOT_URL` | `http://localhost:3000` | URL raíz de Grafana |
| `ENVIRONMENT` | `development` | Entorno (`development`, `staging`, `production`) |

### Tests (variables opcionales)

| Variable | Default | Descripción |
|----------|---------|-------------|
| `TEST_DATABASE_URL` | `postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test` | URL de BD para tests |
| `TEST_NATS_URL` | `__REDACTADO_NATS_USER_PASS__//localhost:4222` | URL de NATS para tests |
| `TEST_REDIS_URL` | `redis://localhost:6379/15` | URL de Redis para tests |

> ⚠️ **Producción**: Los valores `__REDACTADO_CLAVE_EN_DATABASE_URL__`, `__REDACTADO_REDIS_PASSWORD__` y `__REDACTADO_NATS_PASSWORD__` son detectados como inseguros por `mtcg_common.security.config_validator` y serán rechazados en entornos `production`/`staging`.
