# Auditoría de Infraestructura y Tests

> **Actualizado:** 2026-04-10 | Migraciones ahora usan Alembic (17 versiones). Agregados Auth (8008) y Rules (8007). Existe `docker-compose.test.yml` para NATS aislado en tests.

**Fecha:** 2026-02-18 | **Proyecto:** ProyectoMagicTCG

---

## Resumen ejecutivo

| Aspecto | Detalle |
|---|---|
| **DB de runtime** | `mtcg` — usada por todos los servicios en Docker |
| **DB de tests** | `mtcg_test` — usada por `pytest` local, creada por los conftest |
| **Instancia PostgreSQL** | Una sola (`mtcg-postgres`) que aloja ambas bases |
| **NATS en tests** | Real (localhost:4222) — no mockeado en tests de integración |
| **`make dev`** | Infra + 7 APIs HTTP (sin workers) |
| **`make e2e`** | Infra + 7 APIs HTTP + 6 workers NATS |
| **`make full`** | Todo lo anterior + stack de observabilidad completo |
| **`make demo`** | Igual a `make e2e` + warmup del modelo de búsqueda semántica |

---

## Qué levanta cada comando

### `make dev` — Desarrollo cotidiano

```
docker compose -f docker-compose.yml -f docker-compose.services.yml up -d
```

**Contenedores (12 total):**

**Infraestructura base** (`docker-compose.yml`):
| Contenedor | Puerto | Imagen |
|---|---|---|
| `mtcg-postgres` | 5432 | pgvector/pgvector:pg16 |
| `mtcg-nats` | 4222 / 8222 (monitor) | nats:2.10-alpine |
| `mtcg-redis` | 6380 | redis:7-alpine |
| `mtcg-nats-setup` | — | natsio/nats-box (one-shot) |

**Servicios HTTP** (`docker-compose.services.yml`):
| Contenedor | Puerto | Propósito |
|---|---|---|
| `mtcg-bff` | 8000 | API Gateway (hot-reload habilitado) |
| `mtcg-catalog` | 8001 | Normalización de cartas |
| `mtcg-library` | 8002 | Inventario de usuario |
| `mtcg-ingest` | 8003 | Aceptación de ingestas |
| `mtcg-search` | 8004 | Búsqueda full-text |
| `mtcg-ocr` | 8005 | Extracción de texto OCR |
| `mtcg-vector` | 8006 | Búsqueda semántica / embeddings |
| `mtcg-rules` | 8007 | Validación de formatos y ban lists |
| `mtcg-auth` | 8008 | Autenticación JWT, registro, login |
| `mtcg-nginx` | 8888 / 8443 | Reverse proxy |

**Qué NO tiene:** workers NATS. Los eventos publicados por los servicios van al stream de NATS pero nadie los consume. No hay flujo E2E Ingest → Catalog → Library.

**Cuándo usarlo:** Desarrollo de APIs, cambios de código (hot-reload en BFF, restart manual en el resto), testing de endpoints individuales.

---

### `make e2e` — Tests de integración end-to-end

```
docker compose -f docker-compose.yml -f docker-compose.services.yml -f docker-compose.workers.yml up -d
```

**Todo lo de `make dev` más 6 workers:**

| Contenedor | Comando | Rol en el flujo |
|---|---|---|
| `mtcg-ingest-outbox` | `ingest_service.main outbox-relay` | Lee outbox de ingest → publica a NATS |
| `mtcg-catalog-consumer` | `catalog_service.main consumer` | Consume `evt.ingest.accepted.v1` → resuelve carta |
| `mtcg-catalog-outbox` | `catalog_service.main outbox-relay` | Lee outbox de catalog → publica a NATS |
| `mtcg-library-consumer` | `library_service.main consumer` | Consume `evt.catalog.resolved.v1` → agrega a colección |
| `mtcg-library-outbox` | `library_service.main outbox-relay` | Lee outbox de library → publica a NATS |
| `mtcg-vector-consumer` | `vector_service.main consumer` | Consume eventos → indexa embeddings |

Con esto activo, el flujo completo Ingest → Catalog → Library funciona de punta a punta (15-20 segundos promedio).

**Cuándo usarlo:** Verificación de flujos E2E, desarrollo de workers, pruebas manuales del flujo de escaneo completo.

---

### `make full` — Stack completo

```
docker compose -f docker-compose.yml -f docker-compose.services.yml \
               -f docker-compose.workers.yml -f docker-compose.observability.yml up -d
```

**Todo lo de `make e2e` más el stack de observabilidad:**

| Servicio | Puerto | Propósito |
|---|---|---|
| Grafana | 3000 | Dashboards (admin/admin) |
| Prometheus | 9090 | Métricas |
| Loki | 3100 | Agregación de logs |
| Tempo | 3200 | Distributed tracing |
| Alertmanager | 9093 | Alertas |
| Pyroscope | 4040 | Profiling continuo |
| Uptime Kuma | 3001 | Monitor de uptime |
| cAdvisor | 8080 | Métricas de contenedores |
| Postgres Exporter | 9187 | Métricas de PostgreSQL |

**Cuándo usarlo:** Debugging de performance, demos con métricas, revisión de logs centralizados.

---

### `make demo` — Demo con warmup

```
# Mismos contenedores que make e2e
docker compose -f docker-compose.yml -f docker-compose.services.yml \
               -f docker-compose.workers.yml up -d

# + warmup automático (sleep 8s luego curl al vector service)
curl -sf -X POST http://localhost:8006/vector/search \
  -H 'Content-Type: application/json' \
  -d '{"query":"warmup","limit":1}'
```

Idéntico a `make e2e` en contenedores, pero espera 8 segundos y luego hace una búsqueda de warmup para que el modelo `intfloat/multilingual-e5-large` quede cargado en memoria antes de que lleguen usuarios reales. Sin warmup, la primera búsqueda tarda 30-60 segundos.

También imprime la IP local de la máquina para conectar dispositivos en la misma red WiFi.

---

### Targets auxiliares

| Target | Descripción |
|---|---|
| `make infra` | Solo PostgreSQL + NATS + Redis (sin servicios) |
| `make workers` | Solo workers (requiere que `make dev` esté corriendo) |
| `make obs` | Solo observabilidad (requiere el resto corriendo) |
| `make down` | Para todos los contenedores (los 4 compose files) |
| `make clean` | Para + elimina volúmenes (⚠️ borra toda la data) |
| `make restart` | `make down && make dev` |
| `make rebuild` | Rebuild de imágenes sin cache + `make dev` |
| `make logs` | `docker compose logs -f` de todos los archivos |
| `make logs-services` | Logs solo de infra + servicios |
| `make logs-workers` | Logs solo de workers |
| `make ps` | Lista contenedores con estado y puertos |
| `make health` | Verifica health endpoints de todos los servicios |
| `make validate` | Valida la configuración de todos los compose files |

---

## Cuándo se usa cada base de datos

### `mtcg` — Base de datos de runtime

**Quién la crea:** Los init scripts de PostgreSQL en `infra/postgres/init/` (25 archivos SQL, ejecutados en orden al primer arranque del contenedor).

**Quién la usa:**
- Todos los contenedores de servicios y workers en Docker
- Variable de conexión: `DATABASE_URL=postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@postgres:5432/mtcg`
- Hostname `postgres` (dentro de la red Docker `mtcg-network`)

**Contenido:**
- Schema completo (26 migraciones aplicadas)
- 112,145 cartas MTG + 921 Lairen TCG importadas
- 37,165 embeddings vectoriales
- Usuario demo: `test@example.com` / `demo2@example.com`
- Datos de colección, mazos, ubicaciones de usuarios reales

**Cuándo se resetea:** Solo con `make clean` (elimina el volumen `postgres-data`). Es destructivo y requiere reimportar el catálogo.

---

### `mtcg_test` — Base de datos de tests

**Quién la crea:** Los `conftest.py` de cada microservicio, usando SQLAlchemy:
```python
engine = create_async_engine(
    "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"
)
async with engine.begin() as conn:
    await conn.run_sync(Base.metadata.create_all)
```

**Importante:** La DB `mtcg_test` debe existir previamente. Si no existe, los tests fallan. Crearla manualmente la primera vez:
```bash
docker exec mtcg-postgres psql -U mtcg -c "CREATE DATABASE mtcg_test;"
```

**Quién la usa:**
- `pytest` ejecutado localmente (fuera de Docker) en cualquier microservicio
- Variable: `TEST_DATABASE_URL` (env var) o hardcoded fallback a `localhost:5432/mtcg_test`
- Hostname `localhost` (acceso desde fuera de Docker)

**Contenido en runtime de tests:**
- Schema idéntico al de `mtcg` (creado por los modelos SQLAlchemy, no por init scripts)
- Solo datos de fixtures de test (tenant de prueba, cartas de muestra)
- Datos eliminados tras cada test (no entre runs completos)

**No contiene:**
- Datos reales de catálogo (no se importa nada)
- Usuarios reales
- Embeddings vectoriales

---

### Matriz completa de uso

| Contexto | DB | Host | Creada por |
|---|---|---|---|
| `make dev` / `make e2e` / `make full` | `mtcg` | `postgres:5432` | Init scripts SQL |
| `pytest` local (unit + integration) | `mtcg_test` | `localhost:5432` | `conftest.py` (SQLAlchemy) |
| Tests de BFF y OCR (unit) | Ninguna | — | Mock fixtures |
| `psql` manual / Adminer | Cualquiera | `localhost:5432` | — |

---

## Arquitectura de tests

### Clasificación por tipo

| Servicio | Unit | Integración | DB en tests | NATS en tests |
|---|---|---|---|---|
| **Ingest** | ✅ Mock NATS + DB | ✅ Real NATS + `mtcg_test` | `mtcg_test` | Real |
| **Catalog** | ✅ Mock todo | ✅ Real NATS + `mtcg_test` | `mtcg_test` | Real |
| **Library** | ✅ Mock NATS | ✅ Real NATS + `mtcg_test` | `mtcg_test` | Real |
| **Search** | ✅ Mock DB | ✅ Real `mtcg_test` | `mtcg_test` | No NATS |
| **BFF** | ✅ Mock todo | — | Mock | Mock |
| **OCR** | ✅ Sin DB/NATS | — | Ninguna | Ninguna |
| **Vector** | ✅ Mock DB | — | `mtcg_test` | No (aún) |

### Ciclo de vida de fixtures

```
pytest session inicia
    │
    ├─ [scope: session] Crear engine → Base.metadata.create_all() en mtcg_test
    ├─ [scope: session] Crear streams NATS (S_EVT, S_CMD, S_DLQ)
    │
    ├─ TEST 1
    │   ├─ [scope: function] Crear db_session
    │   ├─ [scope: function] Crear nats_client
    │   ├─ [scope: function] Insertar fixtures (tenant, cartas, etc.)
    │   ├─ → Ejecutar test
    │   └─ [scope: function, teardown] DELETE FROM tablas (orden FK correcto)
    │
    ├─ TEST 2
    │   └─ ... (igual que TEST 1)
    │
    └─ pytest session finaliza
        ├─ [scope: session, teardown] Cerrar engine
        └─ [scope: session, teardown] Cerrar conexiones NATS
           (streams NO se eliminan — persisten entre runs)
```

**Estrategia de cleanup:** No se hace `DROP TABLE` ni `DROP DATABASE` entre tests. Se hace `DELETE FROM tabla` en el orden correcto según foreign keys. El schema se reutiliza.

### URLs hardcodeadas en tests (fallbacks)

Todos los conftest usan el mismo patrón — variable de entorno con fallback:

```python
# DB
TEST_DATABASE_URL = os.environ.get(
    "TEST_DATABASE_URL",
    "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"
)

# NATS
TEST_NATS_URL = os.environ.get(
    "TEST_NATS_URL",
    "__REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@localhost:4222"
)

# Redis (BFF)
TEST_REDIS_URL = os.environ.get(
    "TEST_REDIS_URL",
    "redis://:__REDACTADO_REDIS_PASSWORD__@localhost:6380"
)
```

---

## Infraestructura de datos

### Init scripts de PostgreSQL (`infra/postgres/init/`)

25 archivos SQL ejecutados en orden al primer arranque del contenedor `mtcg-postgres`. Solo aplican a la DB `mtcg`.

| Archivo | Contenido |
|---|---|
| `01_extensions.sql` | uuid-ossp, pgvector |
| `02_schema_core.sql` | Tablas: tenant, game, game_format |
| `03_schema_catalog.sql` | Tablas: catalog_item, catalog_item_external_id |
| `04_schema_library.sql` | Tablas: user_library, library_item, location |
| `05_schema_ingestion.sql` | Tablas: ingestion_batch, ingestion_item |
| `06_schema_outbox.sql` | Tabla: outbox_event (transactional outbox pattern) |
| `07_schema_deck.sql` | Tablas: deck, deck_item |
| `08_schema_auth.sql` | Tabla: auth_user |
| `09` a `26` | Migraciones incrementales (índices, normalización de enums, columnas nuevas, vector(1024)) |
| `99_seed_test_user.sql` | Usuario `test@example.com` con hash bcrypt |

**Las migraciones usan Alembic** — hay 17 versiones en `infra/alembic/versions/` (2026-02-19 a 2026-03-20). Los scripts SQL en `init/` solo aplican al primer arranque del contenedor. Para migraciones subsiguientes:
```bash
cd infra && alembic upgrade head
```

### Volúmenes Docker

| Volumen | Contenido | Persiste entre `make down`? |
|---|---|---|
| `postgres-data` | Toda la DB `mtcg` (catálogo, colecciones, embeddings) | ✅ Sí |
| `nats-data` | Streams y mensajes NATS | ✅ Sí |
| `redis-data` | Cache de Redis | ✅ Sí |
| `vector-hf-cache` | Modelo HuggingFace descargado (~1.5GB) | ✅ Sí |

Solo se eliminan con `make clean` (usa `down -v`).

---

## Variables de entorno clave (`infra/.env`)

```bash
# PostgreSQL
POSTGRES_USER=mtcg
POSTGRES_PASSWORD=__REDACTADO_CLAVE_EN_DATABASE_URL__
POSTGRES_DB=mtcg                          # DB de runtime

# Redis
REDIS_PASSWORD=__REDACTADO_REDIS_PASSWORD__

# NATS
NATS_USER=mtcg
NATS_PASSWORD=__REDACTADO_NATS_PASSWORD__

# BFF
BFF_JWT_SECRET_KEY=dev-secret-...         # ⚠️ Cambiar en producción
BFF_CORS_ORIGINS=["http://localhost:3000","http://localhost:8080","http://localhost:8000"]

# Rate limiting (relajado para dev)
BFF_AUTH_RATE_LIMIT_MAX_PER_IP=100
BFF_AUTH_RATE_LIMIT_MAX_PER_EMAIL=20

# Observabilidad
GF_SECURITY_ADMIN_USER=admin
GF_SECURITY_ADMIN_PASSWORD=admin
ENVIRONMENT=development
```

No existe un `.env` para tests — los valores están hardcodeados como fallback en cada `conftest.py`.

---

## Guía de operaciones frecuentes

### Correr tests locales (requiere `make dev` corriendo)

```bash
# Verificar que mtcg_test existe (solo la primera vez)
docker exec mtcg-postgres psql -U mtcg -c "CREATE DATABASE mtcg_test;" 2>/dev/null || true

# Correr tests de un servicio
cd microservices/library
source .venv/bin/activate
pytest tests/ -v                      # Todos (unit + integration)
pytest tests/ -m "not integration"    # Solo unit
pytest tests/integration/ -v         # Solo integración
```

### Resetear mtcg_test entre runs si hay estado corrupto

```bash
docker exec mtcg-postgres psql -U mtcg -c "DROP DATABASE IF EXISTS mtcg_test;"
docker exec mtcg-postgres psql -U mtcg -c "CREATE DATABASE mtcg_test;"
# El schema se recrea solo al correr pytest
```

### Resetear mtcg completo (⚠️ borra catálogo + colecciones)

```bash
cd infra && make clean   # Requiere confirmación
make full                # Levanta todo de cero
# Luego reimportar catálogo:
docker exec mtcg-catalog python -m catalog_service.main import-catalog --game mtg
docker exec mtcg-catalog python -m catalog_service.main import-catalog --game lairen
# Luego re-indexar embeddings:
docker exec mtcg-vector python -m vector_service.main index-all
```

### Ver qué está corriendo

```bash
cd infra && make ps
# o
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
```

---

## Notas sobre `docker-compose.override.yml`

Existe un `docker-compose.override.yml` en `infra/` pero está intencionalmente vacío. Solo documenta que el comportamiento default de `docker compose up` (sin el Makefile) incluye infra + servicios. El Makefile es la interfaz recomendada.

---

## Hallazgos y observaciones

### Lo que funciona bien
- Clara separación entre `mtcg` (runtime) y `mtcg_test` (tests)
- Fixtures con scope correcto (session para schema, function para data)
- Tests de integración usan NATS real — validan el contrato de mensajería real
- Cleanup en orden correcto de FK evita errores de constraint
- UUIDs deterministas en tests (via `uuid5`) garantizan idempotencia

### Puntos a tener en cuenta
- **`mtcg_test` no se crea automáticamente** — hay que crearla manualmente la primera vez o si se hace `make clean`
- **Init scripts solo aplican a `mtcg`** — el schema de `mtcg_test` se genera desde los modelos SQLAlchemy, no desde los SQL files. Si hay una migración nueva, se aplica automáticamente a `mtcg_test` (porque SQLAlchemy lee los modelos actualizados) pero hay que aplicarla manualmente a `mtcg` con Alembic
- **Existe `docker-compose.test.yml`** — provee NATS aislado en puerto 4223 para tests de integración sin interferir con el ambiente de dev
- **Las migraciones usan Alembic** — ver `infra/alembic/` con 17 versiones
