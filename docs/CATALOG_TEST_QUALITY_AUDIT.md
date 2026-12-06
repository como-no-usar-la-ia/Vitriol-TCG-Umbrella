# Auditoría de Calidad de Tests — Catalog Service

> **P5 PENDIENTE** — Las fases P1-P4 + Fase 2 deuda técnica están implementadas y verificadas (167 tests pasando). La Fase 2 eliminó: singleton NATS deprecado, 9 duplicaciones de Game lookup, hardcoded MTG en endpoints, y el branch vacío en GET /items.

**Fecha original:** 2026-04-02
**Última actualización:** 2026-04-10 (Fase 2 deuda técnica: NATS cleanup, DRY helper, hardcoded MTG, GET /items filtering)
**Tests auditados:** 147 unitarios + 20 integración = 167 total
**Líneas de test:** ~8,000
**Líneas de código fuente:** ~4,100
**Archivos de test:** 17 unitarios + 4 integración
**Puntuación global:** 8.0/10 _(era 7.5/10 antes de Fase 2)_

---

## 1. Resumen Ejecutivo

| Dimensión | Score anterior | Score actual | Cambio |
|-----------|:---:|:---:|--------|
| Cobertura de módulos | 5/10 | 8/10 | ✅ `lairen.py`, `ingestion.py`, `resolution.py` cubiertos |
| Lógica de dominio | 5/10 | 8/10 | ✅ `CardResolutionService` testeado directamente |
| Fixtures/Conftest | 4/10 | 9/10 | ✅ Bug `_nats_service` corregido, NATS cleanup eliminado (no necesario en unit tests) |
| Calidad de assertions | 5/10 | 8/10 | ✅ `search_by_filters` testeado con 5 casos: name, set_code, combinado, sin filtros, limit/offset |
| Edge cases | 4/10 | 4/10 | ⏳ Sin cambio — pendiente P5 |
| Integración | 6/10 | 8/10 | ✅ `test_nats_real.py` eliminado, v2 consolidado |
| Uso de mocks | 7/10 | 8/10 | ✅ `spec=AsyncSession`, patching privado eliminado |
| DRY / mantenimiento | — | 8/10 | ✅ **Nuevo** — Game lookup helper, adapter registry, NATS manager directo |

El Catalog Service ahora tiene cobertura directa en todos los módulos de dominio críticos, fixtures compartidas sin copy-paste, y assertions que verifican argumentos en lugar de solo interacciones.

---

## 2. Estado de Implementación

### P1 — Alto impacto, bajo esfuerzo ✅ COMPLETADO

| Item | Cambio |
|------|--------|
| Extraer `MockSessionContext` a `conftest.py` | `mock_session_factory` fixture en conftest, eliminado de `test_dlq_consumer.py` |
| Extraer `sample_ingestion_item` | Fixture en conftest, reemplaza 4 construcciones inline en handler tests |
| Extraer `sample_resolved_result` / `sample_unresolved_result` | Fixtures en conftest, reemplaza 3 construcciones inline |
| Fortalecer assertions en handler | `is_processed.assert_called_once_with(event_id, "catalog-service")`, kwargs de `resolve()` y `mark_resolved()` verificados |

### P2 — Alto impacto, esfuerzo medio ✅ COMPLETADO

| Item | Tests nuevos | Cobertura |
|------|:-----------:|-----------|
| `tests/test_resolution.py` | 18 | `CardResolutionService.resolve()`, `_calculate_confidence()`, `_create_candidates()`, `_create_resolved_result()` |
| `tests/test_ingestion.py` | 18 | `IngestionRepository`: get_game_code, mark_batch_completed/failed, count_total/processed, mark_resolved/unresolved/failed |
| `tests/test_lairen.py` | 21 | `LairenAdapter`: init, load_from_json, normalize_card, search_by_name, fetch_bulk_data, context manager |

### P3 — Mantenibilidad ✅ COMPLETADO

| Item | Cambio |
|------|--------|
| `asyncio.sleep(0.05)` en `test_nats_consumer.py` | Reemplazado por `asyncio.Event` + `wait_for(timeout=1.0)` |
| `asyncio.sleep(0.01)` en `test_dlq_consumer.py` | Reemplazado por `asyncio.Event` + `wait_for(timeout=1.0)` |
| Consolidar integration tests | `test_nats_real.py` (818 LOC, puerto 4222) eliminado; 2 tests únicos migrados a `test_nats_real_v2.py` |
| `autouse=True` en `cleanup_asyncio_tasks` | Mantenido — riesgo de regresión supera beneficio |

### P4 — Nice to Have ✅ COMPLETADO

| Item | Cambio |
|------|--------|
| `spec=AsyncSession` en `test_outbox_repository.py` | Fixture local eliminada; usa la de conftest con `spec=AsyncSession` |
| Response body completo en `test_api.py` | `test_search_by_name` verifica 6 campos: `canonical_name`, `set_code`, `collector_number`, `rarity`, `type_line`, `image_uri` |
| Eliminar patching privado en `test_repository.py` | `_create_item` y `_update_item` ya no se parchean; tests verifican campos del resultado real |

---

## 3. Análisis de Mocking — Estado Actual

### Mapa de mocks por archivo

| Archivo | Tests | Mocks | DB real | Veredicto |
|---------|------:|------:|:-------:|-----------|
| `test_adapters.py` | 15 | 8 | No | **Correcto** — mockea HTTP externo |
| `test_repository.py` | 10 | 22 | No | **Mejorado** — eliminado patching de `_create_item`/`_update_item` |
| `test_api.py` | 14 | 12 | No | **Mejorado** — assertions completas en search |
| `test_nats_handler.py` | 9 | ~60 | No | **Mejorado** — assertions con argumentos, fixtures compartidas |
| `test_nats_consumer.py` | 7 | 10 | No | **Mejorado** — Event-based sync, sin sleeps |
| `test_nats_publisher.py` | 7 | 14 | No | **Correcto** — sin cambios |
| `test_dlq_consumer.py` | 6 | 8 | No | **Mejorado** — Event-based sync, fixture local eliminada |
| `test_outbox_repository.py` | 4 | 5 | No | **Mejorado** — usa conftest con `spec=AsyncSession` |
| `test_processed_event.py` | 4 | 4 | No | **Correcto** — sin cambios |
| `test_resolution.py` | 18 | ~15 | No | **Nuevo** — cobertura directa de resolution service |
| `test_ingestion.py` | 18 | ~20 | No | **Nuevo** — cobertura directa de IngestionRepository |
| `test_lairen.py` | 21 | ~5 | No | **Nuevo** — cobertura completa del adaptador |
| Integration (20 tests) | — | ~5 | Si | **Mejorado** — consolidado en 3 archivos |

### `test_nats_handler.py` — Estado actual

El bloque de setup de 25 líneas que se repetía en 5 tests fue sustituido por fixtures compartidas del conftest. Las assertions débiles fueron fortalecidas:

```python
# ANTES (test_nats_handler.py) — solo verificaba que se llamó
is_processed.assert_called_once()

# AHORA — verifica event_id y consumer_name
mock_mark_processed.assert_called_once_with(
    sample_ingested_event.event_id, "catalog-service"
)
```

### `test_repository.py` — Estado actual

`upsert_card` ya corre los métodos reales end-to-end:

```python
# ANTES — parchaba el método privado
with patch.object(repo, "_create_item", new=AsyncMock(return_value=mock_new_item)):
    result, created = await repo.upsert_card(...)
assert result is mock_new_item

# AHORA — verifica resultado real de _create_item
result, created = await repo.upsert_card(sample_game_id, sample_catalog_card_data)
assert isinstance(result, CatalogItem)
assert result.canonical_name == sample_catalog_card_data.canonical_name
assert result.set_code == sample_catalog_card_data.set_code.lower()
assert created is True
mock_db_session.add.assert_called()
mock_db_session.flush.assert_called_once()
```

---

## 4. Cobertura de Módulos — Estado Actual

### Módulos ahora cubiertos

| Módulo | Tests directos | Highlights |
|--------|:--------------:|------------|
| `adapters/lairen.py` (521 LOC) | 21 en `test_lairen.py` | slug normalización, load_from_json, search_by_name, fetch_bulk_data |
| `db/ingestion.py` (243 LOC) | 18 en `test_ingestion.py` | mark_resolved/unresolved/failed, count queries, batch completion |
| `services/resolution.py` (237 LOC) | 18 en `test_resolution.py` | confianza, ranking, fallback Scryfall, edge cases NOT_FOUND |

### Bug `NOT_IN_CATALOG` — CORREGIDO (2026-04-10)

El bug documentado originalmente fue corregido:
- `ResolutionReason.NOT_IN_CATALOG` fue agregado al enum en `packages/events/src/mtcg_events/types.py`
- El `except Exception` en `_resolve_via_scryfall` fue acotado a `except (ScryfallAPIError, OSError)`
- `test_resolve_empty_local_falls_back_to_scryfall` ahora verifica `NOT_IN_CATALOG` con candidatos
- `test_resolve_scryfall_error_returns_not_found` ahora usa `ScryfallAPIError` como excepción de test

### Módulos sin cobertura directa (aceptable)

| Módulo | Líneas | Justificación |
|--------|--------|---------------|
| `config.py` | 184 | Settings Pydantic — validación implícita |
| `database.py` | 51 | Factory de sessions — infraestructura |
| `main.py` | 493 | Bootstrap CLI — difícil unitariamente |
| `nats/client.py` | 50 | Init NATS — infraestructura |
| `nats/manager.py` | 32 | Factory trivial |

---

## 5. Fixtures y Conftest — Estado Actual

### Fixtures compartidas en conftest.py

| Fixture | Descripción | Reemplaza |
|---------|-------------|-----------|
| `mock_session_factory` | AsyncMock context manager | `MockSessionContext` en handler + DLQ (3 copies) |
| `sample_ingestion_item` | `IngestionItem` con defaults | Construcción inline en 4 tests del handler |
| `sample_resolved_result` | `ResolutionResult` resuelto | Construcción inline en 3 tests |
| `sample_unresolved_result` | `ResolutionResult` AMBIGUOUS | Construcción inline en 2 tests |
| `mock_db_session` | `MagicMock(spec=AsyncSession)` | Ya existía; ahora único (eliminado local en outbox) |

### `test_nats_publisher.py` — Fixture local mantenida

El publisher tiene `MockSessionContext` con shared mocks (commit compartido entre instancias). Este patrón es distinto al del conftest y debe permanecer local.

### `autouse=True` en `cleanup_asyncio_tasks`

Se mantiene como está. Quitar `autouse=True` requeriría identificar todos los tests async que dependen del cleanup y añadir la fixture explícitamente — riesgo de regresión elevado por beneficio marginal.

---

## 6. Tests Async — Estado Actual

### Sincronización determinista

Todos los tests con loops async usan `asyncio.Event` para sincronización:

```python
# test_nats_consumer.py y test_dlq_consumer.py — patrón actualizado
consumer_started = asyncio.Event()

async def subscribe_and_signal(*args, **kwargs):
    consumer_started.set()
    return mock_subscription

mock_js.pull_subscribe = AsyncMock(side_effect=subscribe_and_signal)
# ...
await asyncio.wait_for(consumer_started.wait(), timeout=1.0)
await consumer.stop()
```

No quedan `asyncio.sleep()` arbitrarios en los tests unitarios.

---

## 7. Integration Tests — Estado Actual

### Archivos de integración

| Archivo | Tests | NATS port | Focus |
|---------|------:|:---------:|-------|
| `test_nats_e2e.py` | 4 | 4223 | Outbox relay, invalid events, poison queue |
| `test_nats_real_v2.py` | 12 | 4223 | Publish/consume, consumer, outbox relay, e2e, DLQ, handler, ordering |
| `test_real_database_workflow.py` | 6 | — | CRUD, outbox pattern, idempotency, isolation |

`test_nats_real.py` fue eliminado (818 LOC, conectaba a puerto 4222). Sus 2 tests únicos valiosos fueron migrados a `test_nats_real_v2.py`:
- `TestHandlerProcessing.test_handler_processes_ingest_event` — verifica que el handler procesa el evento y marca `processed_event`
- `TestMessageOrdering.test_multiple_events_published` — verifica count en stream tras 3 publicaciones

---

## 8. Casos No Testeados — Pendiente P5

Los edge cases de dominio identificados originalmente siguen sin cobertura. Son candidatos para una fase P5 futura:

| Caso | Módulo | Impacto |
|------|--------|---------|
| Card con `cmc=0.0` (falsy pero válido) | `adapters/scryfall.py` | Medio |
| Double-faced card sin `card_faces[1]` | `adapters/scryfall.py` | Medio — IndexError posible |
| Resolución con confianza exactamente en el umbral | `services/resolution.py` | Alto — off-by-one |
| Resolución con 0 candidatos vs None | `services/resolution.py` | Medio |
| ~~Fix bug `NOT_IN_CATALOG` en resolution.py~~ | `services/resolution.py` | ~~Alto~~ **CORREGIDO 2026-04-10** |
| `batch_id` válido pero batch vacío en DB | `db/ingestion.py` | Medio |
| Concurrent resolution del mismo item | `nats/handlers.py` | Alto — race condition |
| DB connection timeout durante resolución | Infraestructura | Bajo en unit tests |
| NATS publish timeout en outbox relay | Infraestructura | Bajo en unit tests |

---

## 9. Fase 2 — Deuda Técnica (2026-04-10)

| Item | Cambio |
|------|--------|
| NATS singleton cleanup | Eliminadas funciones deprecadas `get_nats_service`/`close_nats_service` de `manager.py`, callers en `main.py` usan `NatsServiceManager` directo |
| Bug `_nats_service` en conftest | Referencia a símbolo inexistente eliminada; cleanup NATS removido (tests unitarios no usan NATS real) |
| DRY `get_game_by_code` | Helper extraído a `api/dependencies.py`, 6 duplicaciones eliminadas de `routes.py` |
| Hardcoded MTG en POST /import | Reemplazado por adapter registry (`mtg` → `ScryfallAdapter`, `lairen` → `get_lairen_adapter`) |
| Hardcoded MTG en POST /resolve | `ResolveRequest` ahora acepta `game_code` param (default `"mtg"`) |
| Hardcoded MTG en handler fallback | Usa `settings.resolution_default_game_code` en lugar de literal `"mtg"` |
| GET /items else branch vacío | Nuevo `search_by_filters` en repository (name fuzzy + set_code exacto), elimina `items = []` |
| Tests nuevos | +5 tests `TestSearchByFilters` en `test_repository.py` |

---

## 10. Recomendaciones Pendientes (P5)

### Prioridad alta

1. ~~**Corregir bug `NOT_IN_CATALOG`**~~ — **CORREGIDO 2026-04-10**

2. **Edge cases de `resolution.py`**: threshold exacto, `[]` vs `None` candidatos, Scryfall error parcial.

### Prioridad media

3. **Testear `test_dlq_consumer.test_start_creates_consumer`** con verificación de fetch count bounds (actualmente solo verifica que pull_subscribe fue llamado).

4. **Usar `mtcg-common-tests` para fixtures NATS** en integration conftest.py en lugar de reimplementar `verify_nats`, `nats_streams`, `nats_client`, `nats_js`. Actualmente al 20% de utilización del paquete.

### Prioridad baja

5. **Agregar `spec=AsyncSession`** a `mock_db_session` en `test_nats_handler.py` (el conftest ya lo tiene, los handler mocks locales no).

6. **Validar queries SQL** en `test_repository.py` — `search_by_filters` ya verifica operadores pg_trgm y LIMIT/OFFSET; otros métodos aún solo verifican `execute.assert_called_once()`.
