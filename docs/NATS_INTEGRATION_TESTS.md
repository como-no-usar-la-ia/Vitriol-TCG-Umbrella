# Tests de Integración con NATS Real

**Fecha:** 2026-02-07
**Autor:** Claude Code
**Última actualización:** 2026-04-10

> **Nota:** Los nombres de archivos de tests y conteos pueden estar desactualizados. Verificar con `find microservices/*/tests -name "*nats*" -name "*.py"` antes de confiar en las rutas listadas.

## Resumen Ejecutivo

Se implementaron tests de integración que utilizan **NATS real** (no mocks) para verificar la comunicación entre microservicios a través del message broker.

| Servicio | Archivos de test NATS | Estado |
|----------|----------------------|--------|
| **Catalog** | `test_nats_consumer.py`, `test_nats_publisher.py`, `test_nats_handler.py`, `integration/test_nats_e2e.py`, `integration/test_nats_real_v2.py` | ✅ |
| **Library** | `tests/integration/test_nats_e2e.py`, `tests/integration/test_nats_real.py` | ✅ |
| **Ingest** | `tests/integration/test_nats_real.py` | ✅ |

## Infraestructura Compartida

### Paquete `mtcg-common-tests`

**Ubicación:** `packages/mtcg-common-tests/`

**Contenido:**
- `mtcg_common_tests/nats.py` - Fixtures compartidas para tests de NATS
- `__init__.py` - Exportaciones
- `pyproject.toml` - Configuración del paquete

**Fixtures compartidas:**

| Fixture | Descripción |
|---------|-------------|
| `verify_nats_running` | Verifica que NATS está disponible |
| `setup_nats_streams` | Crea streams (S_EVT, S_CMD, S_SYS, S_DLQ) |
| `nats_client` | Cliente NATS para cada test |
| `nats_js` | Contexto JetStream |
| `nats_subscription` | Crea suscripciones NATS |
| `integration_event_data` - Datos de evento de prueba |
| `integration_tenant_id` | Tenant ID único para aislamiento |
| `integration_user_id` | User ID único para aislamiento |
| `integration_batch_id` | Batch ID único |
| `publish_test_event` - Publica evento de prueba |
| `wait_for_message` - Espera mensaje en un subject |
| `get_stream_message_count` - Cuenta mensajes en un stream |
| `purge_stream` - Limpia mensajes de un stream |

## Tests de Catalog Service

**Archivo:** `microservices/catalog/tests/integration/test_nats_real.py`

### Test Suites

| Suite | Tests | Descripción |
|-------|-------|-------------|
| `TestNATSPublish` | 2 | Publicación de eventos a NATS |
| `TestOutboxRelayWithNATS` | 1 | OutboxRelay con NATS real |
| `TestConsumerWithNATS` | 1 | Consumidor de eventos con NATS real |
| `TestDLQWithNATS` | 1 | Dead Letter Queue |
| `TestEndToEndFlow` | 2 | Flujos E2E completos |
| `TestNATSConnection` | 2 | Manejo de conexiones |
| `TestDLQWithNATS` | 1 | Cola de mensajes fallidos |

**Tests destacados:**

```python
class TestEndToEndFlow:
    async def test_complete_ingestion_flow(...):
        """Test completo: Ingest event → Catalog → Resolved event."""
        # 1. Publica evt.ingest.accepted.v1
        # 2. Consumidor procesa el evento
        # 3. Verifica que evt.catalog.resolved.v1 se publicó
```

## Tests de Library Service

**Archivo:** `microservices/library/tests/integration/test_nats_real.py`

### Test Suites

| Suite | Tests | Descripción |
|-------|-------|-------------|
| `TestNATSPublish` | 2 | Publicación de eventos |
| `TestConsumerWithNATS` | 2 | Consumidor con idempotencia |
| `TestOutboxRelayWithNATS` | 1 | OutboxRelay con NATS real |
| `TestEndToEndFlow` | 2 | Flujos E2E completos |

**Tests destacados:**

```python
async def test_consumer_idempotency(...):
    """Test que el consumidor maneja idempotencia."""
    # Publica el mismo evento dos veces
    # Verifica que solo se crea UN library item
```

```python
async def test_complete_card_added_flow(...):
    """Test flujo: Catalog resolved → Library → Item added."""
    # 1. Publica evt.catalog.resolved.v1
    # 2. Consumidor de Library procesa
    # 3. Verifica que library item fue creado
    # 4. Verifica que evt.library.item_added.v1 se publicó
```

## Tests de Ingest Service

**Archivo:** `microservices/ingest/tests/integration/test_nats_real.py`

### Test Suites

| Suite | Tests | Descripción |
|-------|-------|-------------|
| `TestNATSPublish` | 3 | Publicación a diferentes streams |
| `TestOutboxRelayWithNATS` | 2 | OutboxRelay + poison messages |
| `TestConsumerWithNATS` | 1 | Consumidor de comandos |
| `TestEndToEndFlow` | 2 | Flujos E2E completos |
| `TestMessageOrdering` | 1 | Orden de mensajes |
| `TestPerformance` | 2 | Performance (throughput) |

**Tests destacados:**

```python
async def test_high_throughput_publishing(...):
    """Test publicar 100 mensajes rápidamente."""
    # Publica 100 mensajes
    # Mide throughput (msg/s)
    # Umbral mínimo: 50 msg/s
```

```python
async def test_idempotent_event_processing(...):
    """Test que eventos idempotentes se procesan una vez."""
    # Publica el mismo evento dos veces
    # Verifica que processed_event tiene 1 solo registro
```

## Requisitos para Ejecutar

### 1. NATS Corriendo

**Opción A: NATS de desarrollo (puerto 4222):**
```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose up -d nats

# Verificar NATS está corriendo
curl http://localhost:8222/healthz
```

**Opción B (recomendada): NATS aislado para tests (puerto 4223):**
```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose -f docker-compose.test.yml up -d
```
Esto levanta un NATS independiente en puerto 4223, evitando conflictos con el ambiente de dev.

### 2. Streams Creados

```bash
# Los streams se crean automáticamente con:
docker compose up nats-setup

# O manualmente:
nats stream add S_EVT --subjects "evt.>"
nats stream add S_CMD --subjects "cmd.>"
nats stream add S_SYS --subjects "sys.>"
nats stream add S_DLQ --subjects "dlq.>"
```

### 3. Dependencias de Python

```bash
# Instalar paquete compartido
pip install -e packages/mtcg-common-tests
```

## Ejecutar Tests

### Ejecutar todos los tests de integración NATS

```bash
# Catalog Service
cd microservices/catalog
pytest tests/integration/test_nats_real.py -v

# Library Service
cd microservices/library
pytest tests/integration/test_nats_real.py -v

# Ingest Service
cd microservices/ingest
pytest tests/integration/test_nats_real.py -v
```

### Ejecutar solo los tests de integración

```bash
# Usando el marker de integración
pytest tests/integration/test_nats_real.py -m integration -v
```

### Ejecutar un test específico

```bash
pytest tests/integration/test_nats_real.py::TestEndToEndFlow::test_complete_ingestion_flow -v
```

## Resultados Esperados

### Caso Exitoso

```
tests/integration/test_nats_real.py::TestNATSPublish::test_publish_event_to_nats PASSED
tests/integration/test_nats_real.py::TestConsumerWithNATS::test_consumer_processes_event_from_nats PASSED
tests/integration/test_nats_real.py::TestEndToEndFlow::test_complete_ingestion_flow PASSED
...
========================= 15 passed in 5.23s =========================
```

### Caso: NATS No Disponible

```
tests/integration/test_nats_real.py SKIPPED (NATS not available)
========================= 15 skipped in 0.05s =========================
```

## Ventajas vs Tests con Mocks

| Aspecto | Con Mocks | Con NATS Real |
|---------|-----------|----------------|
| **Detecta cambios de API** | ❌ No | ✅ Sí |
| **Detecta problemas de conexión** | ❌ No | ✅ Sí |
| **Detecta problemas de configuración** | ❌ No | ✅ Sí |
| **Prueba formato de mensajes** | ⚠️ Parcial | ✅ Completo |
| **Prueba serialización JSON** | ⚠️ Parcial | ✅ Completo |
| **Velocidad** | ✅ Rápido | ⚠️ Más lento |
| **Aislamiento** | ✅ Total | ⚠️ Requiere NATS |

## Correcciones Implementadas (2026-02-07)

### Catalog Service - 4 Tests Corregidos

Se corrigieron 4 tests que fallaban en `test_nats_real.py`:

| Test | Error Original | Solución |
|------|----------------|----------|
| `test_handler_processes_ingest_event` | `ImportError: cannot import name 'ProcessedEvent'` | Usar `ProcessedEventRepository` en lugar de modelo ORM |
| `test_complete_ingestion_flow` | No se encontraban items en `ingestion_item` | Crear función helper `create_ingestion_items_for_batch()` |
| `test_high_throughput_handler_processing` | TypeError con mock de resolución | Mock retorna `ResolvedCardInfo` (Pydantic) no dict |
| `test_publish_and_consume_event` | `TypeError: pull_subscribe() got unexpected keyword` | Usar API correcta: `pull_subscribe(subject, durable, stream)` |

### Detalle de las Correcciones

#### 1. ProcesoEventRepository vs Modelo ORM

**Problema:** Los tests intentaban importar `ProcessedEvent` como modelo SQLAlchemy:

```python
# ❌ INCORRECTO - ProcessedEvent no es un modelo ORM
from catalog_service.db.models import ProcessedEvent
```

**Solución:** Usar el repositorio que maneja la tabla con SQL directo:

```python
# ✅ CORRECTO - Usar ProcessedEventRepository
from catalog_service.db.outbox import ProcessedEventRepository

processed_repo = ProcessedEventRepository(db_session)
is_processed = await processed_repo.is_processed(event.event_id, "catalog-service")
```

#### 2. Función Helper `create_ingestion_items_for_batch()`

**Problema:** Los tests fallaban porque no existían datos en las tablas `ingestion` e `ingestion_item`.

**Solución:** Crear función que popula las tablas necesarias:

```python
async def create_ingestion_items_for_batch(
    db_session,
    batch_id: uuid.UUID,
    tenant_id: str,
    items: list[dict] | None = None,
) -> None:
    """Create ingestion items in the database for testing.

    Args:
        db_session: Database session
        batch_id: The batch UUID
        tenant_id: Tenant ID
        items: List of items to create (defaults to one Lightning Bolt item)
    """
    # 1. Create tenant if not exists
    # 2. Get/create game (MTG)
    # 3. Create ingestion record
    # 4. Create ingestion_item records
    # 5. Commit to make visible to other sessions
```

**Uso en tests:**

```python
batch_id = uuid.uuid4()
await create_ingestion_items_for_batch(
    integration_db_session,
    batch_id,
    integration_tenant_id,
)
```

#### 3. Mock de ResolutionService con Pydantic

**Problema:** El mock retornaba un dict, pero el handler esperaba `ResolvedCardInfo`:

```python
# ❌ INCORRECTO
async def mock_resolve(raw_text, game_code):
    return {
        "is_resolved": True,
        "catalog_item_id": "123",
        "card_info": {...},  # dict
    }
```

**Solución:** Retornar namedtuple con `ResolvedCardInfo` (Pydantic):

```python
# ✅ CORRECTO
from collections import namedtuple
from mtcg_events.events.catalog import ResolvedCardInfo

ResolutionResult = namedtuple(
    'ResolutionResult',
    ['is_resolved', 'catalog_item_id', 'card_info', 'reason', 'candidates']
)

async def mock_resolve(raw_text, game_code):
    return ResolutionResult(
        is_resolved=True,
        catalog_item_id=str(catalog_item_id),
        card_info=ResolvedCardInfo(
            catalog_card_id="scryfall-123",
            name=raw_text,
            set_code="lea",
            ...
        ),
        reason=None,
        candidates=None,
    )
```

#### 4. API de NATS JetStream Pull Subscription

**Problema:** Uso incorrecto de `pull_subscribe()`:

```python
# ❌ INCORRECTO - API no existe
psub = await nats_js.pull_subscribe(
    stream="S_EVT",
    consumer=consumer_name,  # ❌ parámetro no válido
)
```

**Solución:** Usar API correcta con `subject`, `durable`, `stream`:

```python
# ✅ CORRECTO
psub = await nats_js.pull_subscribe(
    subject="evt.test.consumption.v1",  # Subject a suscribirse
    durable=consumer_name,               # Nombre durable del consumidor
    stream="S_EVT",                     # Stream de JetStream
)

# Fetch mensajes
msgs = await psub.fetch(1, timeout=2)
msg = msgs[0]
await msg.ack()
```

**Nota:** Debido a que los tests corren múltiples veces y el stream contiene mensajes previos, se agregó verificación por `event_id`:

```python
# Fetch hasta encontrar nuestro mensaje (por event_id)
found = False
for _ in range(5):
    msgs = await psub.fetch(1, timeout=2)
    msg = msgs[0]
    data = json.loads(msg.data.decode())

    if data.get("event_id") == str(our_event_id):
        found = True
        await msg.ack()
        break
    else:
        await msg.ack()  # Ack y continuar

assert found, "No se encontró el mensaje publicado"
```

#### 5. Session Factory Síncrono

**Problema:** El factory era async pero debía ser síncrono:

```python
# ❌ INCORRECTO
async def get_resolution_service(session):
    return mock_resolution_service
```

**Solución:** Hacerlo síncrono:

```python
# ✅ CORRECTO
def get_resolution_service(session):
    return mock_resolution_service
```

### Resultados Antes/Después

| Métrica | Antes | Después |
|---------|-------|---------|
| Tests Catalog | 99 (4 failed) | **103 (0 failed)** ✅ |
| `test_handler_processes_ingest_event` | ❌ ImportError | ✅ Pass |
| `test_complete_ingestion_flow` | ❌ No items found | ✅ Pass |
| `test_high_throughput_handler_processing` | ❌ Mock error | ✅ Pass |
| `test_publish_and_consume_event` | ❌ NATS API error | ✅ Pass |

## Mejoras Futures

### 1. Testcontainers

En lugar de requerir NATS manual, usar [testcontainers-python](https://testcontainers-python.readthedocs.io/):

```python
@pytest_asyncio.fixture(scope="session")
async def nats_container():
    """Levanta NATS en un container Docker automáticamente."""
    from testcontainers.nats import NatSContainer

    with NatSContainer(image="nats:2.10-alpine") as __REDACTADO_NATS_USER_PASS__
        yield nats.get_connection_url()
```

### 2. Tests E2E Completos

Crear un test E2E que levante TODO el stack:

```python
@pytest.mark.e2e
async def test_complete_user_flow(docker_compose):
    """Test completo: BFF → Ingest → NATS → Catalog → NATS → Library → BFF"""
    # 1. Submit ingestion through BFF
    # 2. Wait for Catalog to resolve
    # 3. Wait for Library to store
    # 4. Query through BFF
    # 5. Verify end-to-end
```

### 3. Tests de Performance Automatizados

```python
@pytest.mark.performance
async def test_nats_performance_benchmarks():
    """Automated performance benchmarks for NATS."""
    # - Latencia de publicación
    # - Throughput máximo
    # - Memoria usada
    # - CPU usada
```

## Conclusión

**Estado actual (2026-04-10):**

| Servicio | Tests (aprox.) | Estado |
|----------|----------------|--------|
| **Catalog** | ~162 total | ✅ Passing |
| **Library** | ~184 total | ✅ Passing |
| **Ingest** | ~74 total | ✅ Passing |
| **Search** | ~115 total | ✅ Passing |
| **BFF** | ~995 total | ✅ Passing |

> Los conteos exactos cambian frecuentemente. Correr `pytest --co -q` en cada servicio para verificar.

**Lo que falta:**
- ⏳ Library Service: 4 tests NATS + 4 tests de métricas
- ⏳ Ingest Service: 1 test de validación
- ⏳ Tests con testcontainers (automatizar levantamiento de NATS)
- ⏳ Tests E2E completos (BFF → Ingest → NATS → Catalog → NATS → Library → BFF)
- ⏳ Tests de performance automatizados

**Documentos relacionados:**
- `/docs/CALIDAD_TESTS_MICROSERVICIOS.md` - Análisis general de tests
- `/microservices/bff/docs/11_ANALISIS_TESTS.md` - Análisis del BFF
- `/microservices/catalog/docs/08_NATS.md` - Integración NATS de Catalog
- `/microservices/library/docs/03_NATS.md` - Integración NATS de Library
