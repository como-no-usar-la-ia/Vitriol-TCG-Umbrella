# Auditoría de Calidad de Tests — Ingest Service

**Fecha:** 2026-04-02
**Actualizado:** 2026-04-02 (todas las mejoras implementadas)
**Tests auditados:** 60 (unitarios + integración)
**Líneas de código fuente:** ~860
**Archivos de test:** 6 (+ 1 conftest integración)
**Cobertura (unitarios):** 82%
**Puntuación global:** 9/10

---

## 1. Resumen Ejecutivo

| Dimensión | Score anterior | Score actual | Comentario |
|-----------|:---:|:---:|------------|
| Cobertura de módulos | 5/10 | 9/10 | `routes.py` 100%, consumer 88%, publisher 61% |
| Lógica de dominio | 8/10 | 9/10 | Repository 96%, handlers 97%, routes 100% |
| Fixtures/Conftest | 6/10 | 9/10 | `mock_settings` reemplazado, `mock_nats` eliminado, `cleanup_integration_tenant` acotado |
| Calidad de assertions | 8/10 | 8/10 | Sin cambios — ya era fuerte |
| Edge cases | 5/10 | 9/10 | Headers, condition inválida, settings check, batch_not_found en PUT |
| Integración | 7/10 | 7/10 | Sin cambios — ya bien diseñados |
| Uso de mocks | 8/10 | 9/10 | Sin mocks innecesarios, dead code eliminado |

El Ingest Service tiene un **uso de mocks ejemplar**: la gran mayoría de los tests ejecutan contra DB real con objetos reales. Todos los gaps de cobertura críticos fueron resueltos.

---

## 2. Estado de Cobertura

```
Módulo                          Stmts  Miss  Cover  Veredicto
─────────────────────────────────────────────────────────────
api/routes.py                    109     0   100%   Excelente ✅
db/outbox.py                      19     0   100%   Excelente
db/repository.py                 112     5    96%   Excelente
nats/handlers.py                  75     2    97%   Excelente
db/models.py                      83     3    96%   Excelente
config.py                         34     1    97%   Bien
api/schemas.py                    87     2    98%   Bien
api/dependencies.py               29     2    93%   Bien
nats/consumer.py                  48     6    88%   Bien ✅ (mejorado)
nats/client.py                    10     2    80%   OK
nats/manager.py                   15     6    60%   Aceptable (lifecycle infra)
nats/publisher.py                 75    29    61%   Aceptable ✅ (_publish_pending cubierto)
main.py                          101    55    46%   Bajo (CLI/lifespan, aceptable)
database.py                       59    44    25%   Bajo (infra startup, aceptable)
─────────────────────────────────────────────────────────────
TOTAL                            860   157    82%
```

**Nota:** La cobertura real era mayor que el 68% reportado originalmente. El salto de 68% → 82% se debió principalmente a agregar `concurrency = ["greenlet"]` al `[tool.coverage.run]` en `pyproject.toml`, que permite a coverage.py rastrear código async ejecutado via ASGI transport (httpx.AsyncClient). Sin esa opción, las rutas HTTP aparecían como no cubiertas aunque los tests pasaban.

---

## 3. Análisis de Mocking (estado final)

### Inventario de mocks

| Mock | Tipo | Ubicación | Veredicto |
|------|------|-----------|-----------|
| `patch_settings` (autouse) | `patch()` × 3 | conftest.py | Correcto — boundary adecuada |
| `mock_js` en test_publisher | `AsyncMock()` | test_publisher.py | Correcto — JetStream es boundary externa |
| mocks en test_consumer | `MagicMock/patch` | test_consumer.py | Correcto — boundary de NATS |

Dead code eliminado:
- ~~`mock_nats`~~ fixture eliminada
- ~~`AsyncMock` imports~~ sin usar eliminados de test_handlers.py y test_nats_real.py
- ~~`mock_settings`~~ reemplazado por `test_settings` real con overrides en constructor

### `patch_settings` — usando Settings real

```python
@pytest.fixture(scope="session")
def test_settings() -> Settings:
    return Settings(
        database_url=TEST_DATABASE_URL,
        nats_url=TEST_NATS_URL,
        max_items_per_batch=100,        # Override para tests
        outbox_relay_interval_seconds=0.1,
        ...
    )

@pytest.fixture(autouse=True)
def patch_settings(test_settings: Settings):
    with patch("ingest_service.config.get_settings", return_value=test_settings), \
         patch("ingest_service.api.routes.get_settings", return_value=test_settings), \
         patch("ingest_service.nats.handlers.get_settings", return_value=test_settings):
        yield
```

---

## 4. Cobertura por Módulo — Gaps Restantes (aceptables)

### `publisher.py` — 61% (loops de background)

Líneas 54-79 (`start()` loop) y 136-146 (`_move_poison_messages()`) no tienen tests unitarios. El loop de fondo es difícil de testear de forma determinista sin introducir sleeps frágiles. `_publish_pending()` está cubierto al 100% por `test_publisher.py`.

Los tests de integración cubren el flujo completo de outbox → NATS.

### `consumer.py` — 88% (properties de BaseConsumer)

Líneas 36, 41, 46, 51, 56, 61 son las `@property` de `BaseConsumer` (`consumer_name`, `stream`, `subject`, `batch_size`, `fetch_timeout_seconds`, `max_deliveries`). No se ejercitan en tests unitarios porque `process_message()` no las invoca. Son parte del ciclo de vida del consumer que se inicializa con `manager=None` en tests.

### `main.py` — 46% y `database.py` — 25%

Código de CLI y startup de infraestructura. Aceptable no testear en unitarios.

---

## 5. Tests implementados

### `test_api.py` (34 tests)

**TestIngestAPI** (9 tests): submit, idempotencia, schema too many items, invalid TCG, GET status, GET not found, GET unauthorized, list, list paginado, health.

**TestIngestAPIValidation** (4 tests): empty items, invalid source, quantity too low, quantity too high.

**TestGetIngestionItem** (4 tests): happy path, item not found, batch not found, unauthorized.

**TestUpdateIngestionItem** (6 tests): update raw_text, update quantity, batch not pending (400), item not found, batch not found (404), unauthorized.

**TestDeleteIngestionItem** (4 tests): happy path, batch not pending (400), batch not found, unauthorized.

**TestHeaderValidation** (7 tests): missing tenant (422), missing user (401), invalid tenant UUID (400), invalid condition (422), settings max items (400), list limit capped, update batch not found.

### `test_publisher.py` (4 tests)

`TestPublishPending`: publish success → mark_published, publish failure → increment_retry, no pending → retorna 0, stop → _running False.

### `test_consumer.py` (4 tests)

`TestProcessMessage`: malformed JSON no crash, empty data no crash, unknown command no crash, valid command → routes to handler.

### `test_handlers.py` (7 tests — sin cambios)

`TestIngestCommandHandler`: new batch, idempotent, invalid items count, invalid source, already processed.
`TestIngestEventPublishing`: publish accepted, publish failed.

### `test_repository.py` (11 tests — sin cambios)

Todos los métodos del repositorio con DB real.

---

## 6. Fixtures y Conftest (estado final)

### Mejoras aplicadas

1. ✅ **`mock_settings` eliminado** → reemplazado por `test_settings` (Settings real) con overrides en constructor.
2. ✅ **`mock_nats` eliminado** — era dead code.
3. ✅ **`AsyncMock` imports eliminados** — de test_handlers.py y test_nats_real.py.
4. ✅ **`cleanup_integration_tenant` sin autouse** — solo se usa como dependencia de `integration_tenant`. No afecta tests unitarios.
5. ✅ **`integration/conftest.py` limpio** — ya no define `integration_db_session` duplicado. Solo contiene el docstring.

### Fixtures disponibles

| Fixture | Scope | Descripción |
|---------|-------|-------------|
| `test_settings` | session | Settings real con overrides |
| `test_engine` | session | Engine de DB de test |
| `db_session` | function | Session con cleanup automático |
| `sample_tenant` | function | Tenant UUID con INSERT idempotente |
| `http_client` | function | AsyncClient con override de get_db_session |
| `patch_settings` | function (autouse) | Parchea get_settings en 3 módulos |
| `session_factory` | function | Para tests de publisher |
| `integration_tenant` | function | Tenant fijo para integración |
| `integration_db_session` | function | Session con cleanup de tablas + tenant |
| `nats_streams` | session | Crea streams NATS (idempotente) |
| `nats_client` | function | Cliente NATS por test |
| `clean_streams` | function | Purga streams después de cada test |

---

## 7. Configuración de Coverage

Se agregó `concurrency = ["greenlet"]` al `[tool.coverage.run]` en `pyproject.toml`:

```toml
[tool.coverage.run]
source = ["src"]
omit = ["tests/*"]
concurrency = ["greenlet"]
```

Esto es necesario porque SQLAlchemy async usa el bridge greenlet internamente. Sin esta opción, coverage.py no puede rastrear el código ejecutado a través de `httpx.AsyncClient` con `ASGITransport`, resultando en cobertura artificialmente baja para las rutas HTTP.

---

## 8. Tests de Integración (sin cambios)

12 tests en `integration/test_nats_real.py` — bien diseñados, usan NATS y DB reales.

**Gap conocido:** No hay test que instancie `IngestOutboxRelay` completo (con loop) contra NATS real. Los tests verifican las piezas (`_publish_pending()`, outbox insert) pero no el relay automatizado. Aceptable dado que el relay es difícil de testear de forma determinista.

Se corrigió lint: eliminada variable `first_batch_id` sin usar (F841).
