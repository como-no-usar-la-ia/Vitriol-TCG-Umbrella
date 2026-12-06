# Guía de Testing

Guía completa para escribir y mantener tests efectivos en el proyecto Multi-TCG Card Collection Management System.

## Tabla de Contenidos

- [Filosofía de Testing](#filosofía-de-testing)
- [Tipos de Tests](#tipos-de-tests)
- [Estructura de Tests](#estructura-de-tests)
- [Patrones a Evitar](#patrones-a-evitar)
- [Mejores Prácticas](#mejores-prácticas)
- [Mocking y AsyncMock](#mocking-y-asyncmock)
- [Tests de Integración](#tests-de-integración)
- [Coverage Goals](#coverage-goals)
- [Ejemplos de Tests](#ejemplos-de-tests)

---

## Filosofía de Testing

### Objetivos

1. **Confianza:** Los tests deben asegurar que el código funciona correctamente
2. **Velocidad:** Los tests deben ejecutarse rápidamente (< 5 segundos por suite)
3. **Mantenibilidad:** Los tests deben ser fáciles de entender y modificar
4. **Aislamiento:** Cada test debe ser independiente de los demás

### Principios

- **Un test = Una responsabilidad:** Cada test debe verificar una sola cosa
- **AAA Pattern:** Arrange, Act, Assert (Organizar, Actuar, Afirmar)
- **Tests determinísticos:** Siempre el mismo resultado para las mismas entradas
- **Tests independientes:** El orden de ejecución no debe afectar el resultado

---

## Tipos de Tests

### 1. Unit Tests

**Prueban unidades individuales de código (funciones, clases, métodos) en aislamiento.**

```python
# ✅ Bueno - Test unitario puro
def test_calculate_total_price():
    """Test price calculation."""
    item_price = 10.50
    quantity = 3
    expected = 31.50

    result = calculate_total(item_price, quantity)

    assert result == expected
```

**Características:**
- Sin dependencias externas (DB, APIs)
- Usan mocks para simular dependencias
- Ejecución muy rápida (< 0.1s por test)
- Alto aislamiento

### 2. Integration Tests

**Prueban la interacción entre múltiples componentes.**

```python
# ✅ Bueno - Test de integración con DB real
@pytest.mark.asyncio
async def test_create_item_in_db(db_session):
    """Test creating an item in the database."""
    item = LibraryItem(
        catalog_card_id="lightning-bolt",
        quantity=4,
        condition="near_mint",
    )
    db_session.add(item)
    await db_session.commit()
    await db_session.refresh(item)

    assert item.id is not None
    assert item.quantity == 4
```

**Características:**
- Usan dependencias reales (DB, NATS)
- Más lentos que unit tests
- Prueban flujos completos
- Requieren setup/teardown

### 3. End-to-End Tests

**Prueban el sistema completo desde la perspectiva del usuario.**

```python
# ✅ Bueno - Test E2E con HTTP client
@pytest.mark.asyncio
async def test_create_item_via_api(http_client: AsyncClient):
    """Test creating an item via HTTP API."""
    response = await http_client.post(
        "/library/items",
        json={
            "catalog_card_id": "lightning-bolt",
            "quantity": 4,
            "condition": "near_mint",
        },
        headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
    )

    assert response.status_code == 201
    data = response.json()
    assert data["quantity"] == 4
```

**Características:**
- Prueban el sistema completo
- Más lentos y complejos
- Mayor valor de negocio
- Requieren infraestructura completa

---

## Estructura de Tests

### Patrón AAA (Arrange, Act, Assert)

```python
# ✅ Bueno - Patrón AAA claro
@pytest.mark.asyncio
async def test_create_location_success(http_client: AsyncClient):
    """Test creating a location successfully."""
    # Arrange (Organizar)
    payload = {
        "name": "Binder 1",
        "description": "Red binder",
        "location_type": "binder",
    }
    headers = {"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"}

    # Act (Actuar)
    response = await http_client.post("/library/locations", json=payload, headers=headers)

    # Assert (Afirmar)
    assert response.status_code == 201
    data = response.json()
    assert data["name"] == "Binder 1"
    assert data["location_type"] == "binder"
    assert "id" in data
```

### Nombres de Tests Descriptivos

```python
# ✅ Bueno - Nombres descriptivos
def test_create_location_with_valid_data_succeeds():
    """Test creating a location with valid data succeeds."""
    pass

def test_create_location_with_empty_name_fails():
    """Test creating a location with empty name fails."""
    pass

def test_delete_location_with_items_returns_400():
    """Test deleting a location that has items returns 400."""
    pass

# ❌ Malo - Nombres vagos
def test_location():
    """Test location."""
    pass

def test_create():
    """Test create."""
    pass
```

### Docstrings en Tests

```python
# ✅ Bueno - Docstring explica el propósito
@pytest.mark.asyncio
async def test_list_locations_with_items(http_client: AsyncClient, db_session):
    """Test listing locations returns correct item counts.

    This test verifies that when listing locations:
    1. Each location includes its item count
    2. The item count is accurate
    3. Locations are ordered by creation date
    """
    pass

# ❌ Malo - Sin docstring o docstring inútil
@pytest.mark.asyncio
async def test_list_locations_with_items(http_client: AsyncClient, db_session):
    """Test."""
    pass
```

---

## Patrones a Evitar

### 1. Falsos Positivos por Mocks Incorrectos

**Problema:** Usar `MagicMock` en lugar de `AsyncMock` para funciones async.

```python
# ❌ Malo - MagicMock para funciones async (falso positivo)
def test_consumer_start(mock_js, mock_handler):
    """Test consumer starts correctly."""
    handler = MagicMock()
    handler.handle = MagicMock()  # ❌ No es async

    consumer = IngestAcceptedConsumer(js=mock_js, handler=handler)
    # Test pasará pero no prueba nada real

# ✅ Bueno - AsyncMock para funciones async
def test_consumer_start(mock_js, mock_handler):
    """Test consumer starts correctly."""
    handler = MagicMock()
    handler.handle = AsyncMock()  # ✅ Correcto para async

    consumer = IngestAcceptedConsumer(js=mock_js, handler=handler)
```

### 2. Loops Infinitos en Tests

**Problema:** Tests que nunca terminan debido a loops infinitos.

```python
# ❌ Malo - Loop infinito potencial
@pytest.mark.asyncio
async def test_consumer_running():
    """Test consumer keeps running."""
    consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
    await consumer.start()  # ❌ Nunca retorna
    assert consumer.is_running

# ✅ Bueno - Limitar iteraciones o usar timeout
@pytest.mark.asyncio
async def test_consumer_running():
    """Test consumer keeps running."""
    fetch_counter = {"count": 0}
    MAX_FETCH_CALLS = 50

    async def fetch_until_stopped(*args, **kwargs):
        fetch_counter["count"] += 1
        if fetch_counter["count"] < MAX_FETCH_CALLS:
            raise asyncio.TimeoutError()
        return []

    mock_subscription.fetch = AsyncMock(side_effect=fetch_until_stopped)

    consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
    task = asyncio.create_task(consumer.start())

    await asyncio.sleep(0.05)
    await consumer.stop()
    await asyncio.wait_for(task, timeout=2.0)  # ✅ Timeout protection

    assert fetch_counter["count"] > 0
```

### 3. Tests que Dependen del Orden

**Problema:** Tests que fallan si se ejecutan en diferente orden.

```python
# ❌ Malo - Estado compartido entre tests
@pytest.mark.asyncio
async def test_create_item(http_client: AsyncClient):
    """Test creating an item."""
    # Usa estado global o variables de clase
    global_item_count += 1  # ❌ Estado compartido
    response = await http_client.post("/library/items", json={...})
    assert response.status_code == 201

# ✅ Bueno - Tests independientes
@pytest.mark.asyncio
async def test_create_item(http_client: AsyncClient):
    """Test creating an item."""
    response = await http_client.post("/library/items", json={...})
    assert response.status_code == 201
    # No depende de otros tests
```

### 4. Tests con Demasiados Asserts

**Problema:** Un test que verifica demasiadas cosas.

```python
# ❌ Malo - Demasiados asserts
def test_location_complete():
    """Test location creation and retrieval."""
    # Create
    response = await http_client.post("/library/locations", json={...})
    assert response.status_code == 201

    # Get
    response = await http_client.get(f"/library/locations/{id}")
    assert response.status_code == 200
    assert data["name"] == "Binder 1"

    # Update
    response = await http_client.put(f"/library/locations/{id}", json={...})
    assert response.status_code == 200

    # Delete
    response = await http_client.delete(f"/library/locations/{id}")
    assert response.status_code == 204

    # ❌ Demasiadas responsabilidades

# ✅ Bueno - Tests separados
def test_create_location():
    """Test creating a location."""
    response = await http_client.post("/library/locations", json={...})
    assert response.status_code == 201

def test_get_location():
    """Test getting a location."""
    # Setup: Create location
    location = await create_test_location()

    # Act
    response = await http_client.get(f"/library/locations/{location.id}")

    # Assert
    assert response.status_code == 200
```

### 5. Tests Frágiles con Sleeps

**Problema:** Usar `time.sleep()` para sincronizar tests asíncronos.

```python
# ❌ Malo - Sleep arbitrario
@pytest.mark.asyncio
async def test_consumer_processes_message():
    """Test consumer processes a message."""
    consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
    await consumer.start()

    # Send message
    await publish_message("evt.ingest.accepted.v1", {...})

    await asyncio.sleep(1.0)  # ❌ Frágil y lento

    assert handler.handle.called

# ✅ Bueno - Esperar activamente o usar eventos
@pytest.mark.asyncio
async def test_consumer_processes_message():
    """Test consumer processes a message."""
    consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)

    # Send message and wait for confirmation
    await publish_and_wait("evt.ingest.accepted.v1", {...})

    assert handler.handle.called
```

---

## Mejores Prácticas

### 1. Usar Fixtures para Setup Común

```python
# ✅ Bueno - Fixtures reutilizables
@pytest.fixture
async def test_location(db_session):
    """Create a test location in the database."""
    location = LibraryLocation(
        id=uuid.uuid4(),
        library_id=TEST_LIBRARY_ID,
        name="Test Binder",
        location_type="binder",
    )
    db_session.add(location)
    await db_session.commit()
    await db_session.refresh(location)
    return location

@pytest.fixture
def http_client():
    """Create an HTTP test client."""
    return AsyncClient(app=app, base_url="http://test")

# Usar fixtures en tests
@pytest.mark.asyncio
async def test_get_location(http_client: AsyncClient, test_location: LibraryLocation):
    """Test getting a location."""
    response = await http_client.get(f"/library/locations/{test_location.id}")
    assert response.status_code == 200
```

### 2. Cleanup Fixture Autouse

```python
# ✅ Bueno - Cleanup automático entre tests
@pytest.fixture(autouse=True)
async def cleanup_test_data(db_session):
    """Clean up test data after each test."""
    yield
    # Cleanup after test
    await db_session.execute(delete(LibraryItem))
    await db_session.execute(delete(LibraryLocation))
    await db_session.commit()

@pytest.fixture(autouse=True)
def cleanup_rate_limiter_state():
    """Clean up rate limiter state between tests."""
    yield
    # Reset singleton state
    from library_service.api.rate_limit import _rate_limiters
    _rate_limiters.clear()
```

### 3. Parametrización de Tests

```python
# ✅ Bueno - Parametrización para múltiples casos
@pytest.mark.parametrize(
    "condition,expected_status",
    [
        ("near_mint", 201),
        ("lightly_played", 201),
        ("damaged", 201),
        ("invalid_condition", 422),
        ("", 422),
    ],
)
def test_create_item_with_conditions(condition, expected_status, http_client: AsyncClient):
    """Test creating items with various conditions."""
    response = await http_client.post(
        "/library/items",
        json={"catalog_card_id": "lightning-bolt", "condition": condition},
    )
    assert response.status_code == expected_status
```

### 4. Tests de Error

```python
# ✅ Bueno - Test de error claro
@pytest.mark.asyncio
async def test_create_location_with_duplicate_name_fails(http_client: AsyncClient):
    """Test creating a location with duplicate name fails."""
    # Create first location
    await http_client.post(
        "/library/locations",
        json={"name": "Binder 1"},
        headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
    )

    # Try to create duplicate
    response = await http_client.post(
        "/library/locations",
        json={"name": "Binder 1"},
        headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
    )

    assert response.status_code == 409  # Conflict
    assert "already exists" in response.json()["detail"].lower()
```

### 5. Tests de Casos Límite

```python
# ✅ Bueno - Test de casos límite
@pytest.mark.asyncio
async def test_create_item_with_zero_quantity_fails(http_client: AsyncClient):
    """Test creating an item with zero quantity fails."""
    response = await http_client.post(
        "/library/items",
        json={"catalog_card_id": "lightning-bolt", "quantity": 0},
    )
    assert response.status_code == 422

@pytest.mark.asyncio
async def test_create_item_with_negative_quantity_fails(http_client: AsyncClient):
    """Test creating an item with negative quantity fails."""
    response = await http_client.post(
        "/library/items",
        json={"catalog_card_id": "lightning-bolt", "quantity": -1},
    )
    assert response.status_code == 422
```

---

## Mocking y AsyncMock

### Cuándo Usar Mocks

**Usar mocks para:**
- Dependencias externas (APIs, servicios de terceros)
- Componentes lentos (DB, filesystem en unit tests)
- Simular errores y casos límite

**NO usar mocks para:**
- El sistema bajo test
- Lógica de negocio compleja (se convierte en test de mocks)

### Ejemplo de Mocking Correcto

```python
# ✅ Bueno - Mock de dependencia externa
@pytest.mark.asyncio
async def test_consumer_with_handler_error(mock_js):
    """Test consumer handles handler errors gracefully."""
    # Setup
    mock_handler = MagicMock()
    mock_handler.handle = AsyncMock(side_effect=Exception("Handler error"))

    mock_subscription = MagicMock()
    mock_msg = MagicMock()
    mock_msg.ack = AsyncMock()
    mock_msg.nak = AsyncMock()

    mock_subscription.fetch = AsyncMock(return_value=[mock_msg])
    mock_js.pull_subscribe = AsyncMock(return_value=mock_subscription)

    # Act
    consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
    await consumer.start()
    await consumer.stop()

    # Assert
    mock_handler.handle.assert_called_once()
    mock_msg.nak.assert_called_once()  # Message should be nacked
```

### AsyncMock para Funciones Async

```python
# ✅ Bueno - AsyncMock para funciones async
from unittest.mock import AsyncMock

@pytest.mark.asyncio
async def test_repository_calls_db():
    """Test repository makes correct DB calls."""
    mock_session = AsyncMock()
    mock_result = AsyncMock()
    mock_result.scalar_one_or_none.return_value = None
    mock_session.execute.return_value = mock_result

    repo = CatalogRepository(session=mock_session)
    result = await repo.get_by_id(uuid.uuid4())

    mock_session.execute.assert_called_once()
    assert result is None
```

---

## Tests de Integración

### Setup de Base de Datos

```python
# ✅ Bueno - Fixture de DB con cleanup
@pytest.fixture(scope="function")
async def db_session():
    """Create a test database session."""
    from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession
    from sqlalchemy.orm import sessionmaker

    # Use test database
    engine = create_async_engine("postgresql+asyncpg://mtcg:test@localhost/mtcg_test")

    async_session = sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)

    async with async_session() as session:
        yield session
        # Cleanup after test
        await session.rollback()

    await engine.dispose()
```

### Tests con NATS

```python
# ✅ Bueno - Test de integración con NATS
@pytest.mark.asyncio
async def test_nats_consumer_processes_message(nats_client, db_session):
    """Test NATS consumer processes a message."""
    # Setup: Publish test message
    event = IngestAcceptedEvent(
        tenant_id="test-tenant",
        user_id="test-user",
        payload={"card_name": "Lightning Bolt"},
    )
    await nats_client.publish("evt.ingest.accepted.v1", event.model_dump_json())

    # Wait for processing
    await asyncio.sleep(0.5)

    # Assert: Check DB was updated
    stmt = select(CatalogItem).where(CatalogItem.canonical_name == "Lightning Bolt")
    result = await db_session.execute(stmt)
    item = result.scalar_one_or_none()

    assert item is not None
    assert item.canonical_name == "Lightning Bolt"
```

### Tests de API HTTP

```python
# ✅ Bueno - Test de API HTTP completo
@pytest.mark.asyncio
async def test_create_and_retrieve_item(http_client: AsyncClient):
    """Test creating and retrieving an item via HTTP API."""
    # Create item
    create_response = await http_client.post(
        "/library/items",
        json={
            "catalog_card_id": "lightning-bolt",
            "quantity": 4,
            "condition": "near_mint",
        },
        headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
    )
    assert create_response.status_code == 201
    item_id = create_response.json()["id"]

    # Retrieve item
    get_response = await http_client.get(
        f"/library/items/{item_id}",
        headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
    )
    assert get_response.status_code == 200
    data = get_response.json()
    assert data["quantity"] == 4
    assert data["condition"] == "near_mint"
```

---

## Coverage Goals

### Objetivos de Cobertura

- **Mínimo:** 80% de cobertura de código
- **Deseable:** 90%+ de cobertura
- **Crítico:** 100% de cobertura para lógica de negocio crítica

### Qué Cubrir

**✅ Prioridad Alta:**
- Lógica de negocio crítica
- Validación de entrada
- Manejo de errores
- Casos límite (edge cases)
- Integración con DB y NATS

**⚠️ Prioridad Media:**
- Configuración y setup
- Logging y métricas
- Serialización/deserialización

**❌ Prioridad Baja (o omitir):**
- DTOs y modelos simples
- Constantes y configuración
- Código generado automáticamente

### Medir Coverage

```bash
# Ejecutar tests con coverage
pytest --cov=catalog_service --cov=library_service --cov-report=html

# Ver reporte en navegador
open htmlcov/index.html

# Coverage mínimo __REDACTADO_AUTH__ (falla si < 80%)
pytest --cov=catalog_service --cov-fail-under=80
```

### Ejemplo de .coveragerc

```ini
[run]
source = microservices/catalog/src, microservices/library/src
omit =
    */tests/*
    */test_*.py
    */__pycache__/*
    */site-packages/*
    */migrations/*

[report]
exclude_lines =
    pragma: no cover
    def __repr__
    raise NotImplementedError
    if TYPE_CHECKING:
    @abstractmethod
precision = 2

[html]
directory = htmlcov
```

---

## Ejemplos de Tests

### Test Completo de Repository

```python
"""Tests for CatalogRepository."""

import uuid
import pytest
from sqlalchemy import select

from catalog_service.db.models import CatalogItem
from catalog_service.db.repository import CatalogRepository


class TestCatalogRepository:
    """Tests for CatalogRepository."""

    @pytest.mark.asyncio
    async def test_create_item(self, db_session):
        """Test creating a catalog item."""
        # Arrange
        repo = CatalogRepository(session=db_session)
        item_data = {
            "id": uuid.uuid4(),
            "game_id": uuid.uuid4(),
            "canonical_name": "Lightning Bolt",
            "set_code": "LEA",
            "collector_number": "65",
        }

        # Act
        item = await repo.create(item_data)
        await db_session.commit()

        # Assert
        assert item.id == item_data["id"]
        assert item.canonical_name == "Lightning Bolt"

    @pytest.mark.asyncio
    async def test_get_by_id_not_found(self, db_session):
        """Test getting a non-existent item returns None."""
        # Arrange
        repo = CatalogRepository(session=db_session)
        non_existent_id = uuid.uuid4()

        # Act
        result = await repo.get_by_id(non_existent_id)

        # Assert
        assert result is None

    @pytest.mark.asyncio
    async def test_upsert_creates_new_item(self, db_session):
        """Test upsert creates a new item if it doesn't exist."""
        # Arrange
        repo = CatalogRepository(session=db_session)
        card_data = CatalogCardData(
            name="Black Lotus",
            set_code="LEA",
            collector_number="232",
            external_ids={"scryfall": "bc1f8f72-7d13-4c9b-a727-0de8dc5ccfba"},
        )
        game_id = uuid.uuid4()

        # Act
        item, created = await repo.upsert_card(game_id, card_data)
        await db_session.commit()

        # Assert
        assert created is True
        assert item.canonical_name == "Black Lotus"
        assert item.set_code == "LEA"
```

### Test Completo de API

```python
"""Tests for Library API endpoints."""

import uuid
import pytest
from httpx import AsyncClient


class TestLocationsAPI:
    """Tests for locations API endpoints."""

    @pytest.mark.asyncio
    async def test_create_location_success(self, http_client: AsyncClient):
        """Test creating a location with valid data succeeds."""
        # Arrange
        payload = {
            "name": "Binder 1",
            "description": "Red binder",
            "location_type": "binder",
        }
        headers = {"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"}

        # Act
        response = await http_client.post("/library/locations", json=payload, headers=headers)

        # Assert
        assert response.status_code == 201
        data = response.json()
        assert data["name"] == "Binder 1"
        assert data["description"] == "Red binder"
        assert data["location_type"] == "binder"
        assert "id" in data
        assert "library_id" in data

    @pytest.mark.asyncio
    async def test_create_location_invalid_type(self, http_client: AsyncClient):
        """Test creating a location with invalid type fails."""
        # Arrange
        payload = {"name": "Invalid", "location_type": "invalid_type"}
        headers = {"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"}

        # Act
        response = await http_client.post("/library/locations", json=payload, headers=headers)

        # Assert
        assert response.status_code == 422
        assert "location_type" in response.json()["detail"][0]["loc"]

    @pytest.mark.asyncio
    async def test_delete_location_with_items_fails(
        self, http_client: AsyncClient, db_session
    ):
        """Test deleting a location that has items fails."""
        # Arrange
        location_response = await http_client.post(
            "/library/locations",
            json={"name": "Binder 1"},
            headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
        )
        location_id = location_response.json()["id"]

        # Create item in location
        await http_client.post(
            "/library/items",
            json={
                "catalog_card_id": "lightning-bolt",
                "quantity": 4,
                "location_id": str(location_id),
            },
            headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
        )

        # Act
        response = await http_client.delete(
            f"/library/locations/{location_id}",
            headers={"X-Tenant-ID": "test-tenant", "X-User-ID": "test-user"},
        )

        # Assert
        assert response.status_code == 400
        assert "cannot delete" in response.json()["detail"].lower()
```

### Test Completo de NATS Consumer

```python
"""Tests for NATS consumer."""

import asyncio
import uuid
from unittest.mock import AsyncMock, MagicMock

import pytest

from catalog_service.nats.consumer import IngestAcceptedConsumer


class TestIngestAcceptedConsumer:
    """Tests for IngestAcceptedConsumer."""

    @pytest.mark.asyncio
    async def test_start_creates_consumer(self, mock_js, mock_handler):
        """Test that start() creates the NATS consumer."""
        # Arrange
        mock_subscription = MagicMock()
        fetch_counter = {"count": 0}
        MAX_FETCH_CALLS = 50

        async def fetch_until_stopped(*args, **kwargs):
            fetch_counter["count"] += 1
            if fetch_counter["count"] < MAX_FETCH_CALLS:
                raise asyncio.TimeoutError()
            return []

        mock_subscription.fetch = AsyncMock(side_effect=fetch_until_stopped)
        mock_subscription.unsubscribe = AsyncMock()
        mock_js.pull_subscribe = AsyncMock(return_value=mock_subscription)

        # Act
        consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
        start_task = asyncio.create_task(consumer.start())

        await asyncio.sleep(0.05)
        await consumer.stop()
        await asyncio.wait_for(start_task, timeout=2.0)

        # Assert
        mock_js.pull_subscribe.assert_called_once()
        assert mock_subscription.fetch.call_count > 0
        assert mock_subscription.fetch.call_count <= MAX_FETCH_CALLS + 1

    @pytest.mark.asyncio
    async def test_process_message_success(self, mock_js, mock_handler):
        """Test successful message processing."""
        # Arrange
        consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
        mock_msg = MagicMock()
        mock_msg.data = b'{"tenant_id": "test", "user_id": "test"}'
        mock_msg.ack = AsyncMock()
        mock_msg.nak = AsyncMock()

        # Act
        await consumer._process_message(mock_msg)

        # Assert
        mock_handler.handle.assert_called_once()
        mock_msg.ack.assert_called_once()
        mock_msg.nak.assert_not_called()

    @pytest.mark.asyncio
    async def test_process_message_handler_error_nacks(self, mock_js, mock_handler):
        """Test that handler errors cause message to be nacked."""
        # Arrange
        consumer = IngestAcceptedConsumer(js=mock_js, handler=mock_handler)
        mock_msg = MagicMock()
        mock_msg.data = b'{"tenant_id": "test", "user_id": "test"}'
        mock_msg.ack = AsyncMock()
        mock_msg.nak = AsyncMock()

        mock_handler.handle = AsyncMock(side_effect=Exception("Handler error"))

        # Act
        await consumer._process_message(mock_msg)

        # Assert
        mock_handler.handle.assert_called_once()
        mock_msg.ack.assert_not_called()
        mock_msg.nak.assert_called_once()
```

---

## Checklist para Code Review de Tests

Antes de aprobar un test, verificar:

- [ ] El test tiene un nombre descriptivo
- [ ] El test sigue el patrón AAA (Arrange, Act, Assert)
- [ ] El test es independiente (no depende de otros tests)
- [ ] El test es determinístico (siempre el mismo resultado)
- [ ] El test tiene asserts significativos (no solo "no exception")
- [ ] El test limpia recursos (fixtures, DB, etc.)
- [ ] Los mocks son correctos (AsyncMock para funciones async)
- [ ] El test tiene un docstring que explica su propósito
- [ ] El test cubre un caso de uso real o caso límite
- [ ] El test es rápido (< 1 segundo)

---

## Referencias

- [Pytest Documentation](https://docs.pytest.org/)
- [unittest.mock Documentation](https://docs.python.org/3/library/unittest.mock.html)
- [SQLAlchemy Testing Patterns](https://docs.sqlalchemy.org/en/20/core/pooling.html#engine-disposal)
- [FastAPI Testing](https://fastapi.tiangolo.com/tutorial/testing/)
- [Effective Testing with pytest](https://pragprog.com/titles/bopytest/effective-testing-with-pytest/)
