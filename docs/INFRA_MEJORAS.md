# Mejoras de Infraestructura
**Fecha:** 2026-02-18 | **Última actualización:** 2026-02-20

---

## Resumen

| # | Mejora | Prioridad | Estado |
|---|---|---|---|
| 1 | `make test-setup` — crear `mtcg_test` automáticamente | 🔴 Alta | ✅ Implementado |
| 2 | `make test` — correr todos los tests desde la raíz | 🔴 Alta | ✅ Implementado |
| 3 | Límite de memoria para Vector service | 🔴 Alta | ✅ Implementado |
| 4 | `make backup` / `make restore` + proteger `make clean` | 🔴 Alta | ✅ Implementado |
| 5 | `.env.test` centralizado | 🟡 Media | ✅ Creado |
| 6 | NATS separado para tests de integración | 🟡 Media | ✅ Implementado (Solución B) |
| 7 | Migraciones con Alembic | 🟡 Media | ✅ Completado (Opción A) |
| 8 | `make logs-svc SVC=<nombre>` | 🟢 Baja | ✅ Implementado |
| 9 | BFF `/readiness` con checks reales | 🟢 Baja | ✅ Implementado |
| 10 | Health gate en `nats-setup` | 🟢 Baja | ✅ Implementado |

**Estado final:** ✅ **Todos los 10 items completados y verificados.**

---

## Correcciones adicionales de tests (2026-02-20)

Durante la verificación del item #6, se descubrieron y corrigieron problemas adicionales de aislamiento en los tests:

### Problema 1: Tenant codes duplicados
- **Síntoma:** `UniqueViolationError: duplicate key value violates unique constraint "tenant_code_key"`
- **Causa:** ingest, library y catalog usaban el mismo código `"integration-test"`
- **Fix:** Códigos únicos por servicio:
  - Library: `"library-integration-test"`
  - Ingest: `"ingest-integration-test"`
  - Catalog: Ya usaba UUID único

### Problema 2: DB URL inconsistente en catalog
- **Síntoma:** Test pasa solo pero falla en suite
- **Causa:** `catalog/tests/integration/conftest.py` tenía default `mtcg` en lugar de `mtcg_test`
- **Fix:** Cambiado default a `mtcg_test`

### Problema 3: Sesión de producción en verificación
- **Síntoma:** `test_complete_ingestion_flow` reporta "No items were resolved"
- **Causa:** Verificación usaba `async_session_maker()` (producción) mientras handler escribía en `integration_db_session` (test)
- **Fix:** Verificación cambiada para usar `integration_db_session`

### Problema 4: Makefile bash vs sh
- **Síntoma:** Error `.env.test: not found`
- **Causa:** `. .env.test` es sintaxis bash pero make usa `/bin/sh`
- **Fix:** Wrapper con `bash -c '...'` explícito

**Resultado:** 37 tests de integración NATS pasando consistentemente (`make test-integration`)

---

## 🔴 Alta prioridad

### 1. `make test-setup` — Crear `mtcg_test` automáticamente

**Problema actual:** La base de datos `mtcg_test` no existe por defecto. Hay que crearla manualmente la primera vez o después de cada `make clean`. Si no existe, `pytest` falla con un error críptico de conexión en lugar de un mensaje claro.

**Solución:** Agregar un target en el Makefile que cree la DB si no existe (idempotente):

```makefile
test-setup: ## Create mtcg_test database (idempotent, safe to run multiple times)
    @echo "Setting up test database..."
    @docker exec mtcg-postgres psql -U $${POSTGRES_USER:-mtcg} \
        -c "CREATE DATABASE mtcg_test;" 2>/dev/null \
        && echo "✅ mtcg_test created" \
        || echo "ℹ️  mtcg_test already exists"
    @echo "Schema will be created automatically when running pytest."
```

Ejecutar una sola vez después de `make dev` o después de `make clean`.

---

### 2. `make test` — Correr todos los tests desde la raíz

**Problema actual:** Para correr los tests de todos los servicios hay que hacer `cd` a cada directorio, activar el venv y correr `pytest` manualmente. Es fácil olvidarse de algún servicio y no detectar regresiones.

**Solución:** Un target en el Makefile que itere por todos los microservicios:

```makefile
test: ## Run all tests across all microservices (requires make dev running)
    @echo "Running all tests..."
    @failed=0; \
    for svc in ingest catalog library search bff ocr vector; do \
        echo ""; \
        echo "━━━ $$svc ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"; \
        cd microservices/$$svc \
            && source .venv/bin/activate \
            && pytest tests/ -q --tb=__REDACTADO_INTERNAL_API_SECRET__ \
            || failed=$$((failed + 1)); \
        cd ../..; \
    done; \
    echo ""; \
    if [ $$failed -eq 0 ]; then \
        echo "✅ All services passed"; \
    else \
        echo "❌ $$failed service(s) had failures"; \
        exit 1; \
    fi

test-unit: ## Run only unit tests (no integration, no infra required)
    @for svc in ingest catalog library search bff ocr vector; do \
        echo "--- $$svc (unit) ---"; \
        cd microservices/$$svc \
            && source .venv/bin/activate \
            && pytest tests/ -m "not integration" -q --tb=__REDACTADO_INTERNAL_API_SECRET__; \
        cd ../..; \
    done
```

---

### 3. Límite de memoria para el Vector service

**Problema actual:** El servicio `vector` carga el modelo `intfloat/multilingual-e5-large` (~1.5GB en RAM) sin ningún límite de memoria configurado. En máquinas con RAM ajustada, puede consumir toda la memoria disponible y provocar OOM kills silenciosos en otros servicios.

**Comparativa de uso de RAM estimado por servicio:**
| Servicio | RAM estimada |
|---|---|
| vector | ~2-3 GB (modelo + runtime Python) |
| bff, catalog, library, ingest, search | ~150-300 MB cada uno |
| ocr | ~300-500 MB (modelos ONNX) |

**Solución:** Agregar `deploy.resources` al servicio `vector` en `docker-compose.services.yml`:

```yaml
# En el servicio vector:
deploy:
  resources:
    limits:
      memory: 4g        # Modelo (~1.5GB) + overhead Python + buffers de inferencia
    reservations:
      memory: 2g        # Garantiza que Docker reserve esta RAM al arrancar
```

Si la máquina tiene menos de 4GB disponibles, el servicio falla al arrancar con un error claro en lugar de degradar al resto del sistema.

---

### 4. `make backup` / `make restore` + proteger `make clean`

**Problema actual:** El catálogo tomó horas en importarse (112k cartas MTG + 921 Lairen + 37k embeddings vectoriales). Un `make clean` accidental borra el volumen `postgres-data` y requiere reimportar todo desde cero.

**Solución:** Targets de backup/restore y modificación de `make clean` para hacer backup automático:

```makefile
backup: ## Dump mtcg database to backups/ directory
    @mkdir -p backups
    @filename="backups/mtcg_$$(date +%Y%m%d_%H%M%S).sql"; \
    echo "Dumping mtcg database to $$filename..."; \
    docker exec mtcg-postgres pg_dump \
        -U $${POSTGRES_USER:-mtcg} \
        --no-password \
        mtcg > $$filename \
    && echo "✅ Backup saved: $$filename" \
    && ls -lh $$filename \
    || echo "❌ Backup failed"

restore: ## Restore database from latest backup in backups/ (DESTRUCTIVE)
    @latest=$$(ls -t backups/mtcg_*.sql 2>/dev/null | head -1); \
    if [ -z "$$latest" ]; then \
        echo "❌ No backups found in backups/"; exit 1; \
    fi; \
    echo "⚠️  Restoring from: $$latest"; \
    read -p "This will overwrite the mtcg database. Continue? [y/N] " -n 1 -r; \
    echo; \
    if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
        docker exec -i mtcg-postgres psql \
            -U $${POSTGRES_USER:-mtcg} \
            -d mtcg < $$latest \
        && echo "✅ Restore complete"; \
    else \
        echo "Cancelled."; \
    fi

# Modificar clean para hacer backup previo:
clean: backup ## Backup + stop containers and remove volumes (DESTRUCTIVE)
    @echo "⚠️  WARNING: This will delete all data (databases, logs, etc.)"
    @read -p "Are you sure? [y/N] " -n 1 -r; \
    echo; \
    if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
        echo "Cleaning up..."; \
        docker compose \
            -f docker-compose.yml \
            -f docker-compose.services.yml \
            -f docker-compose.workers.yml \
            -f docker-compose.observability.yml \
            down -v; \
        echo "✅ Cleaned up! Backup available in backups/"; \
    else \
        echo "Cancelled."; \
    fi
```

Agregar `backups/` al `.gitignore` del repo.

---

## 🟡 Media prioridad

### 5. `.env.test` centralizado

**Problema actual:** Las credenciales de test (`TEST_DATABASE_URL`, `TEST_NATS_URL`, `TEST_REDIS_URL`) están hardcodeadas como fallback en 4 archivos `conftest.py` distintos. Si cambian las credenciales de desarrollo (al pasar a staging, por ejemplo), hay que actualizar en múltiples lugares:

```
microservices/ingest/tests/conftest.py:28
microservices/library/tests/conftest.py:44
microservices/search/tests/conftest.py:24
microservices/vector/tests/conftest.py:11
```

**Solución:** Crear `infra/.env.test`:

```bash
# infra/.env.test — credenciales para pytest local
TEST_DATABASE_URL=postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test
TEST_NATS_URL=__REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@localhost:4222
TEST_REDIS_URL=redis://:__REDACTADO_REDIS_PASSWORD__@localhost:6380
```

Extender `make test` para que lo sourcea antes de correr pytest:
```makefile
test:
    @set -a; source infra/.env.test; set +a; \
    # ... resto del target
```

Los conftest.py ya leen de env var (`os.environ.get("TEST_DATABASE_URL", ...)`). Solo habría que eliminar los fallbacks hardcodeados una vez que `.env.test` esté en uso, para que un cambio de credenciales no pase desapercibido.

---

### 6. NATS separado para tests de integración ✅ IMPLEMENTADO

**Problema original:** Los tests de integración publican eventos a los mismos subjects NATS que usan los servicios corriendo (`S_EVT`, `S_CMD`, `evt.ingest.accepted.v1`, etc.). Si `make e2e` está levantado mientras se corren los tests, un worker real puede consumir un mensaje publicado por un test antes de que la aserción del test lo lea. Esto ya causó el test flaky `test_publish_failed`.

**Solución implementada (Solución B):** Instancia NATS separada para tests en puerto 4223.

**Archivos creados/modificados:**
- `infra/docker-compose.test.yml` - NATS de test en puerto 4223
- `infra/.env.test` - `TEST_NATS_URL=__REDACTADO_NATS_USER_PASS__//localhost:4223`
- `infra/Makefile` - Targets `test-infra`, `test-infra-down`, `test-integration`
- Conftests actualizados para usar `TEST_NATS_URL` en lugar de URLs hardcodeadas

**Correcciones adicionales requeridas (2026-02-20):**

Durante la verificación se descubrieron problemas de aislamiento adicionales:

1. **Tenant codes duplicados:**
   - `library/tests/integration/conftest.py`: `"integration-test"` → `"library-integration-test"`
   - `ingest/tests/conftest.py`: `"integration-test"` → `"ingest-integration-test"`

2. **DB URL inconsistente:**
   - `catalog/tests/integration/conftest.py`: Default cambiado de `mtcg` a `mtcg_test`

3. **Sesión de DB incorrecta:**
   - `catalog/tests/integration/test_nats_real.py`: Verificación cambiada de `async_session_maker()` a `integration_db_session`

4. **Makefile bash:**
   - Target `test-integration` envuelto en `bash -c '...'` para sourcing correcto de `.env.test`

**Uso:**
```bash
make test-infra       # Levantar NATS de test (puerto 4223)
make test-integration # Correr tests de integración con NATS aislado
make test-infra-down  # Detener NATS de test
```

**Beneficios:**
- Aislamiento total entre tests y workers reales
- Sin riesgo de que workers "roben" mensajes de tests
- Los tests son más confiables y menos flaky

---

### 7. Migraciones con Alembic ✅ COMPLETADO

**Estado:** ✅ **COMPLETADO** (Opción A implementada - 2026-02-19)

**Infraestructura creada:**
```
infra/alembic/
├── alembic.ini
├── env.py
├── script.py.mako
├── models/__init__.py
└── versions/
    └── 2fc13b966c44_initial_schema_from_models.py   ← schema generado desde modelos
```

**Lo que se hizo:**
- Base de datos `mtcg` recreada desde los modelos SQLAlchemy (Opción A)
- Migración inicial generada con `alembic revision --autogenerate`
- Extensiones agregadas: `uuid-ossp`, `vector`, `pg_trgm`
- Verificado que `alembic revision --autogenerate` genera 0 operaciones (modelos alineados con DB)

**Comandos disponibles:**
```bash
make alembic-upgrade       # Aplicar migraciones a mtcg
make alembic-upgrade-test  # Aplicar migraciones a mtcg_test
make alembic-current       # Ver versión actual
make alembic-revision MSG="descripción"  # Crear nueva migración
```

**Plan detallado original:** [`docs/PLAN_ALEMBIC_OPCION_A.md`](./PLAN_ALEMBIC_OPCION_A.md)

---

## 🟢 Baja prioridad

### 8. `make logs-svc` — Filtrar logs por servicio específico

**Problema actual:** `make logs` tira los logs de todos los contenedores mezclados. En debugging es ruidoso.

```makefile
logs-svc: ## Tail logs for a specific service. Usage: make logs-svc SVC=bff
    @if [ -z "$(SVC)" ]; then echo "Usage: make logs-svc SVC=<service>"; exit 1; fi
    docker logs -f mtcg-$(SVC) --tail=100
```

Uso: `make logs-svc SVC=bff`, `make logs-svc SVC=vector`, etc.

---

### 9. BFF `/readiness` con checks reales

**Problema actual:** El endpoint `/readiness` del BFF siempre retorna `true` sin verificar conectividad real a sus dependencias (`catalog`, `library`, `vector`, Redis).

**Archivo:** `microservices/bff/src/bff_service/api/routes/health.py:59-66`

**Solución:** Implementar checks reales en el endpoint:
- Ping a Redis (`redis.ping()`)
- HTTP GET a `/health` de cada servicio downstream (catalog, library, search, vector)
- Retornar 503 si alguno falla, con detalle de cuál

Esto hace que `make health` sea genuinamente útil para detectar servicios caídos antes de una demo o deploy.

---

### 10. Health gate en `nats-setup`

**Problema actual:** El contenedor `nats-setup` crea los streams NATS (`S_EVT`, `S_CMD`, `S_DLQ`, `S_SYS`) al arrancar. Si falla silenciosamente (por ejemplo, NATS no aceptó la configuración), los workers arrancan igual y empiezan a fallar con errores confusos de "stream not found".

**Solución:** Agregar un healthcheck al `nats-setup` que verifique que los streams existen antes de marcar el contenedor como `completed_successfully`:

```yaml
# En docker-compose.yml, servicio nats-setup:
command: >
  sh -c "
    # Crear streams (comando existente)
    nats stream add S_EVT ... &&
    nats stream add S_CMD ... &&
    nats stream add S_SYS ... &&
    nats stream add S_DLQ ... &&
    # Verificar que quedaron creados
    nats stream info S_EVT &&
    nats stream info S_CMD &&
    echo 'Streams verified OK'
  "
```

---

## Lo que NO cambiaría

Está bien como está y no vale el esfuerzo de cambiar:

| Aspecto | Por qué está bien |
|---|---|
| `depends_on` con `condition: service_healthy` | Implementado en todos los servicios correctamente |
| `restart: unless-stopped` en servicios y workers | Correcto para dev y producción-like |
| `start_period` calibrado por servicio | 10s APIs, 30s OCR, 60s Vector — valores adecuados |
| Redis con `maxmemory 256mb` + política LRU | Buen default para cache |
| Una sola instancia PostgreSQL para `mtcg` y `mtcg_test` | Separarlas en dos contenedores no aporta nada en este escenario |
| Volumen `vector-hf-cache` para modelos HuggingFace | Evita re-descargar el modelo (~1.5GB) en cada restart |
