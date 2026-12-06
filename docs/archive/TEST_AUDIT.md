# Auditoría de Tests — Fuente de Verdad para CI/CD

**Fecha:** 2026-03-07 (actualizado)
**Total tests backend:** 1647 unitarios + 37 integración = 1684 (verificado con `pytest --collect-only`)
**Total tests mobile:** 181 (verificado con `flutter test --machine`)
**Resultado:** 100% passing

---

## 1. Inventario de Tests por Servicio

### Resumen

| Servicio | Tests | Archivos | Unit | Integration | E2E | Framework |
|----------|------:|----------|------|-------------|-----|-----------|
| ingest | 44 | 4 | 32 | 12 | — | pytest + pytest-asyncio |
| catalog | 103 | 13 | 76 | 27 | — | pytest + pytest-asyncio |
| library | 178 | 13 | 156 | 22 | — | pytest + pytest-asyncio |
| search | 52 | 2 | 52 | — | — | pytest + pytest-asyncio |
| bff | 953 | 46 | 816 | 137 | — | pytest + pytest-asyncio + pytest-mock |
| ocr | 166 | 4 | 166 | — | — | pytest + pytest-asyncio |
| vector | 24 | 3 | 24 | — | — | pytest + pytest-asyncio |
| rules | 127 | 3 | 127 | — | — | pytest + pytest-asyncio |
| **Total backend** | **1647** | **88** | | | | |
| frontend | 0 | 0 | — | — | — | Sin tests |
| mobile | 181 | 17 | 181 | — | — | Flutter test + mockito + http_mock_adapter |

> Nota: Los 37 tests de integración E2E (`make test-integration`) se ejecutan por separado con infra real y no están incluidos en el total de unitarios.

### Detalle por Archivo

#### Ingest (44 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_api.py` | 14 | unit |
| `tests/test_repository.py` | 11 | unit |
| `tests/test_handlers.py` | 7 | unit |
| `tests/integration/test_nats_real.py` | 12 | integration |

> Auditoría de calidad detallada: [`docs/INGEST_TEST_QUALITY_AUDIT.md`](./INGEST_TEST_QUALITY_AUDIT.md) (2026-04-02). Puntuación: 6.5/10. Cobertura 68%. Gaps principales: 3 endpoints HTTP sin tests (GET/PUT/DELETE item), OutboxRelay 19% cobertura, consumer 52%. Uso de mocks ejemplar: solo 1 mock activo (settings), todo lo demás contra DB real.

#### Catalog (103 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_adapters.py` | 15 | unit |
| `tests/test_api.py` | 14 | unit |
| `tests/test_repository.py` | 10 | unit |
| `tests/test_nats_handler.py` | 9 | unit |
| `tests/test_nats_publisher.py` | 7 | unit |
| `tests/test_nats_consumer.py` | 7 | unit |
| `tests/test_dlq_consumer.py` | 6 | unit |
| `tests/test_outbox_repository.py` | 4 | unit |
| `tests/test_processed_event.py` | 4 | unit |
| `tests/integration/test_nats_real.py` | 9 | integration |
| `tests/integration/test_nats_real_v2.py` | 8 | integration |
| `tests/integration/test_real_database_workflow.py` | 6 | integration |
| `tests/integration/test_nats_e2e.py` | 4 | integration |

> Auditoría de calidad detallada: [`docs/CATALOG_TEST_QUALITY_AUDIT.md`](./CATALOG_TEST_QUALITY_AUDIT.md) (2026-04-02). Puntuación: 5.5/10. Gaps principales: 3 módulos sin tests (`lairen.py` 521 LOC, `ingestion.py` 243 LOC, `resolution.py` 237 LOC — solo indirecto), setup de mocks copy-paste masivo en handler (25 LOC x5 tests), assertions débiles en ~40% de tests (`.assert_called_once()` sin validar argumentos).

#### Library (178 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_locations_api.py` | 21 | unit |
| `tests/test_deck_repository.py` | 15 | unit |
| `tests/test_deck_api.py` | 15 | unit |
| `tests/test_repository.py` | 14 | unit |
| `tests/test_api.py` | 13 | unit |
| `tests/test_observability.py` | 9 | unit |
| `tests/test_nats.py` | 9 | unit |
| `tests/test_handlers.py` | 8 | unit |
| `tests/test_deckbuilder.py` | 46 | unit |
| `tests/test_advanced_filters.py` | 5 | unit |

> Auditoría de calidad detallada: [`docs/LIBRARY_TEST_QUALITY_AUDIT.md`](./LIBRARY_TEST_QUALITY_AUDIT.md) (2026-04-02). Puntuación: 6/10. Gaps principales: 10 endpoints sin test (7 deck cards/validate/analyze/suggestions, 3 items), mocking abusivo en deckbuilder (274 mocks sin spec, path principal de Rules Service sin cobertura), assertions débiles en ~30% de tests, `assert True` como test en handlers.

| `tests/integration/test_nats_real.py` | 8 | integration |
| `tests/integration/test_nats_e2e.py` | 7 | integration |
| `tests/integration/test_real_database_workflow.py` | 7 | integration |

#### Search (52 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_repository.py` | 29 | unit |
| `tests/test_api.py` | 23 | unit |

#### BFF (953 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_cache_middleware.py` | 61 | unit |
| `tests/test_websocket.py` | 48 | unit |
| `tests/test_rate_limit_middleware.py` | 41 | unit |
| `tests/test_aggregation_service.py` | 39 | unit |
| `tests/test_password.py` | 34 | unit |
| `tests/test_base_client.py` | 31 | unit |
| `tests/test_dependencies.py` | 26 | unit |
| `tests/test_auth_service.py` | 25 | unit |
| `tests/test_ip_block.py` | 24 | unit |
| `tests/test_library_client.py` | 23 | unit |
| `tests/test_aggregation_routes.py` | 22 | unit |
| `tests/test_auth_rate_limit.py` | 21 | unit |
| `tests/test_ocr_routes.py` | 21 | unit |
| `tests/test_batch_service.py` | 20 | unit |
| `tests/test_streaming.py` | 20 | unit |
| `tests/test_cache.py` | 19 | unit |
| `tests/test_auth_api.py` | 18 | unit |
| `tests/test_cli.py` | 18 | unit |
| `tests/test_search_client.py` | 18 | unit |
| `tests/test_auth_middleware.py` | 17 | unit |
| `tests/test_ingest_client.py` | 14 | unit |
| `tests/test_ingest_routes.py` | 14 | unit |
| `tests/test_nats_consumer.py` | 14 | unit |
| `tests/test_security_headers_middleware.py` | 14 | unit |
| `tests/test_batch_routes.py` | 13 | unit |
| `tests/test_payload_limit_middleware.py` | 13 | unit |
| `tests/test_search_routes.py` | 13 | unit |
| `tests/test_catalog_client.py` | 12 | unit |
| `tests/test_deck_routes.py` | 12 | unit |
| `tests/test_deck_client.py` | 10 | unit |
| `tests/test_ocr_client.py` | 9 | unit |
| `tests/test_rate_limit.py` | 9 | unit |
| `tests/test_health.py` | 8 | unit |
| `tests/test_library_proxy.py` | 11 | unit |
| `tests/test_catalog_proxy.py` | 5 | unit |
| `tests/test_import_routes.py` | 11 | unit |

> Auditoría de calidad detallada: [`docs/BFF_TEST_QUALITY_AUDIT.md`](./BFF_TEST_QUALITY_AUDIT.md) (2026-04-01). Puntuación: 5.5/10. Gaps principales: 18 endpoints de library sin test, audit_service sin test, request_logging middleware sin test, mocks circulares en batch/auth service, aserciones débiles en ~30-40% de los tests.
| `tests/integration/test_e2e_bff_proxy.py` | 34 | e2e |
| `tests/integration/test_e2e_complete_flow.py` | 31 | e2e |
| `tests/integration/test_e2e_bff_streaming.py` | 28 | e2e |
| `tests/integration/test_e2e_bff_websocket.py` | 28 | e2e |
| `tests/integration/test_e2e_bff_auth.py` | 25 | e2e |
| `tests/integration/test_ingest_service.py` | 22 | integration |
| `tests/integration/test_search_service.py` | 22 | integration |
| `tests/integration/test_library_service.py` | 20 | integration |
| `tests/integration/test_catalog_service.py` | 14 | integration |

#### OCR (220 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/test_ocr_real_photos.py` | 93 | unit |
| `tests/test_processor.py` | 107 | unit |
| `tests/test_routes.py` | 14 | unit |
| `tests/test_ocr_real.py` | 6 | unit |

> Auditoría de calidad detallada: [`docs/OCR_TEST_AUDIT.md`](./OCR_TEST_AUDIT.md) (2026-04-01 → actualizado 2026-04-02).

#### Vector (30 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/unit/test_indexer.py` | 24 | unit |
| `tests/unit/test_embeddings.py` | 6 | unit |
| `tests/unit/test_repository.py` | 2 | unit (solo import checks) |

> Auditoría de calidad detallada: [`docs/VECTOR_TEST_AUDIT.md`](./VECTOR_TEST_AUDIT.md) (2026-04-01). Puntuación: 5/10. Gaps principales: repository sin tests funcionales, endpoints HTTP sin tests, security sin tests, builders multi-TCG sin tests.

#### Rules (127 tests)

| Archivo | Tests | Tipo |
|---------|------:|------|
| `tests/unit/test_validator.py` | 31 | unit |
| `tests/unit/test_models.py` | 23 | unit |
| `tests/unit/test_routes.py` | 20 | unit |
| `tests/unit/test_seed_service.py` | 19 | unit |
| `tests/unit/test_repository.py` | 18 | unit |
| `tests/unit/test_schemas.py` | 16 | unit |

> Auditoría de calidad detallada: [`docs/RULES_TEST_QUALITY_AUDIT.md`](./RULES_TEST_QUALITY_AUDIT.md) (2026-04-02). Puntuación: 5.5/10. Gaps principales: 3 módulos sin tests (admin_routes 194 LOC, cache_service 218 LOC, sync_service 264 LOC), mocking abusivo en repository (reconstruye internals de SQLAlchemy), boilerplate extremo en validator (setup repetido x27), routes POST mockean toda la lógica. Helpers duplicados x3 entre archivos.

---

## 2. Dependencias de Infraestructura por Tipo de Test

### Unit Tests (1038 tests) — Sin infraestructura

| Recurso | Estrategia |
|---------|------------|
| PostgreSQL | `AsyncMock` / `MagicMock` de `AsyncSession` |
| NATS | `AsyncMock` del cliente NATS |
| Redis | Mock o DB 15 aislada (BFF) |
| APIs externas | `@patch` / `AsyncMock` (Scryfall, HuggingFace) |
| HTTP clients | `httpx.AsyncClient` con `app` (TestClient) |

**Requisitos CI:** Solo venvs de Python. Sin Docker.

### Integration Tests (139 tests) — PostgreSQL + NATS

| Recurso | Config |
|---------|--------|
| PostgreSQL | `mtcg_test` en `localhost:5432` (Alembic schema) |
| NATS | Puerto 4223 aislado (`docker-compose.test.yml`) |
| Redis | No __REDACTADO_AUTH__ |

**Servicios con integration tests:** ingest (12), catalog (27), library (22), bff (78)

**Requisitos CI:** Docker con PostgreSQL + NATS + red `infra_mtcg-network`

### E2E Tests (146 tests) — Stack completo

| Recurso | Config |
|---------|--------|
| Todos los microservicios | Corriendo vía `make e2e` |
| PostgreSQL | `mtcg` (base principal) |
| NATS | Puerto 4222 (producción) |
| Redis | Puerto 6380 |

**Solo BFF.** Tests con skips condicionales (servicios no disponibles = skip).

**Requisitos CI:** `make e2e` (stack completo con workers)

---

## 3. Flujo de Ejecución

### Setup inicial (después de `docker system prune`)

```bash
cd infra && make test-ready
```

Ejecuta:
1. `docker compose -f docker-compose.yml up -d` (PostgreSQL, NATS, Redis)
2. Espera PostgreSQL ready (`pg_isready`, 10 reintentos)
3. `CREATE DATABASE mtcg_test` (idempotente)
4. `alembic upgrade head` en `mtcg`
5. `alembic upgrade head` en `mtcg_test`

### Ejecución de tests

| Comando | Qué ejecuta | Infraestructura requerida |
|---------|-------------|---------------------------|
| `make test` | Todos los tests (7 servicios, secuencial) | `make dev` corriendo |
| `make test-unit` | Solo unit (`-m "not integration"`) | Solo venvs |
| `make test-infra` | Levanta NATS test (4223) | Docker |
| `make test-integration` | Integration tests (ingest, catalog, library) | `make test-infra` + PostgreSQL |

### Variables de entorno (`infra/.env.test`)

```
TEST_DATABASE_URL=postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test
TEST_NATS_URL=__REDACTADO_NATS_USER_PASS__//localhost:4223
TEST_REDIS_URL=redis://:__REDACTADO_REDIS_PASSWORD__@localhost:6380
```

### Ejecución individual

```bash
cd microservices/<servicio> && source .venv/bin/activate && pytest tests/ -v
```

---

## 4. Markers de Pytest

### Registrados (en `pyproject.toml`)

| Marker | Registrado en | Uso |
|--------|---------------|-----|
| `integration` | ingest, catalog, library, bff, vector | 126 usos |
| `asyncio` | (auto via `asyncio_mode = "auto"`) | 697 usos |

### No registrados (generan warning)

| Marker | Servicio | Usos | Problema |
|--------|----------|------|----------|
| `e2e` | bff | 47 | `PytestUnknownMarkWarning` en cada ejecución |
| `skipif` | varios | 3 | Builtin de pytest, no requiere registro |

**Acción requerida:** Registrar `e2e` en `microservices/bff/pyproject.toml`.

### Configuración `asyncio_mode`

Todos los servicios usan `asyncio_mode = "auto"` en `pyproject.toml`, lo que permite omitir `@pytest.mark.asyncio` en tests async.

---

## 5. Cobertura de Código

### Estado actual

| Servicio | `pytest-cov` instalado | `[tool.coverage]` configurado | `fail_under` |
|----------|:----------------------:|:-----------------------------:|:------------:|
| ingest | Si | Si (`source=["src"]`) | No |
| catalog | Si | No | No |
| library | Si | Si (`source=["src"]`) | No |
| search | Si | No | No |
| bff | Si | Si (`source=["src"]`, `branch=true`) | No |
| ocr | Si | Si (`source=["src"]`) | No |
| vector | Si | No | No |

**Ningún servicio tiene `fail_under` configurado.** La cobertura se puede ejecutar pero no falla si baja de un umbral.

---

## 6. Hallazgos y Gaps para CI/CD

### Listo para CI/CD

1. **Tests ejecutables con un solo comando** — `make test` corre los 7 servicios
2. **Separación clara unit vs integration** — marker `integration` + `make test-unit`
3. **APIs externas 100% mockeadas** — Scryfall, HuggingFace, ninguna llamada real en tests
4. **Infraestructura dockerizada** — `docker-compose.test.yml` para NATS aislado
5. **DB schema via Alembic** — No hardcodeado en fixtures, reproducible
6. **Aislamiento por tenant** — UUID único por test run, sin colisiones
7. **`.env.test` centralizado** — Configuración de test en un solo archivo

### Gaps Identificados

#### G1. Sin timeout en tests (Riesgo: ALTO para CI)

No hay `pytest-timeout` instalado en ningún servicio. Un test colgado (ej: conexión a DB que no responde) bloquea el pipeline completo indefinidamente.

**Impacto CI:** Pipeline colgado sin feedback.
**Acción:** Agregar `pytest-timeout` a dependencias dev y configurar:
```toml
[tool.pytest.ini_options]
timeout = 30  # unit tests
# integration: timeout = 60 via marker
```

#### G2. Sin umbrales de cobertura (`fail_under`)

`pytest-cov` está instalado pero sin `fail_under`. La cobertura puede bajar sin que nadie lo note.

**Acción:** Agregar `fail_under` progresivamente:
```toml
[tool.coverage.report]
fail_under = 70  # ajustar por servicio
```

#### G3. Marker `e2e` no registrado en BFF

47 tests usan `@pytest.mark.e2e` pero no está registrado en `pyproject.toml`, generando `PytestUnknownMarkWarning` en cada ejecución.

**Acción:** Agregar al `pyproject.toml` del BFF:
```toml
markers = [
    "integration: ...",
    "e2e: marks tests as end-to-end (require full stack running)"
]
```

#### G4. Frontend sin tests (0 tests)

SvelteKit app con auth JWT, collection CRUD, locations, decks, OCR scan, semantic search — sin ningún test automatizado. No hay Vitest, Jest ni Playwright configurados.

**Impacto CI:** Frontend desplegable sin validación alguna.
**Acción:** Evaluar Vitest para unit tests de lógica y Playwright para E2E.

#### G5. ~~Mobile con test placeholder~~ ✅ RESUELTO (2026-02-25)

Flutter app (`mobile/`) ahora tiene **181 tests** cubriendo modelos, servicios y providers:

| Categoría | Archivos | Tests | Estrategia |
|-----------|---------|------:|------------|
| Models | 5 | 79 | Serialización JSON + regresiones `@JsonKey` |
| Services | 6 | 44 | HTTP mock via `DioAdapter` (`http_mock_adapter`) |
| Providers | 5 | 57 | Stubs con `Fake` implements (sin codegen) |
| Widget | 1 | 1 | Smoke test placeholder |
| **Total** | **17** | **181** | `flutter test` — sin infraestructura |

**Patrón adoptado:** `class StubXxx extends Fake implements XxxService {}` (mockito 5.x null-safe sin `@GenerateMocks`).
**Sin tests de widget/UI** — decisión explícita: evitar tests frágiles que rompan por cambios visuales.

Ver detalle en sección §10 (Mobile Tests).

#### G6. Tests con `time.sleep()` (potencial flaky)

| Archivo | Sleeps | Motivo |
|---------|--------|--------|
| `bff/tests/test_ip_block.py` | `time.sleep(2)` | Rate limit window |
| `bff/tests/test_cache.py` | 2x `time.sleep(2)` | Cache TTL |
| `bff/tests/test_batch_service.py` | 2x `asyncio.sleep(10)` | Simulación de timeout |
| Varios integration tests | `asyncio.sleep(0.1-0.5)` | Espera de procesamiento NATS |

**Riesgo:** Bajo para unit tests. Los `asyncio.sleep(10)` en batch_service están dentro de mocks y no se ejecutan realmente. Los sleeps en integration tests son necesarios para esperar procesamiento asíncrono.

#### G7. Ejecución secuencial de tests

`make test` ejecuta los 7 servicios uno a uno en un loop bash. En CI, esto es subóptimo.

**Acción:** Para CI, definir jobs paralelos por servicio (cada uno con su propio step).

#### G8. Sin archivo CI/CD configurado

No existe `.github/workflows/`, `.gitlab-ci.yml`, ni ningún archivo de pipeline.

**Acción:** Crear cuando se inicie CI/CD (fuera del alcance de esta auditoría).

#### G9. Red Docker externa requerida para integration tests

`docker-compose.test.yml` usa `networks: mtcg-network: external: true`. Si la red no existe (ej: CI fresh), los tests de integración fallan.

**Acción:** Crear la red en el step de setup del pipeline o cambiar a `external: false` en un compose override para CI.

---

## 7. Fixtures Compartidas

### Package: `mtcg-common-tests`

**Ubicación:** `packages/mtcg-common-tests/mtcg_common_tests/nats.py`

Provee helpers NATS reutilizados por ingest, catalog y library:

| Fixture | Scope | Descripción |
|---------|-------|-------------|
| `verify_nats_running()` | session | Verifica conectividad NATS |
| `setup_nats_streams()` | session | Crea S_CMD, S_EVT, S_SYS, S_DLQ |
| `nats_client()` | function | Conexión NATS por test |
| `nats_js()` | function | Contexto JetStream |
| `cleanup_nats_streams()` | function | Limpieza post-test |
| `publish_test_event()` | — | Publicar evento de prueba |
| `wait_for_message()` | — | Esperar mensaje con timeout |
| `purge_stream()` | — | Vaciar stream |

### Patrones comunes en conftest.py

| Patrón | Servicios | Descripción |
|--------|-----------|-------------|
| `test_engine` (session) | ingest, library, search | AsyncPG engine con NullPool |
| `db_session` (function) | todos | Session con cleanup automático |
| `mock_nats` | ingest, library | AsyncMock del cliente NATS |
| `http_client` | ingest, library, search | `httpx.AsyncClient(app=app)` |
| `patch_settings` (autouse) | ingest, library | Parchea settings globales |
| `cleanup_asyncio_tasks` (autouse) | catalog | Cancela tareas async huérfanas |

---

## 8. Aislamiento y Limpieza de Datos

### Estrategia por servicio

| Servicio | Aislamiento | Limpieza |
|----------|-------------|----------|
| ingest | UUID tenant por test | DELETE en fixture cleanup |
| catalog | UUID tenant por test | `integration_cleanup_sample_data` (respeta FK order) |
| library | UUID tenant + user por test | DELETE con FK order en fixture |
| search | Fixture inserta/limpia catalog_items | DELETE al inicio del test |
| bff (unit) | MockDBSession | No requiere (todo es mock) |
| bff (e2e) | Skips condicionales | Depende del stack |
| ocr | Stateless | No requiere |
| vector | Mock repository | No requiere |

### Schema de DB

El schema es manejado exclusivamente por Alembic (`infra/alembic/`). Los fixtures de test NO crean ni modifican tablas. Esto garantiza que los tests validan contra el schema real de producción.

---

## 9. Propuesta de Pipeline CI/CD

### Stages recomendados

```
┌─────────────────────────────────────────────────────────┐
│ Stage 1: Setup                                          │
│  - Checkout code                                        │
│  - Cache venvs por servicio                             │
│  - Instalar dependencias                                │
└───────────────────────────┬─────────────────────────────┘
                            │
┌───────────────────────────▼─────────────────────────────┐
│ Stage 2: Unit Tests (paralelo, 7 jobs)                  │
│  - pytest tests/ -m "not integration" --timeout=30      │
│  - Sin Docker                                           │
│  - Servicios: ingest, catalog, library, search,         │
│               bff, ocr, vector                          │
└───────────────────────────┬─────────────────────────────┘
                            │
┌───────────────────────────▼─────────────────────────────┐
│ Stage 3: Integration Tests (requiere Docker)            │
│  - PostgreSQL + NATS en containers                      │
│  - Alembic migrations en mtcg_test                      │
│  - pytest tests/ -m "integration" --timeout=60          │
│  - Servicios: ingest, catalog, library, bff             │
└───────────────────────────┬─────────────────────────────┘
                            │
┌───────────────────────────▼─────────────────────────────┐
│ Stage 4: E2E Tests (opcional, manual trigger)           │
│  - make e2e (stack completo)                            │
│  - Solo BFF E2E suite                                   │
│  - Ejecutar solo en PRs a main o release                │
└─────────────────────────────────────────────────────────┘
```

### Tiempos estimados de ejecución

Los unit tests de todos los servicios se recolectan en ~4 segundos total. La ejecución completa de `make test` depende del runner, pero con paralelización por servicio el cuello de botella será el servicio más lento (BFF con 803 tests).

---

## 10. Checklist para Activar CI/CD

- [ ] Registrar marker `e2e` en BFF `pyproject.toml`
- [ ] Agregar `pytest-timeout` a todos los servicios
- [ ] Configurar `fail_under` en cobertura (progresivo)
- [ ] Crear archivo de pipeline (GitHub Actions / GitLab CI)
- [ ] Configurar Docker services en CI (PostgreSQL + NATS)
- [ ] Resolver red Docker externa (`infra_mtcg-network`) para CI
- [ ] Agregar cache de venvs en CI
- [ ] Configurar test report artifacts (JUnit XML)
- [ ] (Opcional) Agregar tests frontend con Vitest
- [x] (Opcional) Agregar tests mobile reales con Flutter test — ✅ 181 tests (2026-02-25)

---

## 10. Mobile Tests (Flutter)

**Fecha:** 2026-02-25
**Total:** 181 tests | 17 archivos | 100% passing
**Comando:** `cd mobile && flutter test`
**Infraestructura requerida:** Ninguna (todo mockeado)

### Detalle por Archivo

#### Models (79 tests)

| Archivo | Tests | Qué valida |
|---------|------:|------------|
| `test/models/auth_test.dart` | 13 | `TokenResponse`, `UserResponse` — snake_case `@JsonKey`, regresiones `is_active` |
| `test/models/deck_test.dart` | 13 | `Deck`, `CreateDeckRequest.toJson()`, `DeckStats` — snake_case fields |
| `test/models/game_test.dart` | 9 | `Game`, `GameFormat` — regresión `is_active=false` (bug de producción) |
| `test/models/library_test.dart` | 24 | `LibraryItem` (14 campos), `Location`, `LocationType.displayName` |
| `test/models/search_test.dart` | 20 | `CollectionPrinting`, `CollectionSearchResult`, `SemanticSearchResult` |

#### Services (44 tests)

| Archivo | Tests | Qué valida |
|---------|------:|------------|
| `test/services/auth_service_test.dart` | 8 | `login()` → `TokenResponse`, error 401 → `ApiError` |
| `test/services/deck_service_test.dart` | 9 | `getDecks()` con `include_archived`, `createDeck`, `updateDeck`, `deleteDeck` |
| `test/services/game_service_test.dart` | 4 | `getGames()` → `{"items": [...]}`, `getFormats()` |
| `test/services/library_service_test.dart` | 8 | `getItems()`, `getLocations()` → plain array (no `{"items":[]}`) |
| `test/services/location_service_test.dart` | 8 | `getLocations()`, `createLocation`, `updateLocation`, `deleteLocation` |
| `test/services/search_service_test.dart` | 7 | `getCardVersions()` → key `"versions"` (no `"items"`), `searchCatalog`, `searchCollection` |

#### Providers (57 tests)

| Archivo | Tests | Qué valida |
|---------|------:|------------|
| `test/providers/auth_provider_test.dart` | 8 | `AuthState` transitions, login/logout |
| `test/providers/library_provider_test.dart` | 17 | `loadFirstPage`, `loadNextPage`, `deleteItem`, `applyFilters`, `loadLocations` |
| `test/providers/location_provider_test.dart` | 10 | `loadAll`, `create`, `update`, `delete`, `LocationState` defaults |
| `test/providers/deck_provider_test.dart` | 10 | `loadAll`, `create`, `update` (inline), `delete`, `toggleShowArchived` |
| `test/providers/search_provider_test.dart` | 12 | `loadGames`, `search`, `setScope`, `setGameFilter`, `clearResults`, `SearchState` defaults |

#### Widget (1 test)

| Archivo | Tests | Qué valida |
|---------|------:|------------|
| `test/widget_test.dart` | 1 | Smoke test placeholder |

### Estrategia de Mocking

**Servicios HTTP:** `DioAdapter` de `http_mock_adapter` — intercepta llamadas Dio sin red real.

```dart
// Patrón en service tests:
dioAdapter.onGet('/games', (server) => server.reply(200, {'items': [...]}));
```

**Providers:** `class StubXxx extends Fake implements XxxService {}` — override manual de métodos necesarios, sin `@GenerateMocks`.

```dart
// Patrón en provider tests:
class StubDeckService extends Fake implements DeckService {
  List<Deck>? _decksResult;
  void stubGetDecks(List<Deck> d) => _decksResult = d;

  @override
  Future<List<Deck>> getDecks({bool includeArchived = false}) async {
    return _decksResult ?? [];
  }
}
```

**Rationale:** `mockito` 5.x en Dart null-safe requiere `@GenerateMocks` + build_runner para mocks tipados. Los stubs `Fake` son más explícitos, no requieren codegen, y son suficientes para tests de provider.

### Cobertura — Decisiones de Diseño

- **Incluido:** JSON serialization (regresiones `@JsonKey`), HTTP parsing, state transitions
- **Excluido:** Widget/UI tests — decisión explícita para evitar tests frágiles que rompan por cambios visuales
- **Sin integration tests:** App consume BFF vía HTTP; mocks cubren el contrato sin infraestructura
