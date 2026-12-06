# Auditoría de Calidad — Rules Service Tests

**Fecha original:** 2026-04-02 | **Actualizado:** 2026-04-03
**Tests:** 182 | 9 archivos | 100% passing
**Puntuación original: 5.5/10 → Estimado post-mejoras: 7.5/10**

---

## 1. Inventario

| Archivo | Tests | Qué testea |
|---------|------:|------------|
| `tests/unit/test_validator.py` | 31 | Lógica de validación de mazos (deck size, banned, copies, singleton, color identity, commander, sideboard, restricted) |
| `tests/unit/test_models.py` | 23 | Definición de modelos SQLAlchemy (campos, defaults, relaciones) |
| `tests/unit/test_routes.py` | 21 | Endpoints HTTP GET y POST (formats, banned, legality, validate-deck con validator real) |
| `tests/unit/test_cache_service.py` | 21 | RulesCache: get/set/delete/pattern, TTL, fallback Redis, métodos de dominio |
| `tests/unit/test_seed_service.py` | 19 | Estructura de datos de seed (juegos, formatos, constraints) — sin DB |
| `tests/unit/test_sync_service.py` | 18 | ScryfallBanSync: fetch HTTP, parsing de fechas, sync parcial, manejo de errores |
| `tests/unit/test_repository.py` | 18 | Operaciones de consulta del repository (get_game, get_format, banned, legality) |
| `tests/unit/test_schemas.py` | 16 | Schemas Pydantic de request/response |
| `tests/unit/test_admin_routes.py` | 15 | Admin endpoints: POST/DELETE banned, POST sync con mock de Scryfall |

---

## 2. Módulos sin tests (cobertura residual)

| Módulo | LOC | Riesgo | Estado |
|--------|-----|--------|--------|
| `config.py` | 90 | MEDIO | Sin tests — settings y env vars |
| `database.py` | 55 | BAJO | Sin tests — init/close de engine (infraestructura estándar) |
| `main.py` | 160 | BAJO | Sin tests — app factory + CLI commands |

Los módulos de alto riesgo identificados en la auditoría original (`admin_routes.py`, `cache_service.py`, `sync_service.py`) ya tienen cobertura.

---

## 3. Métodos del repository sin tests directos

| Método | Línea | Cobertura |
|--------|-------|-----------|
| `get_game_id_by_code()` | repository.py:42 | Indirecta (vía seed_service) |
| `get_format_constraints()` | repository.py:224 | Sin cobertura |
| `get_banned_card_names()` | repository.py:237 | Indirecta (vía test_validator) |
| `get_restricted_card_names()` | repository.py:242 | Indirecta (vía test_validator) |
| `get_card_limits_dict()` | repository.py:252 | Indirecta (vía test_validator) |
| `get_format_constraints_dict()` | repository.py:259 | Indirecta (vía test_validator) |

**Nota pendiente:** `test_repository.py` todavía mockea internals de SQLAlchemy (patrón espejo). La migración a SQLite in-memory mejoraría la robustez de estos tests.

---

## 4. Uso de mocks — Estado actual

### 4.1 `test_repository.py` — Mocks abusivos (pendiente)

El problema original persiste: los tests reconstruyen manualmente cómo SQLAlchemy devuelve rows de un JOIN. Ver sección 4.2 de la auditoría original para el análisis completo.

**Recomendación pendiente:** migrar a SQLite in-memory (`aiosqlite`).

### 4.2 `test_validator.py` — Refactorizado ✅

**Antes:** 27 tests con 8 líneas de boilerplate por test (~200 LOC duplicado). Import de `MTGRuleValidator` dentro del bloque `with patch()`.

**Ahora:**
- Import a nivel de módulo: `from rules_service.services.validator import MTGRuleValidator`
- Fixture `mock_repo` centraliza el setup del repo mockeado con defaults para mazo Standard
- Fixture `validator` depende de `mock_repo` y devuelve el validator listo para usar
- Cada test overridea solo lo que necesita (ej: `mock_repo.get_banned_card_names.return_value = {"Carta"}`)
- Helper `commander_format()` y constante `COMMANDER_CONSTRAINTS` para tests de Commander

### 4.3 `test_routes.py` — POST validate-deck mejorado ✅

**Antes:** 6 tests de validate-deck mockeaban `MTGRuleValidator` completo — solo verificaban que FastAPI devolviera el dict del mock.

**Ahora:** 7 tests usan el validator real con `RulesRepository` mockeado via `_mock_validator_repo()`. Esto testea:
- Deserialización de `DeckValidationRequest` desde JSON
- Que `game_code` del path se pase correctamente al validator
- Lógica real de validación (banned cards, deck size, commander)
- Serialización del response

Los 2 tests de validación Pydantic (422) se mantienen sin cambios.

### 4.4 `test_admin_routes.py` — Nuevo ✅

Testea los 3 endpoints admin contra el validator real del HTTP layer:
- POST `/rules/admin/banned`: crear nuevo ban (201, created=True), actualizar existente (201, created=False), game/format not found (404), tipos inválidos (422)
- DELETE `/rules/admin/banned/{id}`: remover existente, not found, UUID inválido (400), verificación de `session.delete()`
- POST `/rules/admin/sync/{game}`: juego no soportado, sync exitoso, excepción manejada, error dict de Scryfall

### 4.5 `test_cache_service.py` — Nuevo ✅

Testea `RulesCache` aislado del resto del sistema:
- Cache deshabilitado: todas las operaciones son no-ops sin tocar Redis
- Fallo de conexión Redis: cache se auto-deshabilita, devuelve valores seguros
- `get()`: hit/miss/error de Redis
- `set()`: serialización JSON, TTL default y custom, error de Redis
- `delete()`, `delete_pattern()`: operaciones de invalidación
- Métodos de dominio: `get_banned_cards()`, `set_banned_cards()`, `invalidate_bans()` (con y sin format_code), `_bans_key()`

### 4.6 `test_sync_service.py` — Nuevo ✅

Testea `ScryfallBanSync` con httpx completamente mockeado:
- `sync_bans()`: juego no-MTG, juego no encontrado en DB, excepción durante fetch
- `_fetch_scryfall_bans()`: respuesta 200 con datos, 404 por formato (lista vacía), error HTTP
- `_sync_format_bans()`: agrega nuevos bans, remueve bans stale, cuenta unchanged, formato no encontrado (skipped)
- `_parse_date()`: ISO, slash YMD, slash MDY, dash DMY, None, string vacío, formato inválido

### 4.7 `conftest.py` — Refactorizado ✅

**Antes:** helpers `make_game()`, `make_format()`, `make_game_format()` definidos 3 veces (conftest + test_validator + test_routes).

**Ahora:** una sola implementación canónica en `conftest.py` como funciones de módulo. Importadas desde test_validator.py y test_routes.py eliminando la triplicación.

---

## 5. Anti-patrones — Estado actual

| Anti-patrón | Estado |
|-------------|--------|
| A1. Zero `@pytest.mark.parametrize` | **Pendiente** — test_models.py aún tiene tests separados para cada campo |
| A2. Helpers duplicados entre archivos | **Resuelto** ✅ — make_game/make_format centralizados en conftest.py |
| A3. Import dentro de `with patch()` | **Resuelto** ✅ — import a nivel de módulo en test_validator.py |
| A4. Seed tests solo validan estructura | **Pendiente** — `seed_initial_data()` todavía no testeada con DB |

---

## 6. Edge cases faltantes (pendientes de la auditoría original)

### Validator
- Deck vacío (0 cartas) — schema valida `min_length=1` pero no hay test
- Cantidades negativas o cero
- Nombres con caracteres especiales (apóstrofes, Æ, acentos)
- Misma carta listada dos veces con distintas cantidades
- Commander con `type_line=None`

### Repository
- Case sensitivity de game/format codes (el código usa `.lower()`)
- Formato con `active_only=False`

### Routes
- Responses de error con payload `detail` (404 verifica status pero no el mensaje)
- Card name con URL encoding (`/legality/The%20One%20Ring`)

---

## 7. Resumen de hallazgos — Estado actual

| Categoría | Estado original | Estado actual |
|-----------|----------------|---------------|
| Lógica de validación | Bueno | **Bueno** — fixtures reducen boilerplate |
| Modelos y schemas | Bueno | **Bueno** — sin cambios |
| Mocking en repository | Malo | **Malo** — pendiente migración a SQLite |
| Mocking en validator | Correcto (boilerplate alto) | **Bueno** ✅ — fixture mock_repo |
| Mocking en routes POST | Malo | **Bueno** ✅ — validator real con repo mock |
| admin_routes | Ausente | **Cubierto** ✅ (~80%) |
| cache_service | Ausente | **Cubierto** ✅ (~85%) |
| sync_service | Ausente | **Cubierto** ✅ (~80%) |
| Edge cases | Insuficiente | **Insuficiente** — pendiente |
| Boilerplate/DRY | Malo | **Bueno** ✅ — helpers y fixtures centralizados |

---

## 8. Recomendaciones — Pendientes

### Impacto alto

1. **Migrar test_repository.py a SQLite in-memory** — eliminar mocks de SQLAlchemy internals. Tests más cortos Y más robustos. Requiere agregar `aiosqlite` como dev dependency.

### Impacto bajo

2. Agregar edge cases al validator (deck vacío, nombres especiales, commander sin type_line).
3. Parametrizar tests de modelos donde el patrón se repite.
4. Testear `seed_initial_data()` con DB real o mock de session.
5. Tests para `config.py`: verificar que env vars se leen correctamente.

---

## Historial de cambios

| Fecha | Cambio | Tests |
|-------|--------|-------|
| 2026-04-02 | Auditoría inicial | 127 |
| 2026-04-03 | +test_admin_routes.py, +test_cache_service.py, +test_sync_service.py; refactor test_validator.py (fixture mock_repo), test_routes.py (validator real), conftest.py (helpers centralizados) | **182** |
