# Rule Engine Service - Especificación Técnica

**Estado:** 🔄 En desarrollo | **Fecha:** 2026-03-02 | **Prioridad:** Stage 4

## 1. Resumen

Microservicio independiente para gestionar reglas de formatos de juego, listas de cartas prohibidas/restringidas, y validación de mazos. Diseñado para ser extensible a múltiples TCGs (MTG, Pokémon, Yu-Gi-Oh!, Lairen).

**Justificación como microservicio separado:**
- Las reglas cambian frecuentemente (bans trimestrales en MTG)
- Independencia de deployment (actualizar reglas sin redeploy otros servicios)
- Escalabilidad multi-TCG (cada juego tiene sus propias reglas)
- Reutilización por múltiples servicios (BFF, Library, Vector)

## 2. Arquitectura

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           Rule Engine Service                                │
│                              (Port: 8007)                                    │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  ┌──────────────┐   ┌──────────────┐   ┌──────────────┐   ┌──────────────┐ │
│  │   REST API   │   │  Rule Engine │   │    Cache     │   │   Scheduler  │ │
│  │              │   │              │   │   (Redis)    │   │  (Sync Job)  │ │
│  │ /rules/*     │──▶│ Validator    │◀──│              │◀──│              │ │
│  │ /formats/*   │   │ Provider     │   │              │   │              │ │
│  │ /bans/*      │   │              │   │              │   │              │ │
│  └──────────────┘   └──────────────┘   └──────────────┘   └──────────────┘ │
│         │                  │                   │                   │        │
│         ▼                  ▼                   ▼                   ▼        │
│  ┌──────────────────────────────────────────────────────────────────────┐  │
│  │                         PostgreSQL                                    │  │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌────────────┐  │  │
│  │  │ game_format │  │ format_rule │  │ banned_card │  │ deck_limit │  │  │
│  │  └─────────────┘  └─────────────┘  └─────────────┘  └────────────┘  │  │
│  └──────────────────────────────────────────────────────────────────────┘  │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
         │
         │ NATS Events
         ▼
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│   BFF Service   │     │ Library Service │     │ Vector Service  │
│                 │     │                 │     │                 │
│ Query Parser    │     │ Deck Validator  │     │ legal_in filter │
│ (format detect) │     │ (call /validate)│     │ (from bans)     │
└─────────────────┘     └─────────────────┘     └─────────────────┘
```

## 3. Modelo de Datos

### 3.1 Tablas

```sql
-- Juegos soportados (referencia)
CREATE TABLE rule_game (
    id UUID PRIMARY KEY,
    code VARCHAR(20) UNIQUE NOT NULL,  -- 'mtg', 'pokemon', 'yugioh', 'lairen'
    name VARCHAR(100) NOT NULL,
    active BOOLEAN DEFAULT true
);

-- Formatos de juego
CREATE TABLE rule_format (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    game_id UUID NOT NULL REFERENCES rule_game(id),
    code VARCHAR(50) NOT NULL,           -- 'standard', 'modern', 'commander'
    name VARCHAR(100) NOT NULL,          -- 'Standard', 'Modern', 'Commander'
    description TEXT,
    min_cards INTEGER NOT NULL,          -- 60 para constructed, 100 para commander
    max_cards INTEGER,                   -- null = sin límite
    max_copies INTEGER DEFAULT 4,        -- copias máximas por carta
    is_singleton BOOLEAN DEFAULT false,  -- true para commander
    is_active BOOLEAN DEFAULT true,
    legal_sets JSONB DEFAULT '[]',       -- ["ONE", "BRO", ...] o null = all
    banned_date_cutoff DATE,             -- solo cartas antes de esta fecha
    UNIQUE(game_id, code)
);

-- Reglas específicas por formato
CREATE TABLE rule_format_constraint (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    format_id UUID NOT NULL REFERENCES rule_format(id) ON DELETE CASCADE,
    constraint_type VARCHAR(50) NOT NULL, -- 'color_identity', 'commander_required', 'sideboard_size'
    constraint_value JSONB NOT NULL,      -- configuración específica
    created_at TIMESTAMP DEFAULT NOW()
);

-- Cartas prohibidas por formato
CREATE TABLE rule_banned_card (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    format_id UUID NOT NULL REFERENCES rule_format(id) ON DELETE CASCADE,
    canonical_name VARCHAR(300) NOT NULL, -- nombre canónico de la carta
    ban_type VARCHAR(20) DEFAULT 'banned', -- 'banned', 'restricted', 'suspended'
    reason TEXT,
    announced_date DATE NOT NULL,
    effective_date DATE,
    UNIQUE(format_id, canonical_name)
);

-- Límites especiales por carta (ej: "Seven Dwarves" = 7 copias)
CREATE TABLE rule_card_limit (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    format_id UUID NOT NULL REFERENCES rule_format(id) ON DELETE CASCADE,
    canonical_name VARCHAR(300) NOT NULL,
    max_copies INTEGER NOT NULL,
    reason TEXT,
    UNIQUE(format_id, canonical_name)
);

-- Índices
CREATE INDEX idx_banned_card_format ON rule_banned_card(format_id);
CREATE INDEX idx_banned_card_name ON rule_banned_card(canonical_name);
CREATE INDEX idx_card_limit_format ON rule_card_limit(format_id);
CREATE INDEX idx_card_limit_name ON rule_card_limit(canonical_name);
CREATE INDEX idx_format_game ON rule_format(game_id);
```

### 3.2 Datos Iniciales (MTG)

```sql
-- Juegos
INSERT INTO rule_game (id, code, name) VALUES
    (gen_random_uuid(), 'mtg', 'Magic: The Gathering'),
    (gen_random_uuid(), 'lairen', 'Lairen TCG');

-- Formatos MTG
INSERT INTO rule_format (game_id, code, name, min_cards, max_cards, max_copies, is_singleton)
SELECT id, 'standard', 'Standard', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'modern', 'Modern', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'legacy', 'Legacy', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'vintage', 'Vintage', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'commander', 'Commander', 100, 100, 1, true FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'pioneer', 'Pioneer', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg'
UNION ALL
SELECT id, 'pauper', 'Pauper', 60, NULL, 4, false FROM rule_game WHERE code = 'mtg';

-- Constraint: Commander requiere color identity
INSERT INTO rule_format_constraint (format_id, constraint_type, constraint_value)
SELECT id, 'color_identity', '{"enabled": true}' FROM rule_format WHERE code = 'commander';

-- Constraint: Commander requiere commander
INSERT INTO rule_format_constraint (format_id, constraint_type, constraint_value)
SELECT id, 'commander_required', '{"enabled": true}' FROM rule_format WHERE code = 'commander';
```

## 4. API REST

### 4.1 Endpoints

| Método | Path | Descripción |
|--------|------|-------------|
| GET | `/rules/{game}/formats` | Lista formatos de un juego |
| GET | `/rules/{game}/formats/{format}` | Detalle de un formato |
| GET | `/rules/{game}/banned/{format}` | Lista de cartas prohibidas |
| POST | `/rules/{game}/validate-deck` | Valida un mazo completo |
| GET | `/rules/{game}/legality/{card_name}` | Legalidad de una carta en todos los formatos |
| POST | `/rules/admin/banned` | (Admin) Agregar carta prohibida |
| DELETE | `/rules/admin/banned/{id}` | (Admin) Remover carta prohibida |
| POST | `/rules/admin/sync/{game}` | (Admin) Sincronizar desde fuente externa |

### 4.2 Schemas

```python
# Request/Response Models

class FormatInfo(BaseModel):
    code: str
    name: str
    description: str | None
    min_cards: int
    max_cards: int | None
    max_copies: int
    is_singleton: bool
    banned_count: int

class FormatListResponse(BaseModel):
    game: str
    formats: list[FormatInfo]

class BannedCard(BaseModel):
    canonical_name: str
    ban_type: str  # 'banned', 'restricted', 'suspended'
    reason: str | None
    announced_date: date
    effective_date: date | None

class BannedListResponse(BaseModel):
    format: str
    game: str
    banned: list[BannedCard]
    last_updated: datetime

class DeckCard(BaseModel):
    canonical_name: str
    quantity: int
    is_commander: bool = False
    is_sideboard: bool = False

class DeckValidationRequest(BaseModel):
    format_code: str
    cards: list[DeckCard]
    commander_name: str | None = None  # Para commander

class ValidationError(BaseModel):
    code: str           # 'BANNED_CARD', 'TOO_MANY_COPIES', 'ILLEGAL_SET', etc.
    card_name: str
    message: str
    severity: str       # 'error', 'warning'

class DeckValidationResponse(BaseModel):
    valid: bool
    format: str
    errors: list[ValidationError]
    warnings: list[ValidationError]
    stats: dict         # {total_cards: 60, unique_cards: 45, ...}

class CardLegality(BaseModel):
    format_code: str
    status: str         # 'legal', 'banned', 'restricted', 'not_legal'
    ban_reason: str | None

class CardLegalityResponse(BaseModel):
    card_name: str
    game: str
    legalities: list[CardLegality]
```

### 4.3 Ejemplos

**GET /rules/mtg/formats**
```json
{
  "game": "mtg",
  "formats": [
    {
      "code": "standard",
      "name": "Standard",
      "description": "Cartas de los últimos 2 años",
      "min_cards": 60,
      "max_cards": null,
      "max_copies": 4,
      "is_singleton": false,
      "banned_count": 12
    },
    {
      "code": "commander",
      "name": "Commander",
      "description": "Formato multiplayer 100 cartas singleton",
      "min_cards": 100,
      "max_cards": 100,
      "max_copies": 1,
      "is_singleton": true,
      "banned_count": 58
    }
  ]
}
```

**GET /rules/mtg/banned/standard**
```json
{
  "format": "standard",
  "game": "mtg",
  "banned": [
    {
      "canonical_name": "The One Ring",
      "ban_type": "banned",
      "reason": "Too dominant in midrange decks",
      "announced_date": "2024-06-24",
      "effective_date": "2024-07-08"
    }
  ],
  "last_updated": "2026-03-01T00:00:00Z"
}
```

**POST /rules/mtg/validate-deck**
```json
// Request
{
  "format_code": "standard",
  "cards": [
    {"canonical_name": "Lightning Bolt", "quantity": 4},
    {"canonical_name": "The One Ring", "quantity": 1},
    {"canonical_name": "Mountain", "quantity": 20}
  ]
}

// Response
{
  "valid": false,
  "format": "standard",
  "errors": [
    {
      "code": "BANNED_CARD",
      "card_name": "The One Ring",
      "message": "The One Ring is banned in Standard",
      "severity": "error"
    }
  ],
  "warnings": [],
  "stats": {
    "total_cards": 25,
    "unique_cards": 3,
    "missing_cards": 35
  }
}
```

## 5. Validación de Mazos

### 5.1 Reglas por Defecto (MTG)

```python
class MTGRuleValidator:
    """Validador de reglas para MTG."""

    def validate(self, deck: DeckValidationRequest) -> list[ValidationError]:
        errors = []
        warnings = []

        # 1. Verificar tamaño mínimo
        total_cards = sum(c.quantity for c in deck.cards if not c.is_sideboard)
        if total_cards < format.min_cards:
            errors.append(ValidationError(
                code="DECK_TOO_SMALL",
                card_name="",
                message=f"Deck has {total_cards} cards, minimum is {format.min_cards}",
                severity="error"
            ))

        # 2. Verificar tamaño máximo (si aplica)
        if format.max_cards and total_cards > format.max_cards:
            errors.append(ValidationError(
                code="DECK_TOO_LARGE",
                card_name="",
                message=f"Deck has {total_cards} cards, maximum is {format.max_cards}",
                severity="error"
            ))

        # 3. Verificar cartas prohibidas
        banned = self._get_banned_cards(format.id)
        for card in deck.cards:
            if card.canonical_name in banned:
                errors.append(ValidationError(
                    code="BANNED_CARD",
                    card_name=card.canonical_name,
                    message=f"{card.canonical_name} is banned in {format.name}",
                    severity="error"
                ))

        # 4. Verificar copias máximas (salvo básicas)
        for card in deck.cards:
            limit = self._get_card_limit(format.id, card.canonical_name) or format.max_copies
            if card.quantity > limit and not self._is_basic_land(card.canonical_name):
                errors.append(ValidationError(
                    code="TOO_MANY_COPIES",
                    card_name=card.canonical_name,
                    message=f"{card.canonical_name}: {card.quantity} copies, maximum is {limit}",
                    severity="error"
                ))

        # 5. Verificar singleton (commander)
        if format.is_singleton:
            for card in deck.cards:
                if card.quantity > 1 and not self._is_basic_land(card.canonical_name):
                    errors.append(ValidationError(
                        code="SINGLETON_VIOLATION",
                        card_name=card.canonical_name,
                        message=f"Commander allows only 1 copy of {card.canonical_name}",
                        severity="error"
                    ))

        # 6. Verificar color identity (commander)
        if format.code == 'commander' and deck.commander_name:
            commander_identity = self._get_color_identity(deck.commander_name)
            for card in deck.cards:
                card_identity = self._get_color_identity(card.canonical_name)
                if not card_identity.issubset(commander_identity):
                    errors.append(ValidationError(
                        code="COLOR_IDENTITY_VIOLATION",
                        card_name=card.canonical_name,
                        message=f"{card.canonical_name} has colors outside commander's identity",
                        severity="error"
                    ))

        # 7. Verificar sets legales (si format tiene legal_sets)
        if format.legal_sets:
            for card in deck.cards:
                card_sets = self._get_card_sets(card.canonical_name)
                if not any(s in format.legal_sets for s in card_sets):
                    warnings.append(ValidationError(
                        code="ILLEGAL_SET",
                        card_name=card.canonical_name,
                        message=f"{card.canonical_name} is not from a legal set",
                        severity="warning"
                    ))

        return errors, warnings
```

## 6. Sincronización de Datos

### 6.1 Fuente Externa (MTG)

```python
class ScryfallBanSync:
    """Sincroniza bans desde Scryfall API."""

    SCRYFALL_BANS_URL = "https://api.scryfall.com/bans"

    async def sync_bans(self, game_id: UUID) -> dict:
        """Sincroniza lista de bans desde Scryfall."""
        response = await self.http_client.get(self.SCRYFALL_BANS_URL)
        data = response.json()

        stats = {"added": 0, "removed": 0, "unchanged": 0}

        for format_code, bans in data.items():
            format_id = await self._get_format_id(game_id, format_code)

            # Obtener bans actuales de la DB
            current_bans = await self._get_current_bans(format_id)
            new_bans = {b['name'] for b in bans}

            # Agregar nuevos
            for name in new_bans - current_bans:
                await self._add_ban(format_id, name, b['reason'])
                stats['added'] += 1

            # Remover eliminados
            for name in current_bans - new_bans:
                await self._remove_ban(format_id, name)
                stats['removed'] += 1

            stats['unchanged'] += len(current_bans & new_bans)

        return stats
```

### 6.2 Scheduler

```python
# Ejecutar sincronización cada domingo a las 00:00 UTC
# (Los B&R announcements suelen ser los lunes)

@scheduler.scheduled_job('cron', day_of_week='sun', hour=0, minute=0)
async def sync_bans_job():
    """Sincroniza bans de todos los juegos activos."""
    games = await get_active_games()
    for game in games:
        if game.code == 'mtg':
            await scryfall_sync.sync_bans(game.id)
        # Agregar más juegos según se implementen
```

## 7. Integración con Otros Servicios

### 7.1 BFF Service (Query Parser)

```python
# bff_service/services/rules_client.py

class RulesServiceClient(BaseServiceClient):
    """Client para Rule Engine Service."""

    async def get_formats(self, game_code: str) -> list[FormatInfo]:
        """Obtiene formatos de un juego."""
        return await self.get(f"/rules/{game_code}/formats")

    async def get_format_codes(self, game_code: str) -> list[str]:
        """Obtiene solo códigos de formato (para query parser)."""
        formats = await self.get_formats(game_code)
        return [f.code for f in formats]

# Uso en query_parser.py
FORMAT_PATTERNS = {}  # Se pobla dinámicamente

async def refresh_format_patterns():
    """Actualiza patrones de formato desde Rule Engine."""
    global FORMAT_PATTERNS
    client = RulesServiceClient()
    formats = await client.get_format_codes('mtg')
    FORMAT_PATTERNS = {fmt: [fmt] for fmt in formats}
```

### 7.2 Library Service (Deck Validation)

```python
# library_service/deckbuilder/validator.py

class DeckValidator:
    """Validador de mazos usando Rule Engine."""

    def __init__(self, rules_client: RulesServiceClient):
        self.rules_client = rules_client

    async def validate_deck(
        self,
        deck_id: UUID,
        format_code: str,
        tenant_id: UUID,
        user_id: UUID,
    ) -> ValidationResult:
        """Valida un mazo contra las reglas del formato."""
        # 1. Obtener cartas del mazo
        deck_cards = await self.deck_repo.get_deck_cards(deck_id)

        # 2. Construir request
        cards = [
            DeckCard(
                canonical_name=card.canonical_name,
                quantity=card.quantity,
                is_commander=card.is_commander,
            )
            for card in deck_cards
        ]

        # 3. Llamar a Rule Engine
        response = await self.rules_client.validate_deck(
            game='mtg',
            format_code=format_code,
            cards=cards,
        )

        return ValidationResult(
            valid=response['valid'],
            errors=response['errors'],
            warnings=response['warnings'],
        )
```

### 7.3 Vector Service (Filtro legal_in)

```python
# Al indexar, poblar legal_in desde Rule Engine

async def build_filters(self, card: CatalogItem) -> dict:
    filters = {...}  # Filtros existentes

    # Obtener legalidad desde cache o Rule Engine
    legalities = await self.rules_client.get_card_legalities(
        game='mtg',
        card_name=card.canonical_name,
    )

    legal_in = [
        l.format_code for l in legalities
        if l.status == 'legal'
    ]

    if legal_in:
        filters['legal_in'] = legal_in

    return filters
```

## 8. Estructura de Directorios

```
microservices/rules/
├── Dockerfile
├── pyproject.toml
├── requirements.txt
├── alembic.ini
├── alembic/
│   └── versions/
│       └── xxx_create_rules_tables.py
├── src/
│   └── rules_service/
│       ├── __init__.py
│       ├── main.py              # FastAPI app + CLI
│       ├── config.py             # Settings
│       ├── database.py           # Async SQLAlchemy
│       ├── db/
│       │   ├── models.py         # rule_format, rule_banned_card, etc.
│       │   └── repository.py     # CRUD operations
│       ├── api/
│       │   ├── routes.py         # /rules/* endpoints
│       │   ├── admin_routes.py   # /rules/admin/* endpoints
│       │   └── dependencies.py
│       ├── services/
│       │   ├── validator.py      # Deck validation logic
│       │   ├── provider.py       # Abstract RulesProvider
│       │   ├── mtg_provider.py   # MTG-specific rules
│       │   ├── lairen_provider.py
│       │   └── sync_service.py   # External data sync
│       └── nats/
│           ├── consumer.py       # Listen for catalog events
│           └── publisher.py      # Emit rule update events
└── tests/
    ├── unit/
    │   ├── test_validator.py
    │   ├── test_mtg_provider.py
    │   └── test_repository.py
    └── integration/
        └── test_api.py
```

## 9. Configuración

```python
# config.py

class Settings(BaseSettings):
    # Service
    RULES_API_PORT: int = 8007

    # Database
    DATABASE_URL: str

    # Redis (cache)
    REDIS_URL: str

    # Sync
    SCRYFALL_API_URL: str = "https://api.scryfall.com"
    SYNC_ENABLED: bool = True
    SYNC_CRON: str = "0 0 * * 0"  # Domingos 00:00 UTC

    # Cache
    CACHE_TTL_SECONDS: int = 3600  # 1 hora
```

## 10. Docker

```yaml
# docker-compose.services.yml

rules-service:
  build:
    context: ./microservices/rules
    dockerfile: Dockerfile
  ports:
    - "8007:8007"
  environment:
    DATABASE_URL: postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@postgres:5432/mtcg
    REDIS_URL: redis://:__REDACTADO_REDIS_PASSWORD__@redis:6379/3
    SYNC_ENABLED: "true"
  depends_on:
    - postgres
    - redis
  healthcheck:
    test: ["CMD", "curl", "-f", "http://localhost:8007/health"]
    interval: 30s
    timeout: 10s
    retries: 3
```

## 11. Plan de Implementación

### Fase 4.1: Core Service ✅ (2026-03-02)
- [x] Estructura de directorios (`db/models.py`, `db/repository.py`, `api/routes.py`, `api/schemas.py`)
- [x] Modelos DB: `RuleGame`, `RuleFormat`, `RuleFormatConstraint`, `RuleBannedCard`, `RuleCardLimit`
- [x] Repository CRUD (read-only: get_game_by_code, get_formats_by_game, get_banned_cards, etc.)
- [x] API endpoints: `GET /rules/{game}/formats`, `GET /rules/{game}/formats/{format}`, `GET /rules/{game}/banned/{format}`, `GET /rules/{game}/legality/{card_name}`
- [x] 70 tests unitarios (models, repository, routes, schemas)

### Fase 4.1b: Infraestructura ✅ (2026-03-02)
- [x] Migración Alembic `e1a2b3c4d5e6` — 5 tablas + indexes + unique constraints
- [x] `infra/alembic/env.py` — rules registrado en MICROSERVICES
- [x] `microservices/rules/Dockerfile` — python:3.11-slim, usuario rules:1000, puerto 8007
- [x] `infra/docker-compose.services.yml` — servicio `rules` en puerto 8007
- [x] `infra/Makefile` — rules en loops de test y test-unit

### Fase 4.5: Seed de Datos ✅ (2026-03-02)
- [x] `rules_service/services/seed_service.py` — seed idempotente con upserts
- [x] CLI: `python -m rules_service.main seed-data`
- [x] Datos insertados en DB: mtg + lairen (juegos), 7 formatos MTG, 2 constraints Commander
- [x] 19 tests unitarios de estructura de datos del seed
- [ ] Importar bans desde Scryfall (pendiente Fase 4.4)

### Fase 4.2: Validación ✅ (2026-03-02)
- [x] `MTGRuleValidator` en `rules_service/services/validator.py`
  - Tamaño mínimo/máximo del mazo
  - Cartas baneadas y restringidas
  - Límite de copias (con excepciones para tierras básicas)
  - Límites especiales (Seven Dwarves = 7)
  - Singleton (Commander)
  - Color identity (Commander)
  - Validación de commander (Legendary Creature)
  - **Constraint `guardian_required`** (Lairen Guardián) — exactamente 1 carta con supertype __REDACTADO_AUTH__
  - **Constraint `single_tribe`** (Lairen Guardián/Alianza) — todas las cartas comparten subtype
  - **Constraint `rarity_restriction`** (Lairen Escudero) — solo rarezas permitidas
- [x] `DeckCard` schema extendido con `rarity`, `subtypes`, `supertype` (opcionales, backward-compat)
- [x] Library deckbuilder envía campos nuevos desde `CatalogItem.attributes`
- [x] Endpoint `POST /rules/{game}/validate-deck`
- [x] Repository methods: `get_banned_card_names()`, `get_restricted_card_names()`, `get_card_limits_dict()`, `get_format_constraints_dict()`
- [x] 46 tests unitarios del validator (incluyendo 15 de constraints Lairen)
- [x] 6 tests del endpoint validate-deck
- [x] Total: 210 tests unitarios

### Fase 4.3: Integración BFF + Library ✅ (2026-03-02)
- [x] `bff_service/services/rules_client.py` — RulesServiceClient
- [x] `bff_service/api/routes/rules.py` — proxy endpoints `/api/v1/rules/*`
- [x] `BFF_RULES_SERVICE_URL` en docker-compose + config
- [x] Nginx routing `/rules/` → rules service
- [x] `library_service/services/rules_client.py` — cliente HTTP para Rules
- [x] `library_service/deckbuilder/validator.py` — usa Rules Service con fallback local
- [x] `LIBRARY_RULES_SERVICE_URL` en docker-compose
- [x] Tests: 30 BFF + 46 Library = 76 tests passing

### Fase 4.4: Sync + Admin ✅ (2026-03-02)
- [x] `ScryfallBanSync` — importar bans desde `api.scryfall.com/bans`
- [x] CLI: `python -m rules_service.main sync-bans [--game mtg]`
- [x] Admin endpoints: `POST /rules/admin/banned`, `DELETE /rules/admin/banned/{id}`, `POST /rules/admin/sync/{game}`
- [x] Cache Redis para listas de bans (TTL configurable)
- [x] Config: `RULES_REDIS_URL`, `RULES_CACHE_ENABLED`, `RULES_CACHE_TTL_SECONDS`
- [x] Docker: Redis URL en docker-compose.services.yml
- [ ] Scheduler APScheduler (sync dominical automático) — pendiente

## 12. Métricas y Observabilidad

```python
# Métricas Prometheus

rules_validation_requests_total = Counter(
    'rules_validation_requests_total',
    'Total deck validation requests',
    ['game', 'format', 'valid']
)

rules_validation_duration_seconds = Histogram(
    'rules_validation_duration_seconds',
    'Deck validation duration',
    ['game', 'format']
)

rules_bans_count = Gauge(
    'rules_bans_count',
    'Number of banned cards per format',
    ['game', 'format']
)

rules_sync_last_timestamp = Gauge(
    'rules_sync_last_timestamp',
    'Timestamp of last successful sync',
    ['game']
)
```

## 13. Consideraciones Multi-TCG

El diseño permite extender a otros TCGs:

| Juego | Formatos | Fuente de Datos |
|-------|----------|-----------------|
| MTG | standard, modern, commander, etc. | Scryfall API |
| Pokémon | standard, expanded | Pokemon.com |
| Yu-Gi-Oh! | tcg, ocg | YGOPRODeck API |
| Lairen | standard | Local config |

Cada juego implementa su propio `RulesProvider`:

```python
class RulesProvider(ABC):
    @abstractmethod
    async def get_formats(self) -> list[FormatInfo]: ...

    @abstractmethod
    async def validate_card(self, card: CardInfo, format_code: str) -> ValidationResult: ...

    @abstractmethod
    async def sync_bans(self) -> dict: ...
```

## 14. Dependencias

```
# requirements.txt
fastapi>=0.109.0
uvicorn>=0.27.0
sqlalchemy>=2.0.0
asyncpg>=0.29.0
pydantic>=2.5.0
pydantic-settings>=2.1.0
redis>=5.0.0
httpx>=0.26.0
apscheduler>=3.10.0
structlog>=24.1.0
prometheus-client>=0.19.0
```
