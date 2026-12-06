# Auditoría de Calidad de Tests — Library Service

**Fecha:** 2026-04-02 · **Actualizado:** 2026-04-10
**Tests auditados:** ~184 (158 unitarios + 23 integración + 3 conftest helpers)
**Líneas de test:** ~8,300
**Archivos:** 16
**Puntuación global:** 7/10 *(era 6/10 antes de las mejoras de 2026-04-03)*

> **Nota:** El conteo original de 202 tests puede sobrecontar. Conteo verificado 2026-04-10: ~184 funciones `test_*`. Verificar con `grep -r "def test_" tests/ | wc -l`.

---

## 1. Resumen Ejecutivo

| Dimensión | Score | Comentario |
|-----------|------:|------------|
| Cobertura de endpoints | 7/10 | DeckCard CRUD agregado; 3 endpoints de items aún sin test |
| Lógica de dominio | 7/10 | Deckbuilder bien cubierto pero 100% contra mocks |
| Fixtures/Conftest | 7/10 | Buenos pero duplican mtcg-common-tests |
| Calidad de assertions | 7/10 | Error body verificado en los 4 casos débiles identificados |
| Edge cases | 4/10 | Faltan rollbacks, concurrencia, boundaries |
| Integración | 7/10 | Happy paths cubiertos, escenarios de fallo no |
| Uso de mocks | 7/10 | Correcto en general; spec= agregado a mocks del deckbuilder |

El Library Service tiene una **cultura de testing correcta**: handlers, repository, API y NATS se testean contra infraestructura real (DB PostgreSQL). El único punto de abuso de mocks es `test_deckbuilder.py`, que concentra el 97% de los mocks del servicio (274 de 297).

---

## 2. Análisis de Mocking

### Mapa de mocks por archivo

| Archivo | Mocks | DB real | Veredicto |
|---------|------:|:-------:|-----------|
| `test_repository.py` (14 tests) | 0 | Si | Excelente — CRUD contra DB real |
| `test_handlers.py` (8 tests) | 0 | Si | Excelente — handler + repo + DB real |
| `test_api.py` (15 tests) | 0 | Si | Excelente — HTTP → route → DB real |
| `test_deck_api.py` (25 tests) | 0 | Si | Correcto |
| `test_locations_api.py` (23 tests) | 0 | Si | Correcto |
| `test_deck_repository.py` (15 tests) | 0 | Si | Correcto |
| `test_observability.py` (9 tests) | 0 | Si | Correcto |
| `test_advanced_filters.py` (5 tests) | 0 | Si | Correcto |
| `test_nats.py` (9 tests) | 23 | Mixto | Correcto — mockea NATS transport, DB real |
| **`test_deckbuilder.py` (55 tests)** | **274** | **No** | **Abusivo** |

**Conclusión:** El 97% de los mocks están concentrados en un solo archivo. El resto del servicio se testea correctamente contra infraestructura real.

### Mocking en `test_nats.py` — Correcto

Los 23 mocks son justificados:

- `nats.connect` → mockeado porque no se quiere un servidor NATS real en tests unitarios
- `JetStreamContext` → usa `spec=JetStreamContext` (detecta errores de API)
- Operaciones de DB → reales (`test_outbox_relay_publishes_events` usa `db_session` real)
- Operaciones de lifecycle → mocks para controlar timing de start/stop

```python
# Ejemplo correcto: mock con spec + DB real
mock_js = Mock(spec=JetStreamContext)  # spec detecta métodos inexistentes
mock_js.publish = AsyncMock()
# ...
relay = OutboxRelay(mock_js, lambda: db_session, ...)  # DB real
published = await relay._publish_pending()
assert published == 1
```

### Mocking en `test_deckbuilder.py` — Abusivo

**Problema 1: Session sin spec — cualquier query devuelve lo mismo** ✅ *Corregido 2026-04-03*

```python
# ANTES (test_deckbuilder.py:39)
def mock_session() -> AsyncMock:
    return AsyncMock()  # Sin spec=AsyncSession

# DESPUÉS
def mock_session() -> AsyncMock:
    return AsyncMock(spec=AsyncSession)
```

**Problema 2: CatalogItem mockeado sin spec** ✅ *Corregido 2026-04-03*

```python
# ANTES
item = MagicMock()  # Sin spec=CatalogItem

# DESPUÉS
item = MagicMock(spec=CatalogItem)
```

Si `CatalogItem` renombra `canonical_name` o `get_colors()`, el mock ahora detecta el error en test time.

**Problema 3: Path principal nunca testeado** ⚠️ *Pendiente*

```python
# test_deckbuilder.py:228-240 — autouse fuerza fallback en TODOS los tests
@pytest.fixture(autouse=True)
def mock_rules_client(self):
    mock_client.validate_deck.side_effect = RulesServiceError("unavailable")
```

Ningún test del validator ejerce `_validate_via_rules_service()`. Solo se testea el fallback local. El camino feliz del Rules Service no tiene cobertura.

**Problema 4: Lógica pura testeada como si necesitara DB** ⚠️ *Pendiente*

Los métodos `_validate_deck_size()`, `_validate_card_copies()`, `_validate_banned_cards()`, `_validate_restricted_cards()`, `_validate_commander()` y `_validate_color_identity()` son funciones puras que reciben dicts y retornan issues. No necesitan session ni mocks — se podrían testear directamente pasando datos.

### Recomendaciones para mocking (pendientes)

1. ~~Agregar `spec=AsyncSession` y `spec=CatalogItem` a los mocks~~ ✅
2. **Extraer métodos `_validate_*` a funciones puras** y testearlas sin mock
3. **Tests que pasan por `validate()` completo** deberían usar DB real (como hacen handlers)
4. Agregar 1-2 tests que ejerzan `_validate_via_rules_service` (el path principal)
5. Quitar `autouse=True` del fixture `mock_rules_client` para que cada test elija

---

## 3. Endpoints sin Cobertura

### Library Items API (`routes.py`)

| Endpoint | Línea | Estado |
|----------|------:|--------|
| `GET /library` | 116 | ✅ Testeado |
| `GET /library/stats` | 356 | ✅ Testeado |
| `POST /library/items` | 374 | ✅ Testeado |
| `GET /library/items/{item_id}` | 475 | ✅ Testeado |
| `PATCH /library/items/{item_id}` | 553 | ✅ Testeado |
| `DELETE /library/items/{item_id}` | 736 | ✅ Testeado |
| `POST /library/items/batch` | 814 | ✅ Testeado |
| `POST /library/items/by-canonical-names` | 249 | ❌ Sin test |
| `GET /library/items/catalog-ids` | 327 | ❌ Sin test |
| `PUT /library/items/{item_id}/location` | 1184 | ❌ Sin test |

### Deck Routes (`deck_routes.py`)

| Endpoint | Línea | Estado |
|----------|------:|--------|
| `POST /decks` | 145 | ✅ Testeado |
| `GET /decks` | 182 | ✅ Testeado |
| `GET /decks/{deck_id}` | 229 | ✅ Testeado |
| `PATCH /decks/{deck_id}` | 269 | ✅ Testeado |
| `DELETE /decks/{deck_id}` | 328 | ✅ Testeado |
| `GET /decks/{deck_id}/items` | 375 | ✅ Testeado |
| `GET /decks/{deck_id}/stats` | 422 | ✅ Testeado |
| `POST /decks/{deck_id}/cards` | 614 | ✅ Testeado *(2026-04-03)* |
| `GET /decks/{deck_id}/cards` | 666 | ✅ Testeado *(2026-04-03)* |
| `PATCH /decks/{deck_id}/cards/{card_id}` | 702 | ✅ Testeado *(2026-04-03)* |
| `DELETE /decks/{deck_id}/cards/{card_id}` | 754 | ✅ Testeado *(2026-04-03)* |
| `POST /decks/{deck_id}/validate` | 780 | ❌ Sin test |
| `GET /decks/{deck_id}/analyze` | 839 | ❌ Sin test |
| `GET /decks/{deck_id}/suggestions` | 923 | ❌ Sin test |

### Locations API — ✅ 100% cubierto

Todos los endpoints de locations están testeados (CRUD + items + stats + assign).

---

## 4. Assertions Débiles

### Solo status code, sin body ✅ *Corregido 2026-04-03*

| Archivo | Test | Estado |
|---------|------|--------|
| `test_api.py` | `test_create_item_invalid_quantity` | ✅ Verifica `"detail" in data` |
| `test_locations_api.py` | `test_create_location_invalid_type` | ✅ Verifica `"detail" in data` |
| `test_locations_api.py` | `test_create_location_empty_name` | ✅ Verifica `"detail" in data` |
| `test_locations_api.py` | `test_update_item_location_invalid_location` | ✅ Verifica `"detail" in data` |

### Schema de response parcial ⚠️ *Pendiente*

| Archivo | Línea | Campos validados | Campos ignorados |
|---------|------:|-----------------|------------------|
| `test_api.py` | 85-89 | 4 (`catalog_item_id`, `quantity`, `condition`, `is_foil`) | ~11 (`id`, `card_name`, `image_uri`, `language`, `tags`, `notes`, `location_name`, `deck_name`, `is_sideboard`, `created_at`, `updated_at`) |
| `test_deck_api.py` | 34-39 | 4 (`name`, `description`, `card_count`, `is_archived`) | ~6 (`id`, `game_id`, `format_id`, `location_id`, `commander_id`, `created_at`) |
| `test_locations_api.py` | 143-146 | 3 (`id`, `name`, `location_type`) | ~4 (`library_id`, `description`, `created_at`, `updated_at`) |

---

## 5. Casos No Testeados

### Seguridad / Aislamiento

| Caso | Estado | Dónde falta |
|------|--------|-------------|
| Tenant isolation (items) | ✅ *2026-04-03* | `test_api.py::test_library_items_tenant_isolation` |
| Tenant isolation (locations) | ✅ *2026-04-03* | `test_locations_api.py::test_location_tenant_isolation` |
| 401 Unauthorized | ❌ | `test_api.py`, `test_locations_api.py` — solo decks lo tiene |
| 403 Forbidden (recurso ajeno) | ❌ | Lógica existe en `routes.py:499,578,759`, sin tests |

### Edge cases de dominio

| Caso | Estado | Impacto |
|------|--------|---------|
| Actualizar quantity a 0 | ❌ | `UpdateItemRequest` permite `ge=0`, sin test |
| DeckCard cascade delete | ❌ | ¿Se borran cartas al borrar deck? |
| Concurrent upsert (race condition) | ❌ | Dos handlers insertan misma carta simultáneamente |
| Transaction rollback en constraint violation | ❌ | ¿Qué pasa si upsert + audit falla parcialmente? |
| Restricted card con quantity=1 (legal en Vintage) | ❌ | Solo se testea el error, no el caso legal |
| Commander con color_identity NULL | ❌ | `_validate_color_identity` puede fallar |

### Integración

| Caso | Estado |
|------|--------|
| NATS caído → recovery | ❌ |
| DB connection timeout | ❌ |
| Race condition en consumer (`sleep(0.5)` hardcoded) | ⚠️ Frágil en `test_nats_e2e.py:570` |

---

## 6. Fixtures y Conftest

### Fixtures con `autouse=True`

| Fixture | Archivo | Problema |
|---------|---------|----------|
| `patch_settings` | `conftest.py:324` | Se ejecuta para todos los tests aunque no necesiten settings mockeados |
| `ensure_test_tenant` | `conftest.py:354` | Query a DB en cada test, innecesario para tests que no usan tenant |
| `cleanup_singletons` | `conftest.py:332` | Accede a `_states` y `_registry` privados; si la API interna cambia, falla silenciosamente |
| `mock_rules_client` | `test_deckbuilder.py:228` | Fuerza fallback en todos los tests, impide testear el path principal |

### Reutilización de `mtcg-common-tests`

| Helper disponible | Usado por Library | Alternativa local |
|-------------------|:-----------------:|-------------------|
| `test_tenant_id()` | No | `uuid.uuid5(...)` en `conftest.py:372` |
| `make_catalog_resolved_event()` | No | `sample_catalog_resolved_event` en `conftest.py:262` |
| `make_event_envelope()` | No | Construcción inline en `test_nats.py` |
| `purge_stream()` | Si | — |
| `get_stream_message_count()` | Si | — |

**33% de utilización.** Reimplementar localmente lo que ya existe en el paquete compartido dificulta el mantenimiento centralizado.

### Fixture `http_client_with_headers` — leak potencial

```python
# conftest.py:203-222 — Crea un AsyncClient sin yield, sin cleanup
async def http_client_with_headers(...) -> AsyncClient:
    transport = ASGITransport(app=app)
    return AsyncClient(transport=transport, ...)  # nunca se cierra
```

No hace `yield` ni `async with`, por lo que el cliente no se limpia al finalizar el test. Los `dependency_overrides` tampoco se restauran si este fixture se usa en lugar de `http_client`.

---

## 7. Tests de Integración

### Proporción

| Tipo | Cantidad | % |
|------|----------|---|
| Unitarios | 180 | 89% |
| Integración | 22 | 11% |

La proporción es aceptable (10-20% integración es lo recomendado), pero los tests de integración no cubren escenarios de fallo.

### Flujos E2E cubiertos

| Test | Archivo | Qué valida |
|------|---------|------------|
| Catalog → Library item | `test_nats_e2e.py` | Event processing completo |
| Outbox → NATS publish | `test_nats_e2e.py` | Publishing pipeline |
| Idempotency (duplicate events) | `test_nats_e2e.py` | Deduplicación |
| Location tracking via events | `test_nats_e2e.py` | Asignación de ubicación |
| Malformed events | `test_nats_e2e.py` | Graceful error handling |
| Audit log trail | `test_nats_e2e.py` | Registro de cambios |
| Full CRUD lifecycle | `test_real_database_workflow.py` | Create → Read → Update → Delete |
| Quantity accumulation | `test_real_database_workflow.py` | Múltiples events misma carta |
| Statistics aggregation | `test_real_database_workflow.py` | Cálculo de stats |
| Multi-tenant isolation | `test_real_database_workflow.py` | Datos aislados por tenant |
| Batch processing (5 cards) | `test_nats_real.py` | Procesamiento en lote |
| DLQ routing | `test_nats_real.py` | Eventos inválidos → dead letter |

### Determinismo

| Problema | Archivo | Línea | Severidad |
|----------|---------|------:|-----------|
| `await asyncio.sleep(0.5)` hardcoded | `test_nats_e2e.py` | 570 | Alta — race condition bajo carga |
| `poll_interval=0.01` | `test_nats_e2e.py` | 277 | Baja — puede flakear |
| `assert count >= 5` (debería ser `== 5`) | `test_nats_real.py` | 320 | Baja — assertion débil |

---

## 8. Test Inútil → Corregido

```python
# ANTES — test_handlers.py:146-164 (no verificaba nada)
assert True  # If we got here, outbox insert worked

# DESPUÉS — 2026-04-03
outbox_repo = OutboxRepository(db_session)
events = await outbox_repo.get_unpublished(limit=10)

assert len(events) >= 1
item_added = next((e for e in events if e.event_type == "evt.library.item_added.v1"), None)
assert item_added is not None, "No se encontró evento 'evt.library.item_added.v1' en outbox"
assert item_added.service_name == "library"
```

---

## 9. Acciones Recomendadas (por prioridad)

### Alta (impacto directo en confiabilidad)

1. ✅ **Reemplazar `assert True`** en `test_handlers.py:164` con verificación real del outbox *(2026-04-03)*
2. ✅ **Agregar tests para DeckCard CRUD** (POST/GET/PATCH/DELETE `/decks/{id}/cards/*`) — 8 tests nuevos en `TestDeckCardAPI` *(2026-04-03)*
3. ✅ **Agregar `spec=` a mocks del deckbuilder** (`spec=AsyncSession`, `spec=Deck`, `spec=CatalogItem`) *(2026-04-03)*
4. ✅ **Agregar tests de tenant isolation** a `test_api.py` y `test_locations_api.py` *(2026-04-03)*
5. ❌ **Agregar tests de 403 Forbidden** (acceso a recurso de otro usuario)

### Media (mejora de calidad)

6. ✅ **Reforzar assertions de error** — `"detail" in data` en los 4 casos débiles *(2026-04-03)*
7. ❌ **Validar schemas completos** en responses de API
8. ❌ **Extraer validaciones puras del deckbuilder** para testearlas sin mocks
9. ❌ **Agregar al menos 1 test** que ejerza `_validate_via_rules_service`
10. ❌ **Reutilizar helpers de `mtcg-common-tests`** en lugar de reimplementar

### Baja (cleanup)

11. ❌ Quitar `autouse=True` de `ensure_test_tenant` (o cambiar scope a `module`)
12. ❌ Corregir fixture `http_client_with_headers` (agregar cleanup)
13. ❌ Reemplazar `sleep(0.5)` por `asyncio.wait_for()` en tests de integración
14. ❌ Eliminar importación redundante de `uuid` en `conftest.py:271`
