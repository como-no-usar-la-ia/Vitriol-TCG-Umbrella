# Guía de Estilo de Código

Esta guía define los estándares de codificación para el proyecto Multi-TCG Card Collection Management System. Basada en PEP 8, PEP 257 y las mejores prácticas observadas en el código existente.

## Tabla de Contenidos

- [Convenciones de Nomenclatura](#convenciones-de-nomenclatura)
- [Formato de Imports](#formato-de-imports)
- [Type Hints](#type-hints)
- [Docstrings](#docstrings)
- [Formato de SQL Queries](#formato-de-sql-queries)
- [Ejemplos de Código](#ejemplos-de-código)

---

## Convenciones de Nomenclatura

### Variables y Funciones

**Usar `snake_case` para nombres de variables y funciones:**

```python
# ✅ Bueno
async def get_by_id(item_id: UUID) -> CatalogItem | None:
    max_retry_count = 5
    is_active = True

# ❌ Malo
async def GetById(ItemID: UUID) -> CatalogItem | None:
    MaxRetryCount = 5
    isActive = True
```

### Clases

**Usar `PascalCase` para nombres de clases:**

```python
# ✅ Bueno
class CatalogRepository:
    class IngestAcceptedConsumer:
    class LocationCreate(BaseModel):

# ❌ Malo
class catalog_repository:
    class ingest_accepted_consumer:
```

### Constantes

**Usar `UPPER_SNAKE_CASE` para constantes globales:**

```python
# ✅ Bueno
CONSUMER_NAME = "catalog-service"
SUBJECT = "evt.ingest.accepted.v1"
STREAM = "S_EVT"
MAX_DELIVER = 5

# ❌ Malo
consumer_name = "catalog-service"
Subject = "evt.ingest.accepted.v1"
```

### Variables Privadas

**Usar `_leading_underscore` para miembros privados:**

```python
# ✅ Bueno
class CatalogRepository:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session
        self._logger = logging.getLogger(__name__)

# ❌ Malo
class CatalogRepository:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session  # Debería ser privado
```

### Atributos de Modelo

**Usar `snake_case` para columnas de base de datos y atributos de modelo:**

```python
# ✅ Bueno
class CatalogItem(Base):
    __tablename__ = "catalog_item"

    id: Mapped[UUID] = mapped_column(primary_key=True)
    canonical_name: Mapped[str] = mapped_column(String(255))
    set_code: Mapped[str] = mapped_column(String(50))
    collector_number: Mapped[str] = mapped_column(String(50))

# ❌ Malo
class CatalogItem(Base):
    __tablename__ = "catalog_item"

    ID: Mapped[UUID] = mapped_column(primary_key=True)
    CanonicalName: Mapped[str] = mapped_column(String(255))
    SetCode: Mapped[str] = mapped_column(String(50))
```

---

## Formato de Imports

### Orden de Imports

**Organizar imports en tres grupos separados por líneas en blanco:**

1. Imports de la biblioteca estándar
2. Imports de terceros
3. Imports locales (del proyecto)

```python
# ✅ Bueno
"""Repository for catalog CRUD operations."""

import logging
from uuid import UUID  # Stdlib

from sqlalchemy import delete, select  # Third-party
from sqlalchemy.ext.asyncio import AsyncSession

from catalog_service.adapters.base import CatalogCardData  # Local
from catalog_service.db.models import CatalogItem

# ❌ Malo
from sqlalchemy import select
from catalog_service.adapters.base import CatalogCardData
import logging
from uuid import UUID
from sqlalchemy.ext.asyncio import AsyncSession
from catalog_service.db.models import CatalogItem
```

### Imports Absolutos vs Relativos

**Preferir imports absolutos sobre relativos:**

```python
# ✅ Bueno - Imports absolutos
from catalog_service.db.models import CatalogItem
from catalog_service.nats.handlers import IngestAcceptedHandler

# ⚠️ Acceptable - Imports relativos solo dentro del mismo paquete
from .models import CatalogItem
from .handlers import IngestAcceptedHandler

# ❌ Evitar - Imports relativos complejos
from ..db.models import CatalogItem
from ...nats.handlers import IngestAcceptedHandler
```

### Alias de Imports

**Usar alias estándar y consistentes:**

```python
# ✅ Bueno - Alias estándar
import uuid
import asyncio
from datetime import datetime, timezone

import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

# ❌ Malo - Alias no estándar
import uuid as uid
import asyncio as aio
from datetime import datetime as dt
```

### Evitar Wildcard Imports

**Nunca usar `import *`:**

```python
# ❌ Malo
from catalog_service.models import *
from sqlalchemy import *

# ✅ Bueno
from catalog_service.models import CatalogItem, CatalogItemExternalId
from sqlalchemy import select, delete, update
```

---

## Type Hints

### Anotaciones de Tipo Obligatorias

**Todas las funciones públicas deben tener type hints:**

```python
# ✅ Bueno
async def get_by_id(
    self, item_id: UUID
) -> CatalogItem | None:
    """Get a catalog item by ID."""
    stmt = select(CatalogItem).where(CatalogItem.id == item_id)
    result = await self._session.execute(stmt)
    return result.scalar_one_or_none()

# ❌ Malo - Sin type hints
async def get_by_id(self, item_id):
    """Get a catalog item by ID."""
    stmt = select(CatalogItem).where(CatalogItem.id == item_id)
    result = await self._session.execute(stmt)
    return result.scalar_one_or_none()
```

### Tipos de Retorno

**Siempre especificar el tipo de retorno, incluso si es `None`:**

```python
# ✅ Bueno
def _create_item(
    self, card_data: CatalogCardData
) -> CatalogItem:
    """Create a new catalog item."""
    return CatalogItem(**card_data.dict())

async def stop(self) -> None:
    """Stop the consumer."""
    self._running = False

# ❌ Malo - Sin tipo de retorno
def _create_item(self, card_data: CatalogCardData):
    """Create a new catalog item."""
    return CatalogItem(**card_data.dict())
```

### Union Types

**Usar la sintaxis moderna `X | Y` en lugar de `Union[X, Y]`:**

```python
# ✅ Bueno - Python 3.10+
def get_by_external_id(
    source: str, external_id: str
) -> CatalogItem | None:
    """Get a catalog item by external ID."""
    pass

# ✅ Acceptable - Python 3.9 compatibility
from typing import Union

def get_by_external_id(
    source: str, external_id: str
) -> Union[CatalogItem, None]:
    """Get a catalog item by external ID."""
    pass
```

### Colecciones Genéricas

**Usar tipos genéricos de Python 3.9+:**

```python
# ✅ Bueno - Python 3.10+
async def search_by_name(
    self, name: str, limit: int = 10
) -> list[CatalogItem]:
    """Search catalog items by name."""
    pass

def get_stats() -> dict[str, int]:
    """Get statistics."""
    pass

# ✅ Acceptable - Python 3.9 compatibility
from typing import List, Dict

async def search_by_name(
    self, name: str, limit: int = 10
) -> List[CatalogItem]:
    """Search catalog items by name."""
    pass
```

---

## Docstrings

### Formato Google Style

**Usar el estilo Google para docstrings:**

```python
# ✅ Bueno - Google style
async def upsert_card(
    self,
    game_id: UUID,
    card_data: CatalogCardData,
) -> tuple[CatalogItem, bool]:
    """Insert or update a catalog item.

    Args:
        game_id: UUID of the game (MTG, Pokémon, etc.)
        card_data: Normalized card data from adapter

    Returns:
        Tuple of (CatalogItem, created: bool)

    Raises:
        DatabaseError: If database operation fails
    """
    pass

# ❌ Malo - Sin docstring o formato incorrecto
async def upsert_card(self, game_id, card_data):
    # Insert or update a catalog item
    pass
```

### Docstrings para Clases

**Documentar el propósito de la clase:**

```python
# ✅ Bueno
class CatalogRepository:
    """Repository for catalog item operations.

    Provides methods for CRUD operations on catalog items,
    including search by name, external ID, and set/collector number.
    """

    def __init__(self, session: AsyncSession) -> None:
        """Initialize repository with database session.

        Args:
            session: Async SQLAlchemy session
        """
        self._session = session

# ❌ Malo - Sin docstring
class CatalogRepository:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session
```

### Docstrings para Funciones Privadas

**Incluso las funciones privadas deben tener docstrings:**

```python
# ✅ Bueno
async def _update_item(
    self, item: CatalogItem, card_data: CatalogCardData
) -> None:
    """Update an existing catalog item with new data.

    Args:
        item: Existing catalog item to update
        card_data: New card data to apply
    """
    item.canonical_name = card_data.name
    item.set_code = card_data.set_code

# ❌ Malo - Sin docstring
async def _update_item(self, item, card_data):
    item.canonical_name = card_data.name
    item.set_code = card_data.set_code
```

---

## Formato de SQL Queries

### Usar SQLAlchemy Core

**Preferir SQLAlchemy Core sobre SQL raw:**

```python
# ✅ Bueno - SQLAlchemy Core
stmt = (
    select(CatalogItem)
    .where(CatalogItem.game_id == game_id)
    .where(CatalogItem.canonical_name.op("%>")(name))
    .order_by(CatalogItem.canonical_name.op("<->>")(name))
    .limit(limit)
)
result = await self._session.execute(stmt)

# ⚠️ Acceptable - SQL raw solo cuando sea necesario
# Solo para operaciones complejas que no se pueden expresar con SQLAlchemy
sql = text("""
    SELECT ci.*, COUNT(ciei.id) as external_id_count
    FROM catalog_item ci
    LEFT JOIN catalog_item_external_id ciei ON ci.id = ciei.item_id
    WHERE ci.game_id = :game_id
    GROUP BY ci.id
    HAVING COUNT(ciei.id) > 1
""")
result = await self._session.execute(sql, {"game_id": game_id})
```

### Formato Multi-Línea

**Formatear queries complejas en múltiples líneas:**

```python
# ✅ Bueno - Formato claro y legible
stmt = (
    select(CatalogItem)
    .join(CatalogItemExternalId)
    .where(
        CatalogItemExternalId.source == source,
        CatalogItemExternalId.external_id == external_id,
    )
)

# ❌ Malo - Todo en una línea
stmt = select(CatalogItem).join(CatalogItemExternalId).where(CatalogItemExternalId.source == source, CatalogItemExternalId.external_id == external_id)
```

### Named Parameters

**Usar parámetros nombrados para prevenir SQL injection:**

```python
# ✅ Bueno - Parámetros nombrados
result = await self._session.execute(
    text("SELECT * FROM catalog_item WHERE set_code = :set_code"),
    {"set_code": set_code}
)

# ❌ Malo - Interpolación de strings (SQL injection risk)
result = await self._session.execute(
    text(f"SELECT * FROM catalog_item WHERE set_code = '{set_code}'")
)
```

### FOR UPDATE SKIP LOCKED

**Usar `FOR UPDATE SKIP LOCKED` para procesamiento concurrente:**

```python
# ✅ Bueno - Procesamiento concurrente seguro
stmt = (
    select(OutboxEvent)
    .where(OutboxEvent.status == OutboxStatus.PENDING)
    .order_by(OutboxEvent.created_at)
    .limit(limit)
    .with_for_update(skip_locked=True)
)
result = await self._session.execute(stmt)

# ❌ Malo - Sin SKIP LOCKED (puede causar deadlocks)
stmt = (
    select(OutboxEvent)
    .where(OutboxEvent.status == OutboxStatus.PENDING)
    .order_by(OutboxEvent.created_at)
    .limit(limit)
)
```

---

## Ejemplos de Código

### Patrón Repository

```python
"""Repository for catalog CRUD operations."""

import logging
from uuid import UUID

from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession

from catalog_service.db.models import CatalogItem

logger = logging.getLogger(__name__)


class CatalogRepository:
    """Repository for catalog item operations."""

    def __init__(self, session: AsyncSession) -> None:
        """Initialize repository with database session.

        Args:
            session: Async SQLAlchemy session
        """
        self._session = session

    async def get_by_id(self, item_id: UUID) -> CatalogItem | None:
        """Get a catalog item by ID.

        Args:
            item_id: UUID of the catalog item

        Returns:
            CatalogItem if found, None otherwise
        """
        stmt = select(CatalogItem).where(CatalogItem.id == item_id)
        result = await self._session.execute(stmt)
        return result.scalar_one_or_none()

    async def create(self, item_data: dict) -> CatalogItem:
        """Create a new catalog item.

        Args:
            item_data: Dictionary with item data

        Returns:
            Created CatalogItem instance
        """
        item = CatalogItem(**item_data)
        self._session.add(item)
        await self._session.flush()
        return item
```

### Patrón Pydantic Schema

```python
"""Pydantic schemas for API requests/responses."""

import uuid
from enum import StrEnum

from pydantic import BaseModel, ConfigDict, Field


class LocationType(StrEnum):
    """Tipos de ubicación física."""

    BINDER = "binder"
    BOX = "box"
    SLEEVE = "sleeve"


class LocationCreate(BaseModel):
    """Request to create a location."""

    name: str = Field(..., min_length=1, max_length=255, description="Location name")
    description: str | None = Field(None, description="Optional description")
    location_type: LocationType | None = Field(
        None, description="Type of location (binder, box, etc.)"
    )


class LocationResponse(BaseModel):
    """Location response."""

    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    library_id: uuid.UUID
    name: str
    description: str | None
    location_type: str | None
    created_at: str
    updated_at: str
```

### Patrón NATS Consumer

```python
"""NATS JetStream consumer for events."""

import asyncio
import logging

from nats.js import JetStreamContext
from nats.js.api import ConsumerConfig, AckPolicy, DeliverPolicy

logger = logging.getLogger(__name__)

CONSUMER_NAME = "catalog-service"
SUBJECT = "evt.ingest.accepted.v1"
STREAM = "S_EVT"


class IngestAcceptedConsumer:
    """JetStream consumer for ingest accepted events."""

    def __init__(
        self,
        js: JetStreamContext,
        handler: "IngestAcceptedHandler",
        consumer_name: str = CONSUMER_NAME,
    ) -> None:
        """Initialize consumer.

        Args:
            js: JetStream context
            handler: Event handler
            consumer_name: Consumer name for durable subscription
        """
        self._js = js
        self._handler = handler
        self._consumer_name = consumer_name
        self._subscription = None
        self._running = False

    async def start(self) -> None:
        """Start the consumer.

        Creates/updates durable consumer and begins fetching messages.
        """
        config = ConsumerConfig(
            durable_name=self._consumer_name,
            filter_subject=SUBJECT,
            ack_policy=AckPolicy.EXPLICIT,
            max_deliver=5,
            ack_wait=30,
            deliver_policy=DeliverPolicy.ALL,
        )

        self._subscription = await self._js.pull_subscribe(
            subject=SUBJECT,
            durable=self._consumer_name,
            stream=STREAM,
            config=config,
        )

        self._running = True
        logger.info(f"Consumer started for {SUBJECT}")

        while self._running:
            try:
                messages = await self._subscription.fetch(batch=10, timeout=5)
                if not self._running:
                    break
                for msg in messages:
                    if not self._running:
                        break
                    await self._process_message(msg)
                if not messages:
                    await asyncio.sleep(0.05)
            except asyncio.TimeoutError:
                if not self._running:
                    break
                await asyncio.sleep(0.1)
            except Exception as e:
                logger.exception(f"Error fetching messages: {e}")
                if not self._running:
                    break
                await asyncio.sleep(1)

    async def stop(self) -> None:
        """Stop the consumer."""
        self._running = False
        if self._subscription:
            try:
                await self._subscription.unsubscribe()
            except Exception as e:
                logger.warning(f"Error unsubscribing: {e}")

    async def _process_message(self, msg) -> None:
        """Process a single message.

        Args:
            msg: NATS message
        """
        try:
            await self._handler.handle(msg.data)
            await msg.ack()
        except Exception as e:
            logger.exception(f"Error processing message: {e}")
            await msg.nak()
```

---

## Reglas Adicionales

### Longitud de Línea

- **Máximo 100 caracteres** por línea (no 79 como PEP 8 original)
- Aceptar hasta **120 caracteres** cuando mejore la legibilidad

### Espacios en Blanco

- **2 espacios** para indentación (no tabs)
- **2 líneas en blanco** entre funciones de nivel superior
- **1 línea en blanco** entre métodos de una clase

### Logging

**Usar `__name__` para el logger:**

```python
# ✅ Bueno
logger = logging.getLogger(__name__)

logger.info("Processing item %s", item_id)
logger.error("Failed to process item: %s", error)

# ❌ Malo
logger = logging.getLogger("catalog-service")  # Hard-coded
print(f"Processing item {item_id}")  # No logging
```

### Manejo de Errores

**Siempre capturar excepciones específicas:**

```python
# ✅ Bueno
try:
    result = await self._session.execute(stmt)
except SQLAlchemyError as e:
    logger.error("Database error: %s", e)
    raise

# ❌ Malo - Excepción demasiado amplia
try:
    result = await self._session.execute(stmt)
except Exception as e:
    logger.error("Error: %s", e)
    pass  # Silencia el error
```

### Validación de Entrada

**Validar parámetros en el inicio de la función:**

```python
# ✅ Bueno
async def create_item(self, name: str, quantity: int) -> CatalogItem:
    """Create a new library item.

    Args:
        name: Card name
        quantity: Quantity (must be positive)

    Returns:
        Created item

    Raises:
        ValueError: If quantity is not positive
    """
    if quantity <= 0:
        raise ValueError("Quantity must be positive")
    if not name or not name.strip():
        raise ValueError("Name cannot be empty")

    # ... rest of implementation

# ❌ Malo - Sin validación
async def create_item(self, name: str, quantity: int) -> CatalogItem:
    """Create a new library item."""
    # Assume parameters are valid (dangerous)
    return CatalogItem(name=name, quantity=quantity)
```

---

## Herramientas de Formato

### Configuración de Black

```toml
[tool.black]
line-length = 100
target-version = ['py311']
include = '\.pyi?$'
extend-exclude = '''
/(
  # directories
  \.eggs
  | \.git
  | \.hg
  | \.mypy_cache
  | \.tox
  | \.venv
  | build
  | dist
)/
'''
```

### Configuración de Ruff

```toml
[tool.ruff]
line-length = 100
target-version = "py311"

[tool.ruff.lint]
select = [
    "E",   # pycodestyle errors
    "W",   # pycodestyle warnings
    "F",   # pyflakes
    "I",   # isort
    "B",   # flake8-bugbear
    "C4",  # flake8-comprehensions
    "UP",  # pyupgrade
    "ARG", # flake8-unused-arguments
    "SIM", # flake8-simplify
]
ignore = [
    "E501",  # line too long (handled by black)
    "B008",  # do not perform function calls in argument defaults
    "W191",  # indentation contains tabs
]

[tool.ruff.lint.isort]
known-first-party = ["catalog_service", "library_service"]
```

### Comandos de Formato

```bash
# Formatear código
black microservices/
ruff check microservices/ --fix

# Verificar sin modificar
black --check microservices/
ruff check microservices/
```

---

## Referencias

- [PEP 8 - Style Guide for Python Code](https://peps.python.org/pep-0008/)
- [PEP 257 - Docstring Conventions](https://peps.python.org/pep-0257/)
- [PEP 484 - Type Hints](https://peps.python.org/pep-0484/)
- [Google Python Style Guide](https://google.github.io/styleguide/pyguide.html)
- [SQLAlchemy 2.0 Documentation](https://docs.sqlalchemy.org/en/20/)
- [FastAPI Documentation](https://fastapi.tiangolo.com/)
