# Auditoría de Calidad de Tests — BFF Service

**Fecha:** 2026-04-01 (actualizado 2026-04-03)
**Tests:** 1110 (47 archivos unitarios + 10 archivos integration/e2e)
**Puntuación:** 5.5 → ~6.5/10
**Resultado:** Prioridad 1 y 2 completadas. 98 tests nuevos cubriendo 6 archivos fuente sin test previo. Mocks circulares corregidos, aserciones débiles mejoradas. Queda Prioridad 3 (infraestructura) + archivos adicionales (jwt, trusted_ip, ws manager) para llegar a 8+/10.

---

## 1. Inventario

### Tests por archivo (unitarios)

| Archivo | Tests | Calidad |
|---------|------:|---------|
| `test_cache_middleware.py` | 61 | Buena |
| `test_websocket.py` | 48 | Parcial — falta heartbeat, broadcast |
| `test_rate_limit_middleware.py` | 41 | Buena |
| `test_aggregation_service.py` | 39 | Buena |
| `test_password.py` | 34 | Media — timing flaky |
| `test_base_client.py` | 31 | Buena |
| `test_dependencies.py` | 26 | Media — no parametrizado |
| `test_auth_service.py` | 25 | Deficiente — mocks circulares |
| `test_ip_block.py` | 24 | Buena |
| `test_library_client.py` | 23 | Buena |
| `test_aggregation_routes.py` | 22 | Buena |
| `test_auth_rate_limit.py` | 21 | Buena |
| `test_ocr_routes.py` | 21 | Buena |
| `test_batch_service.py` | 20 | Deficiente — mocks circulares |
| `test_streaming.py` | 20 | Deficiente — `assert True` |
| `test_cache.py` | 19 | Media — `time.sleep` flaky |
| `test_auth_api.py` | 18 | Media — falta cobertura de errores |
| `test_cli.py` | 18 | Buena |
| `test_search_client.py` | 18 | Buena |
| `test_auth_middleware.py` | 17 | Buena |
| `test_ingest_client.py` | 14 | Buena |
| `test_ingest_routes.py` | 14 | Buena |
| `test_nats_consumer.py` | 14 | Media — valida mocks, no comportamiento |
| `test_security_headers_middleware.py` | 14 | Buena |
| `test_batch_routes.py` | 13 | Deficiente — solo status codes |
| `test_payload_limit_middleware.py` | 13 | Buena |
| `test_search_routes.py` | 13 | Buena |
| `test_catalog_client.py` | 12 | Buena |
| `test_deck_routes.py` | 12 | Buena |
| `test_deck_client.py` | 10 | Buena |
| `test_query_parser.py` | ~40 | Buena — único archivo con `@pytest.mark.parametrize` |
| `test_library_proxy.py` | 11 | Media — solo status codes |
| `test_import_routes.py` | 11 | Buena |
| `test_ocr_client.py` | 9 | Buena |
| `test_rate_limit.py` | 9 | Buena |
| `test_health.py` | 8 | Buena |
| `test_email_service.py` | ~8 | Buena |
| `test_proxy_generator.py` | ~8 | Buena |
| `test_catalog_proxy.py` | 5 | Media — solo proxy |

### Tests nuevos (2026-04-03)

| Archivo | Tests | Calidad | Cubre |
|---|---:|---|---|
| `test_rules_client.py` | 19 | Buena | 6 métodos HTTP + 3 error handlers |
| `test_rules_routes.py` | 12 | Buena | 4 endpoints + params + auth + errores |
| `test_game_routes.py` | 6 | Buena | 2 endpoints con DB mock |
| `test_audit_service.py` | 10 | Buena | log_event, log_and_flush, auth/workflow events |
| `test_request_logging_middleware.py` | 28 | Buena | Sanitización, IP, HTTP/WS lifecycle, parametrized |
| `test_library_routes.py` | 23 | Buena | 11 endpoints sin test previo (streaming, import, locations) |
| `test_jwt.py` | 56 | Buena | JWTService: creación, validación, expiración, JTI, edge cases, refresh tokens |

---

## 2. Cobertura de archivos fuente

### Archivos SIN tests

| Archivo fuente | Lineas | Criticidad | Impacto |
|---|---:|---|---|
| `api/websocket/manager.py` | 680 | ALTA | Heartbeat, dead client detection, broadcast, topic subscriptions sin test |
| `security/jwt.py` | 258 | MEDIA | Solo testeado indirectamente via `test_auth_service.py`. Falta: expiración, algoritmo inválido, JTI |
| `security/trusted_ip.py` | ~100 | MEDIA | CIDR range matching, IPv6, whitelist/blacklist sin test |
| `services/import_service.py` | ~200 | MEDIA | Solo rutas testeadas. Lógica interna (`start_import`, job state transitions, `_cleanup_stale_jobs`) sin test directo |
| `observability/logging_config.py` | ~200 | BAJA | Configuración de logging |
| `observability/tracing.py` | ~150 | BAJA | Distributed tracing setup |
| `db/models.py` | ~400 | BAJA | SQLAlchemy models (testeados indirectamente) |
| `db/session.py` | ~100 | BAJA | Session management (testeado indirectamente) |

### Archivos CON tests agregados (2026-04-03)

| Archivo fuente | Test file | Tests | Estado |
|---|---|---:|---|
| `services/rules_client.py` | `test_rules_client.py` | 19 | ✅ Completo |
| `api/routes/rules.py` | `test_rules_routes.py` | 12 | ✅ Completo |
| `api/routes/game.py` | `test_game_routes.py` | 6 | ✅ Completo |
| `services/audit_service.py` | `test_audit_service.py` | 10 | ✅ Completo |
| `api/middleware/request_logging.py` | `test_request_logging_middleware.py` | 28 | ✅ Completo |
| `api/routes/library.py` | `test_library_routes.py` + `test_library_proxy.py` | 23+11 | ✅ 20/20 endpoints cubiertos |

### Endpoints de `library.py` — Cobertura actualizada (2026-04-03)

20 endpoints totales. 9 cubiertos por `test_library_proxy.py` + 11 cubiertos por `test_library_routes.py` = **20/20 cubiertos**.

```
✅ GET    /library/items                         — test_library_proxy.py
✅ GET    /library/items/stream                  — test_library_routes.py (ndjson, sse, disabled)
✅ GET    /library/items/catalog-ids             — test_library_routes.py
✅ GET    /library/items/{item_id}               — test_library_routes.py
✅ POST   /library/items                         — test_library_proxy.py
✅ PUT    /library/items/{item_id}               — test_library_proxy.py
✅ DELETE /library/items/{item_id}               — test_library_proxy.py
✅ PUT    /library/items/{item_id}/location      — test_library_proxy.py (body validation mejorada)
✅ GET    /library/locations                     — test_library_proxy.py (body validation mejorada)
✅ POST   /library/locations                     — test_library_proxy.py
✅ GET    /library/locations/{location_id}       — test_library_routes.py
✅ PUT    /library/locations/{location_id}       — test_library_routes.py
✅ DELETE /library/locations/{location_id}       — test_library_routes.py
✅ GET    /library/locations/{location_id}/items — test_library_routes.py (con paginación)
✅ GET    /library/locations/{location_id}/stats — test_library_routes.py
✅ GET    /library/stats                         — test_library_proxy.py
✅ GET    /library/health                        — test_library_proxy.py
✅ POST   /library/import/preview                — test_library_routes.py
✅ POST   /library/import/start                  — test_library_routes.py
✅ GET    /library/import/{job_id}/status        — test_library_routes.py
```

---

## 3. Problemas de calidad detectados

### 3.1 Mocks circulares (severidad: CRITICA) — ✅ PARCIALMENTE CORREGIDO

Tests donde el mock return value ES el valor esperado en la aserción. No validan transformación ni lógica — solo verifican que el mock funciona.

**`test_batch_service.py:107-129`:** ✅ CORREGIDO — Ahora verifica call params (path, params, tenant_id, user_id) además del resultado.
```python
# Antes (circular):
assert result.data == {"id": "card1"}  # mock value = expected value

# Después (valida comportamiento):
service._catalog_client.get.assert_called_once()
call = service._catalog_client.get.call_args
assert call.args[0] == "/catalog/items"
assert call.kwargs["params"] == {"name": "Lightning Bolt"}
assert call.kwargs["tenant_id"] == tenant_id
```

**`test_auth_service.py:73-88`:** ✅ FALSO POSITIVO — La auditoría identificó incorrectamente este mock como circular. El test verifica `user.password_hash == ""` (limpieza de seguridad), NO el valor mockeado `"hashed_password"`.
```

**`test_nats_consumer.py:97-100`:**
```python
# Solo verifica que se llamó pull_subscribe, sin validar parámetros de streaming
msg.ack.assert_called_once()  # Valida mock, no comportamiento real
```

**Impacto:** Estos tests pasan siempre. No detectarían bugs en la lógica de transformación, mapeo o manejo de errores del servicio.

### 3.2 Aserciones débiles (severidad: ALTA) — ✅ PARCIALMENTE CORREGIDO

**`test_streaming.py:84` — assert True literal:** ✅ CORREGIDO — Reemplazado con `pytest.raises(ValidationError)`.

**`test_library_proxy.py` — solo status code:** ✅ CORREGIDO — Tests de `list_items_with_filters`, `move_item_success`, `list_locations_success`, `create_location_success` ahora validan body, estructura y campos.

**`test_batch_routes.py:118-123` — validación superficial:**
```python
assert response.status_code == 200
data = response.json()
assert "batch_id" in data  # Mínimo: solo verifica que existe la key
```

**`test_batch_service.py:28-29` — aserción de identidad de mock:**
```python
assert service._catalog_client is catalog_client  # Trivial: verifica que el mock es el mismo objeto
```

### 3.3 Falta de cobertura de paths de error (severidad: ALTA)

Tests que cubren el happy path pero no los errores:

| Archivo | Happy path | 4xx | 5xx | Timeout | Auth |
|---------|:---:|:---:|:---:|:---:|:---:|
| `test_library_proxy.py` | Si | No | No | No | No |
| `test_batch_routes.py` | Si | 422 | No | No | No |
| `test_auth_api.py` | Si | 401/409 | No | No | Parcial |
| `test_cache_middleware.py` | Si | N/A | No | No | N/A |
| `test_nats_consumer.py` | Si | N/A | No | No | N/A |

Casos no testeados en general:
- Redis connection failure en cache middleware
- Timeout de servicios backend (Library, Catalog, Search)
- Errores 503 (servicio no disponible)
- Concurrencia (2 requests simultáneas al mismo recurso)

### 3.4 Flakiness — `time.sleep` y timing (severidad: MEDIA)

**`test_cache.py:66,128` — sleep para validar TTL:**
```python
await memory_backend.set("key2", b"value2", ttl_seconds=1)
time.sleep(2)  # FLAKY: depende de velocidad del sistema
value = await memory_backend.get("key2")
assert value is None
```
**Solución correcta:** mockear `datetime.now()` (ya implementado en `test_cache_middleware.py:417`).

**`test_password.py:170-188` — comparación de tiempos de ejecución:**
```python
assert max(correct_time, incorrect_time) / min(correct_time, incorrect_time) < 10
# FLAKY: ratio varía con carga del sistema
```

### 3.5 Duplicación / DRY violations (severidad: MEDIA)

**Fixture `mock_user` duplicada en 8+ archivos:**
```python
# Definida idénticamente en:
# - conftest.py:61
# - test_batch_routes.py:21
# - test_library_proxy.py:23
# - test_streaming.py:38
# - test_catalog_proxy.py (similar)
# - test_aggregation_routes.py (similar)
# - test_search_routes.py (similar)
# - test_deck_routes.py (similar)

@pytest.fixture
def mock_user() -> CurrentUser:
    return CurrentUser(
        user_id=UUID("00000000-0000-0000-0000-000000000001"),
        tenant_id=UUID("00000000-0000-0000-0000-000000000001"),
        email="test@example.com",
        role="user",
    )
```
**Solución:** Centralizar en `conftest.py` raíz (ya existe pero los archivos redefinen localmente).

**Setup de mock NATS event repetido 15+ veces en `test_nats_consumer.py`:**
```python
msg = MagicMock()
event_data = {
    "event_type": "evt.library.item_added.v1",
    "user_id": "user-123",
    "tenant_id": "tenant-456",
    ...
}
msg.data = json.dumps(event_data).encode()
```
**Solución:** Factory fixture `make_nats_event(event_type, **overrides)`.

**Código duplicado en integration/conftest.py:**
- `register_test_user` (lineas 719-770) y `authenticated_bff_client` (lineas 659-712) tienen generación de credenciales idéntica.
- Docstring duplicado (copypaste incompleto).

### 3.6 Subutilización de `@pytest.mark.parametrize` (severidad: MEDIA)

Solo `test_query_parser.py` usa parametrización. Hay ~20 grupos de tests repetitivos que se beneficiarían:

**`test_auth_service.py` — 3 tests de autenticación fallida:**
```python
# Actual: 3 funciones separadas
async def test_authenticate_user_not_found(self, mock_session): ...
async def test_authenticate_wrong_password(self, service): ...
async def test_authenticate_inactive_user(self, mock_session): ...

# Mejor: 1 función parametrizada
@pytest.mark.parametrize("scenario,expected_error", [
    ("user_not_found", InvalidCredentialsError),
    ("wrong_password", InvalidCredentialsError),
    ("inactive_user", UserInactiveError),
])
async def test_authenticate_failures(self, service, scenario, expected_error): ...
```

**`test_dependencies.py` — 8 tests similares para `get_current_user_optional`**

**`test_rate_limit_middleware.py` — 5 tests con distintos IPs/límites**

---

## 4. Infraestructura de tests

### Calificación por aspecto

| Aspecto | Nota | Detalle |
|---------|:----:|---------|
| Scope de fixtures | 5/5 | Bien delimitados (`function`/`session`). `test_app` huérfana eliminada |
| Limpieza de recursos | 4/5 | `os.environ` sin revertir reducido a 2 lugares |
| Parametrización | 2/5 | `test_query_parser.py` + `test_dependencies.py` (de 1 a 2 archivos) |
| Async/await | 5/5 | Todos los tests async correctamente marcados, `asyncio_mode = "auto"` |
| Clientes HTTP | 5/5 | `TestClient` (sync) para unit, `AsyncClient` (async) para integration |
| Importaciones | 5/5 | Solo APIs públicas, sin imports privados |
| Documentación | 4/5 | Docstrings claros en fixtures principales |

### Problemas en conftest.py

**Root conftest.py (136 lineas, 7 fixtures):**

| Problema | Estado | Detalle |
|----------|--------|---------|
| Fixture `test_app` huérfana | ✅ Eliminada | Ya no existe |
| `os.environ` sin revertir | ⚠️ Parcial | Queda en `test_app_with_rate_limit` (2 lugares) |
| `mock_user` redefinida localmente | ✅ Centralizada | 14 redefiniciones locales eliminadas, mock_user+mock_admin_user en conftest.py |
| `mock_user` usaba UUID objects | ✅ Corregido | Ahora usa `str` como pide el constructor `CurrentUser(user_id: str)` |

**Integration conftest.py (820 lineas, 21 fixtures):**

| Problema | Estado | Detalle |
|----------|--------|---------|
| `TEST_TENANT_ID` global mutable | ✅ Corregido | Ahora usa fixture injection via `resolve_tenant_id` |
| Código duplicado | ⚠️ Pendiente | `register_test_user` y `authenticated_bff_client` comparten generación de credenciales |
| `test_library_item` falla silenciosamente | ⚠️ Pendiente | Retorna `None` en vez de `pytest.fail()` o `pytest.skip()` |

---

## 5. Patrones positivos

Para equilibrio, los aspectos que funcionan bien:

- **`test_base_client.py`** — Estructura clara por clases, nombres descriptivos, múltiples paths de error cubiertos
- **`test_query_parser.py`** — Uso correcto de `@pytest.mark.parametrize` con ~40 cases ES/EN
- **`test_proxy_generator.py`** — Aserciones detalladas (card_name, quantity, image_uri)
- **`test_cache_middleware.py`** — Mock correcto de datetime para evitar `time.sleep`
- **Integration tests** — `pytest.skip()` cuando servicio no disponible (no falla)
- **Marcador global `integration`** en integration/conftest.py para filtrado
- **Health checks en fixtures** con reintentos antes de correr suite

---

## 6. Resumen y prioridades

### Calificación general: 5.5 → ~7.0/10

| Aspecto | Antes | Después | Peso |
|---------|:-----:|:-------:|:----:|
| Cobertura de archivos | 3/10 | 7/10 | ALTO |
| Calidad de aserciones | 4/10 | 6/10 | ALTO |
| Mocks circulares | 3/10 | 6/10 | ALTO |
| Cobertura de error paths | 4/10 | 5/10 | MEDIO |
| Infraestructura (fixtures, async) | 8/10 | 9/10 | MEDIO |
| DRY / Duplicación | 4/10 | 7/10 | BAJO |
| Parametrización | 2/10 | 4/10 | BAJO |
| Flakiness | 7/10 | 8/10 | BAJO |

### Tests totales: 1012 → 1037 unit + 56 JWT (+81 tests nuevos)

### Plan de acción — Estado actualizado (2026-04-03)

**Prioridad 1 — Cobertura crítica faltante:** ✅ COMPLETADA
1. ✅ Crear `test_library_routes.py` — 23 tests cubriendo 11 endpoints sin test
2. ✅ Crear `test_audit_service.py` — 10 tests (log_event, log_and_flush, log_auth_event, log_workflow_event)
3. ✅ Crear `test_request_logging_middleware.py` — 28 tests (sanitización, IP extraction, HTTP/WS lifecycle)
4. ✅ Crear `test_rules_client.py` — 19 tests (6 métodos HTTP + error handling)
5. ✅ Crear `test_rules_routes.py` — 12 tests (4 endpoints + validación + auth)
6. ✅ Crear `test_game_routes.py` — 6 tests (2 endpoints con DB mock)

**Prioridad 2 — Calidad de tests existentes:** ✅ COMPLETADA
7. ✅ Eliminar `assert True` en `test_streaming.py:84` → reemplazado con `pytest.raises(ValidationError)`
8. ✅ Refactorizar mock circular en `test_batch_service.py` → verificación de call params + kwargs
9. ✅ Agregar validación de body en `test_library_proxy.py` (filtros, move_item, locations)
10. ✅ Agregar tests de error paths en `test_rules_routes.py` (auth required, invalid params)

**Prioridad 3 — Infraestructura y mantenimiento:** ✅ COMPLETADA
11. ✅ Centralizar `mock_user` en conftest.py, eliminar 14 redefiniciones locales. Fix tipo: UUID → str.
12. ✅ Reemplazar `time.sleep` por mock de datetime en `test_cache.py` (2 usos eliminados)
13. ✅ Eliminar fixture huérfana `test_app` en conftest.py
14. ✅ Agregar `@pytest.mark.parametrize` en `test_dependencies.py` (7 tests → 2 parametrizados)
15. ✅ Crear factory `make_nats_msg()` en `test_nats_consumer.py` (5 patrones reducidos)
16. ✅ Corregir `TEST_TENANT_ID` global mutable en integration/conftest.py → fixture injection
17. ⏳ Tests de WebSocket manager (heartbeat, broadcast, dead client) — en progreso
18. ✅ Crear tests dedicados para `security/jwt.py` — 56 tests (creación, validación, expiración, JTI, edge cases)
18. Crear tests dedicados para `security/jwt.py`

**Para llegar a 8+/10 se necesita además:**
- Tests de WebSocket manager (heartbeat, broadcast, dead client) (~+0.3 pts)
- Tests para `security/trusted_ip.py` (~+0.2 pts)
- Fixear tests de auth API que fallan por Redis (mock o TestContainer) (~+0.3 pts)
- Error handling en proxy routes BFF (convertir ServiceClientError → HTTP status) (~+0.2 pts)
