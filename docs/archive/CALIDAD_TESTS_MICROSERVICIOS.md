# Análisis de Calidad de Tests - Microservicios

**Fecha:** 2026-02-07 (Actualizado: BFF tests completados)
**Autor:** Claude Code

## Resumen Ejecutivo

| Servicio | Tests | Tests Passing | Tests Failing | Coverage |
|----------|-------|---------------|---------------|----------|
| **Catalog** | 99 | 95 (96%) | 4 (NATS integration) | Alta |
| **Library** | 97 | 93 (96%) | 4 (NATS integration) | Alta |
| **Ingest** | 43 | 42 (98%) | 1 (NATS integration) | Alta |
| **Search** | 36 | 36 (100%) | 0 | Completa |
| **BFF** | 718 | 718 (100%) | 0 | Muy Alta |

**Total:** 993 tests ~97% passing rate

### Observabilidad

✅ **Stack de observabilidad completo implementado (2026-02-06):**
- Prometheus: Métricas HTTP y del sistema
- Loki: Logs centralizados
- Grafana: Dashboards y visualización
- cAdvisor: Métricas de contenedores
- Node Exporter: Métricas de hardware

### Tests de Integración

- **PostgreSQL real**: Todos los servicios usan DB real en tests de integración
- **NATS real**: Catalog, Library, Ingest tienen tests con NATS JetStream real

## Análisis por Servicio

### 1. Catalog Service (104 tests) ⭐⭐⭐⭐⭐

**Ubicación:** `microservices/catalog/tests/`

**Estructura:**
```
tests/
├── conftest.py                    # Configuración general
├── test_api.py                    # Tests de API HTTP
├── test_repository.py             # Tests de repositorio (DB)
├── test_adapters.py               # Tests de adaptadores
├── test_processed_event.py        # Tests de idempotencia
├── test_outbox_repository.py      # Tests de outbox pattern
├── test_nats_consumer.py          # Tests de consumidor NATS
├── test_nats_publisher.py         # Tests de publicador NATS
├── test_nats_handler.py           # Tests de handler de eventos
├── test_dlq_consumer.py           # Tests de Dead Letter Queue
└── integration/                   # Tests de integración
    ├── conftest.py                # Fixtures para DB real
    ├── test_real_database_workflow.py     # 8 tests con PostgreSQL real
    ├── test_nats_e2e.py           # 4 tests E2E con NATS mockeado
    ├── test_nats_real.py          # 10 tests con NATS REAL
    └── test_nats_real_v2.py       # 8 tests con NATS REAL
```

**Características destacadas:**

✅ **PostgreSQL real:**
```python
# tests/integration/conftest.py:22
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg"

# tests/integration/test_real_database_workflow.py
async def test_catalog_item_crud_workflow(
    integration_db_session,  # ← Sesión real de PostgreSQL
    integration_tenant_id: str,
    integration_user_id: str,
):
    # Crea datos reales en la base de datos
    catalog_item_id = uuid.uuid4()
    item = CatalogItem(
        id=catalog_item_id,
        game_id=game_id,
        canonical_name="Test Card",
        # ...
    )
    integration_db_session.add(item)
    await integration_db_session.commit()

    # Lee los datos de vuelta
    repo = CatalogRepository(integration_db_session)
    retrieved = await repo.get_by_id(catalog_item_id)
    assert retrieved.canonical_name == "Test Card"
```

✅ **Tests de NATS E2E (mockeado):**
```python
# tests/integration/test_nats_e2e.py
async def test_outbox_relay_publishes_to_nats(
    integration_db_session,
    integration_tenant_id: str,
    integration_user_id: str,
):
    # Crea evento en outbox (DB real)
    event = EventEnvelope(...)
    outbox_repo = OutboxRepository(integration_db_session)
    await outbox_repo.insert(event)
    await integration_db_session.commit()

    # Publica a NATS (JetStream mockeado ⚠️)
    mock_js = Mock(spec=JetStreamContext)
    mock_js.publish = AsyncMock()

    relay = OutboxRelay(js=mock_js, ...)
    published = await relay._publish_pending()

    assert published >= 1
    assert mock_js.publish.called
```

✅ **Tests de NATS REAL (NUEVO - 2026-02-05):**
```python
# tests/integration/test_nats_real_v2.py
async def test_publish_and_consume_event(
    nats_service,  # ← BaseNatsService conectado a NATS real
    nats_js,       # ← JetStreamContext real
    integration_tenant_id: str,
):
    # Publica evento a NATS JetStream real
    event = await create_sample_ingest_event(...)
    ack = await nats_js.publish(
        "evt.ingest.accepted.v1",
        json.dumps(event).encode(),
    )
    assert ack.stream == "S_EVT"

    # Consume evento desde NATS real
    consumer_name = f"test-sub-{uuid.uuid4().hex[:8]}"
    psub = await nats_js.pull_subscribe(
        "evt.ingest.accepted.v1",
        consumer_name,
    )
    msgs = await psub.fetch(50, timeout=5)

    # Filtra por tenant_id para aislar tests
    msg = None
    for m in msgs:
        raw = m.data if isinstance(m.data, bytes) else json.dumps(m.data).encode()
        data = json.loads(raw)
        if data.get("tenant_id") == integration_tenant_id:
            msg = m
            break

    assert msg is not None
    await msg.ack()
```

**8 Tests con NATS real implementados:**
| Test | Descripción |
|------|-------------|
| `test_publish_event_to_nats` | Publica evento a JetStream |
| `test_publish_and_consume_event` | Publica y consume evento |
| `test_outbox_relay_publishes_to_nats` | OutboxRelay publica a NATS |
| `test_consumer_processes_event_from_nats` | Consumer recibe y parsea eventos |
| `test_complete_ingestion_flow` | Flujo E2E de ingesta |
| `test_reconnection_after_failure` | Estado de conexión |
| `test_multiple_concurrent_connections` | Conexiones concurrentes |
| `test_dlq_receives_failed_messages` | DLQ recibe mensajes fallidos |

**Limitaciones:**
- ⚠️ Tests de NATS mockeados siguen existiendo (`test_nats_e2e.py`)
- ❌ No hay tests E2E completos (HTTP → NATS → DB → NATS)

**Requisitos:**
- PostgreSQL corriendo en `localhost:5432`
- Base de datos `mtcg` creada
- Extensiones: `uuid-ossp`, `pg_trgm`

---

### 2. Library Service (101 tests) ⭐⭐⭐⭐

**Ubicación:** `microservices/library/tests/`

**Estructura:**
```
tests/
├── conftest.py                    # Configuración general
├── test_api.py                    # Tests de API HTTP
├── test_repository.py             # Tests de repositorio (DB)
├── test_handlers.py               # Tests de handlers NATS
├── test_advanced_filters.py       # Tests de filtros avanzados
├── test_locations_api.py          # Tests de API de locations
├── test_observability.py          # Tests de métricas y health
├── test_nats.py                   # Tests de NATS (consumer, DLQ)
└── integration/                   # Tests de integración
    ├── conftest.py                # Fixtures para DB real
    ├── test_real_database_workflow.py     # 6 tests con PostgreSQL real
    ├── test_nats_e2e.py           # 5 tests E2E con NATS
    └── test_nats_real.py          # 8 tests con NATS REAL
```

**Características destacadas:**

✅ **PostgreSQL real:**
```python
# tests/conftest.py:41
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"

@pytest_asyncio.fixture(scope="session")
async def test_engine(test_settings: Settings):
    engine = create_async_engine(
        test_settings.database_url,
        echo=False,
        poolclass=NullPool,
    )

    # Crea tablas reales
    async with engine.begin() as conn:
        await conn.execute(text("CREATE EXTENSION IF NOT EXISTS \"uuid-ossp\""))
        # Crea ENUMs, tablas, índices...
```

✅ **Tests de filtros avanzados:**
```python
# tests/test_advanced_filters.py
async def test_search_by_color_filter(db_session):
    # Prueba filtros de colores MTG (W, U, B, R, G, C)
    result = await repo.search_items(
        tenant_id=tenant_id,
        user_id=user_id,
        filters=SearchFilter(colors=["U", "B"]),
    )
```

✅ **Tests de observabilidad:**
```python
# tests/test_observability.py
async def test_health_endpoint():
    response = await client.get("/health")
    assert response.status_code == 200
    assert response.json()["service"] == "library-service"
```

**Limitaciones:**
- ⚠️ NATS está mockeado en la mayoría de tests
- ⚠️ Los tests de integración NATS están en una carpeta separada

**Requisitos:**
- PostgreSQL corriendo en `localhost:5432`
- Base de datos `mtcg_test` creada
- Extensiones: `uuid-ossp`

---

### 3. Ingest Service (43 tests) ⭐⭐⭐

**Ubicación:** `microservices/ingest/tests/`

**Estructura:**
```
tests/
├── conftest.py                    # Configuración general
├── test_api.py                    # 11 tests de API HTTP
├── test_handlers.py               # 5 tests de handlers
├── test_repository.py             # 8 tests de repositorio (DB)
├── test_nats_consumer.py          # 5 tests de consumidor NATS
├── test_outbox_relay.py           # 5 tests de outbox relay
├── test_processed_event.py        # 3 tests de idempotencia
└── integration/                   # Tests de integración
    └── test_nats_real.py          # 11 tests con NATS REAL
```

**Características destacadas:**

✅ **PostgreSQL real:**
```python
# tests/conftest.py:23
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"

@pytest_asyncio.fixture(scope="session")
async def test_engine(test_settings: Settings):
    engine = create_async_engine(
        test_settings.database_url,
        echo=False,
        poolclass=NullPool,
    )

    # Crea tablas manualmente
    async with engine.begin() as conn:
        await conn.execute(text("CREATE EXTENSION IF NOT EXISTS \"uuid-ossp\""))

        # Crea tabla tenant (requerida por ingestion)
        await conn.execute(text("""
            CREATE TABLE IF NOT EXISTS tenant (
                id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
                code VARCHAR(50) NOT NULL UNIQUE,
                ...
            )
        """))
```

✅ **Tests de API HTTP:**
```python
# tests/test_api.py
async def test_submit_ingestion_success(async_client):
    response = await async_client.post(
        "/ingest",
        json={
            "source": "paste",
            "items": [
                {"raw_text": "Lightning Bolt", "quantity": 4},
            ],
        },
    )
    assert response.status_code == 202
    data = response.json()
    assert "batch_id" in data
```

**Limitaciones:**
- ❌ No hay carpeta de integración
- ❌ No hay tests de NATS real
- ❌ Menos tests que Catalog/Library

**Requisitos:**
- PostgreSQL corriendo en `localhost:5432`
- Base de datos `mtcg_test` creada
- Extensiones: `uuid-ossp`

---

### 4. Search Service (36 tests) ⭐⭐⭐

**Ubicación:** `microservices/search/tests/`

**Estructura:**
```
tests/
├── conftest.py                    # Configuración general
├── test_api.py                    # 17 tests de API HTTP
└── test_repository.py             # 19 tests de repositorio (DB)
```

**Características destacadas:**

✅ **PostgreSQL real:**
```python
# tests/conftest.py:20
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"

@pytest_asyncio.fixture(scope="session")
async def test_engine(test_settings: Settings):
    engine = create_async_engine(
        test_settings.database_url,
        echo=False,
        poolclass=NullPool,
    )

    # Crea tabla catalog_item manualmente
    async with engine.begin() as conn:
        # Intenta crear extensión pg_trgm (opcional)
        try:
            await conn.execute(text("CREATE EXTENSION IF NOT EXISTS pg_trgm"))
        except Exception:
            pass  # Extension puede no estar disponible

        await conn.execute(text("""
            CREATE TABLE IF NOT EXISTS catalog_item (
                id UUID PRIMARY KEY,
                game_id UUID NOT NULL,
                set_id VARCHAR(50) NOT NULL,
                ...
            )
        """))
```

✅ **Tests de búsqueda con filtros:**
```python
# tests/test_repository.py
async def test_search_with_filters(db_session, sample_data):
    results = await repo.search(
        session=db_session,
        query="Lightning",
        filters=SearchFilter(
            set_id="lea",
            colors=["R"],
            rarity="common",
        ),
    )
    assert len(results) > 0
```

✅ **Tests de metadata:**
```python
# tests/test_repository.py
async def test_get_sets(db_session, sample_data):
    sets = await repo.get_sets(db_session)
    assert len(sets) > 0

async def test_get_rarities(db_session, sample_data):
    rarities = await repo.get_rarities(db_session)
    assert "common" in rarities
```

**Limitaciones:**
- ❌ No hay tests de NATS (Search no usa NATS todavía)
- ❌ No hay carpeta de integración
- ❌ Menos tests que Catalog/Library

**Requisitos:**
- PostgreSQL corriendo en `localhost:5432`
- Base de datos `mtcg_test` creada
- Extensiones: `uuid-ossp`, `pg_trgm` (opcional)

---

### 5. BFF API Gateway (718 tests) ⭐⭐⭐⭐

**Ubicación:** `microservices/bff/tests/`

**Estructura:**
```
tests/
├── conftest.py                    # Configuración general
├── test_health.py                 # 7 tests de health endpoints
├── test_auth_api.py               # 25 tests de auth (con DB real)
├── test_auth_middleware.py        # 19 tests de middleware JWT
├── test_auth_service.py           # Tests de servicio de autenticación
├── test_password.py               # Tests de hashing de contraseñas
├── test_base_client.py            # 22 tests de cliente HTTP base
├── test_catalog_client.py         # 14 tests de cliente Catalog
├── test_catalog_proxy.py          # 4 tests de proxy Catalog
├── test_library_client.py         # 47 tests de cliente Library
├── test_library_proxy.py          # 10 tests de proxy Library
├── test_search_client.py          # 17 tests de cliente Search
├── test_search_routes.py          # 11 tests de rutas Search
├── test_ingest_client.py          # 13 tests de cliente Ingest
├── test_ingest_routes.py          # 14 tests de rutas Ingest
├── test_aggregation_service.py    # Tests de servicio de agregación
├── test_aggregation_routes.py     # 10 tests de rutas de agregación
├── test_batch_service.py          # Tests de servicio de batch
├── test_batch_routes.py           # 34 tests de rutas de batch
├── test_streaming.py              # 19 tests de streaming (endpoint + utilidades)
├── test_websocket.py              # 40 tests de WebSocket
├── test_rate_limit_middleware.py  # 34 tests de rate limiting
├── test_cache_middleware.py       # 18 tests de caching
├── test_cli.py                    # Tests de CLI
├── test_dependencies.py           # Tests de dependencias
└── integration/                   # Tests de integración con servicios reales
    ├── conftest.py                # Fixtures para servicios reales
    ├── test_library_service.py    # 19 tests con Library Service real
    ├── test_catalog_service.py    # Tests con Catalog Service real
    ├── test_search_service.py     # Tests con Search Service real
    └── test_e2e_complete_flow.py  # Tests E2E completos
```

**Características destacadas:**

✅ **PostgreSQL real (solo para auth):**
```python
# tests/test_auth_api.py:20
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"

@pytest_asyncio.fixture(scope="session")
async def setup_test_database():
    """Set up test database tables once per session."""
    engine = create_async_engine(TEST_DATABASE_URL, ...)
    async with engine.begin() as conn:
        await conn.run_sync(lambda conn: Base.metadata.create_all(conn))
```

⚠️ **Servicios downstream mockeados:**
```python
# tests/test_catalog_proxy.py:66
with patch(
    "bff_service.services.catalog_client.CatalogServiceClient.search_cards",
    new=AsyncMock(return_value=mock_response),  # ← Siempre funciona
):
    response = client.get("/api/v1/catalog/cards?name=Lightning+Bolt")
    assert response.status_code == 200
```

✅ **Tests de integración con servicios reales (NUEVO - 2026-02-07):**
- 19 tests de integración con Library Service real (`test_library_service.py`)
- Tests con Catalog Service real (`test_catalog_service.py`)
- Tests con Search Service real (`test_search_service.py`)
- Tests E2E completos (`test_e2e_complete_flow.py`)

✅ **Tests de streaming endpoint (NUEVO - 2026-02-07):**
- 4 tests del endpoint `/library/items/stream` usando `httpx.AsyncClient` + `ASGITransport`
- Tests cubren: validación de formato, NDJSON, SSE, filtros
- Mock de `LibraryServiceClient` para aislar del servicio downstream

**Limitaciones:**
- ⚠️ Redis está mockeado (rate limiting, caching)
- ⚠️ Tests de integración requieren servicios corriendo

**Requisitos:**
- PostgreSQL corriendo en `localhost:5432`
- Base de datos `mtcg_test` creada (solo para tests de auth)
- Library Service en `localhost:8002` (para tests de integración)
- Catalog Service en `localhost:8001` (para tests de integración)

---

## Comparativa de Calidad

### Cobertura de Componentes

| Componente | Catalog | Library | Ingest | Search | BFF |
|------------|---------|---------|--------|--------|-----|
| API HTTP | ✅ | ✅ | ✅ | ✅ | ✅ |
| Repository (DB) | ✅ | ✅ | ✅ | ✅ | ⚠️ (Auth only) |
| NATS Consumer | ✅ | ✅ | ✅ | ❌ | ❌ |
| NATS Publisher | ✅ | ✅ | ✅ | ❌ | ❌ |
| Outbox Pattern | ✅ | ✅ | ✅ | ❌ | ❌ |
| Idempotencia | ✅ | ✅ | ✅ | ❌ | ❌ |
| DLQ | ✅ | ✅ | ✅ | ❌ | ❌ |
| Middleware | ❌ | ❌ | ❌ | ❌ | ✅ |
| Integración DB real | ✅ | ✅ | ✅ | ✅ | ⚠️ (Auth only) |
| Integración NATS real | ✅ **(NUEVO)** | ❌ | ❌ | ❌ | ❌ |

### Calidad de Tests

| Servicio | Tests Unitarios | Tests Integración DB | Tests Integración NATS | Tests E2E | Calidad |
|----------|----------------|---------------------|----------------------|-----------|---------|
| Catalog | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ **(NUEVO)** | ❌ | ⭐⭐⭐⭐⭐ |
| Library | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐ | ❌ | ⭐⭐⭐⭐ |
| Ingest | ⭐⭐⭐ | ⭐⭐⭐ | ❌ | ❌ | ⭐⭐⭐ |
| Search | ⭐⭐⭐ | ⭐⭐⭐ | ❌ | ❌ | ⭐⭐⭐ |
| BFF | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ❌ | ⚠️ | ⭐⭐⭐⭐ |

## Hallazgos Principales

### 1. Todos usan PostgreSQL real ✅

Todos los servicios tienen tests que usan una base de datos PostgreSQL real:

```python
# Todos los conftest.py tienen:
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg"
# o
TEST_DATABASE_URL = "postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg_test"
```

**Esto es EXCELENTE** - permite detectar:
- Errores de SQL
- Problemas de migraciones
- Relaciones entre tablas
- Constraints y validaciones de DB

### 2. Catalog Service tiene tests de NATS real ✅ (NUEVO - 2026-02-05)

Catalog Service ahora tiene tests de integración con NATS JetStream real:

```python
# catalog/tests/integration/test_nats_real_v2.py
@pytest_asyncio.fixture(scope="function")
async def nats_service():
    """Create NATS service for each test."""
    service = BaseNatsService(nats_url="__REDACTADO_NATS_USER_PASS__//localhost:4222")
    await service.connect()
    yield service
    await service.close()

@pytest_asyncio.fixture(scope="function")
async def nats_js(nats_service):
    """Get JetStream context from NATS service."""
    yield nats_service.jetstream  # ← JetStream real
```

**8 tests implementados:**
- Publicar eventos a JetStream
- Consumir eventos desde JetStream
- OutboxRelay publica a NATS
- Consumer recibe y parsea eventos
- Flujo E2E de ingesta
- Conexiones concurrentes
- DLQ recibe mensajes fallidos

**Esto es EXCELENTE** - permite detectar:
- Problemas de conexión con NATS
- Issues con JetStream
- Formato incorrecto de mensajes
- Configuración incorrecta de streams/consumers

### 3. Library e Ingest también tienen tests de NATS real ✅ (NUEVO - 2026-02-05)

Library e Ingest Service ahora tienen tests de integración con NATS JetStream real:

**Library Service (8 tests NATS real):**
```python
# library/tests/integration/test_nats_real.py
async def test_consumer_with_real_nats(nats_container):
    # Conecta a NATS real
    nc = await nats.connect(nats_container)
    js = nc.jetstream()

    # Publica evento real
    await js.publish("evt.catalog.resolved.v1", ...)

    # Verifica que el consumidor lo procese
```

**Ingest Service (11 tests NATS real):**
```python
# ingest/tests/integration/test_nats_real.py
async def test_consumer_processes_event_from_nats(
    nats_service,  # ← BaseNatsService conectado a NATS real
    nats_js,       # ← JetStreamContext real
):
    # Publica evento a NATS JetStream real
    await nats_js.publish("cmd.ingest.submit.v1", ...)

    # Consume evento desde NATS real
    consumer = IngestCommandConsumer(js=nats_js, ...)
    await consumer.start()
```

**Esto es EXCELENTE** - permite detectar:
- Problemas de conexión con NATS
- Issues con JetStream
- Formato incorrecto de mensajes
- Configuración incorrecta de streams/consumers

### 4. BFF tiene tests de integración con servicios reales ✅ (NUEVO - 2026-02-07)

El BFF ahora tiene tests de integración que verifican la comunicación real con:
- ✅ Library Service (19 tests: CRUD items, locations, stats, pagination, filters)
- ✅ Catalog Service (búsqueda de cartas para fixtures)
- ⚠️ Search Service (tests parciales)
- ⚠️ Ingest Service (tests parciales)

**Bugs encontrados y corregidos durante la implementación:**
- `condition_enum` no se asignaba en `upsert_item()` → HTTP 500
- `catalog_card_id` se derivaba via UUID v5 en vez de usar UUID directamente → FK violation
- Ruta `/library/items/stream` capturada por `/library/items/{item_id}` → route ordering fix
- Test usaba `PUT` en vez de `PATCH` para actualizar items
- Test usaba campo `catalog_item_id` en vez de `catalog_card_id`

### 5. No hay tests E2E completos ❌

No hay tests que verifiquen un flujo completo:
```
Cliente → BFF → Ingest → NATS → Catalog → DB → NATS → Library → BFF → Cliente
```

## Recomendaciones

### ✅ COMPLETADO: Tests de Integración con NATS Real (Catalog, Library, Ingest)

**Estado:** ✅ Completado (2026-02-05)

**Catalog Service (18 tests NATS real):**
- `test_nats_real.py`: 10 tests con NATS JetStream real
- `test_nats_real_v2.py`: 8 tests con NATS JetStream real

**Library Service (8 tests NATS real):**
- `test_nats_real.py`: 8 tests con NATS JetStream real

**Ingest Service (11 tests NATS real):**
- `integration/test_nats_real.py`: 11 tests con NATS JetStream real

**Requisitos:**
- NATS corriendo en `localhost:4222`
- Streams creados: `S_EVT`, `S_CMD`, `S_SYS`, `S_DLQ`

### Prioridad 1: Tests de Integración del BFF con Servicios Reales

Crear tests en el BFF que llamen a los servicios reales:
- Ingest Service
- BFF (si aplica)

### Prioridad 2: Tests de Integración del BFF con Servicios Reales

Crear tests en el BFF que llamen a los servicios reales:

```python
# bff/tests/integration/test_catalog_integration.py
@pytest.fixture(scope="session")
def docker_services():
    # Levanta Catalog Service con docker-compose
    with Popen("docker compose up -d catalog"):
        yield

async def test_search_cards_with_real_service(docker_services):
    # Llama al Catalog Service REAL
    response = await client.get("/api/v1/catalog/cards?name=Lightning")
    assert response.status_code == 200
```

### Prioridad 2: Tests E2E Completos

Crear un flujo completo que toque todos los servicios:

```python
# tests/e2e/test_complete_flow.py
async def test_complete_card_ingestion_flow():
    # 1. Submit ingestion through BFF
    # 2. Verify Catalog Service resolves it
    # 3. Verify Library Service stores it
    # 4. Verify it's searchable through Search Service
    # 5. Verify BFF can query it
```

## Conclusión

**Estado actual (2026-02-07):**
- ✅ **EXCELENTE:** Todos los servicios tienen tests con PostgreSQL real
- ✅ **EXCELENTE:** BFF tiene 718/718 tests passing (0 skipped, 0 failed)
- ✅ **PROGRESO:** Catalog, Library e Ingest tienen tests de integración con NATS real (37 tests)
- ✅ **PROGRESO:** BFF tiene tests de integración con Library y Catalog Service reales (19 tests)
- ⚠️ **MEJORABLE:** Search y BFF no usan NATS (o no tienen tests de NATS)
- ❌ **FALTANTE:** No hay tests E2E completos

**Progreso desde análisis anterior:**
- +89 tests en BFF (de 629 a 718) - streaming tests implementados + integration tests corregidos
- Bugs críticos en Library Service corregidos (condition_enum, catalog_card_id UUID)
- Bug de route ordering en BFF corregido (/library/items/stream vs /{item_id})
- Total: 993 tests (99 Catalog + 97 Library + 43 Ingest + 36 Search + 718 BFF)
- BFF sube a 4 estrellas ⭐⭐⭐⭐

**Próximos pasos:**
1. ✅ **COMPLETADO:** Crear tests de integración con NATS real (Catalog)
2. ✅ **COMPLETADO:** Extender tests de NATS real a Library, Ingest
3. ✅ **COMPLETADO:** Crear tests de integración del BFF con servicios reales
4. ⏳ **PENDIENTE:** Crear tests E2E completos
5. ⏳ **PENDIENTE:** Habilitar tests de rate limiting del BFF con Redis real

**Documentos relacionados:**
- `/microservices/bff/docs/11_ANALISIS_TESTS.md` - Análisis detallado del BFF
- `/microservices/catalog/docs/08_NATS.md` - Integración NATS de Catalog
- `/microservices/library/docs/03_NATS.md` - Integración NATS de Library
