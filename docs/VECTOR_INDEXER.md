# Vector Indexer Service - Stage 2+3

**Estado:** ✅ Completado | **Última actualización:** 2026-03-06 | **Tests:** 29/29 | **Embeddings:** ~37,476

## Resumen

Microservicio para generar embeddings vectoriales del catálogo de cartas y habilitar búsqueda semántica. Permite buscar cartas por conceptos (ej: "removal spell that costs 1 mana") en lugar de solo texto exacto.

**Cambios recientes (2026-03-06) - Reindex + Correcciones:**
- **Nombres traducidos en doc_text:** `_build_mtg_document()` ahora incluye `Names: EN | ES | FR | IT | PT | DE` al inicio del documento — mejora búsqueda semántica cross-language sin depender del endpoint `/search/by-translated-name`
- **Filtros junk ampliados:** `_JUNK_LAYOUTS` += `host`, `augment` (Unstable acorn); `_JUNK_TYPE_LINES` += `Conspiracy`, `Conspiracy — Secret Mission`, `Hero`, `Dungeon` — ~74 cartas no jugables filtradas correctamente
- **Multi-game wiring corregido:** `game_registry` en `VectorIndexer.__init__` ahora es opcional (default `{}`); `index-all`, `index-card` y el consumer cargan el registry desde DB en runtime
- **Consumer activo:** `vector-consumer` carga game_registry una vez al arrancar y lo reutiliza por mensaje

**Cambios (2026-03-02) - Mejora de Búsqueda Semántica:**
- **Pre-filtrado JSONB:** API extendida con filtros `colors`, `card_type`, `min_cmc`, `max_cmc`, `set_code`, `rarity`
- **Filtrado mejorado de tokens:** `_JUNK_TYPE_LINES` y `_JUNK_LAYOUTS` extendidos (tokens, emblems, stickers, art_series, etc.)
- **Reestructuración de doc_text:** Prioriza identidad sobre mención (Type → Colors → Keywords → Mana → P/T → Oracle limpio)
- **Extracción automática de keywords:** Detecta flying, haste, trample, etc. del oracle_text
- **Limpieza de oracle_text:** Remueve nombre de carta y reminder text
- **Filtros de legalidad:** Nuevo campo `legal_in` para filtrado por formato
- **Filtros de tipo adicionales:** `is_enchantment`, `is_artifact`, `is_planeswalker`, `is_battle`

## Arquitectura

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│ Catalog Service │────▶│ Vector Indexer  │────▶│   PostgreSQL    │
│                 │     │                 │     │ catalog_embedding│
│ evt.catalog.    │     │ - E5-large local│     │ (vector 1024)   │
│ resolved.v1     │     │ - GLM API       │     │                 │
└─────────────────┘     └─────────────────┘     └────────┬────────┘
                                                         │
┌─────────────────┐     ┌─────────────────┐              │
│ Library Service │────▶│   BFF Gateway   │◀─────────────┘
│                 │     │                 │
│ catalog_item_ids│     │ /search/my-     │
│ del usuario     │     │   collection    │
└─────────────────┘     └─────────────────┘
```

**Flujo búsqueda en colección (invertido):**
1. BFF → Library: `GET /library/items/catalog-ids` → IDs del usuario
2. BFF → Vector: `POST /vector/search-collection` → búsqueda semántica solo en esos IDs
3. BFF → Library: `GET /library/items/by-canonical-names` → metadata (quantity, condition, location, deck)
4. BFF → Response: resultados combinados ordenados por similitud

## Estructura

```
microservices/vector/
├── Dockerfile
├── pyproject.toml
├── src/vector_service/
│   ├── __init__.py
│   ├── main.py              # CLI + FastAPI (port 8006); index-all e index-card cargan game_registry desde DB
│   ├── config.py            # Settings (VECTOR_* env vars)
│   ├── database.py          # Async SQLAlchemy
│   ├── db/
│   │   ├── models.py        # CatalogItem, CatalogEmbedding (1024-dim), Game
│   │   └── repository.py   # Embedding CRUD + semantic_search() + semantic_search_in_collection()
│   ├── embeddings/
│   │   ├── base.py          # Abstract EmbeddingProvider
│   │   ├── bge_m3.py        # Local sentence-transformers (intfloat/multilingual-e5-large)
│   │   ├── glm.py           # GLM/Zhipu cloud API
│   │   └── factory.py       # create_embedding_provider()
│   ├── services/
│   │   └── indexer.py       # VectorIndexer: game_registry dispatch, junk filters, builders por juego
│   ├── api/
│   │   ├── routes.py        # /vector/embed, /vector/status, /vector/search, /vector/search-collection
│   │   └── dependencies.py  # DbSessionDep
│   └── nats/
│       └── consumer.py      # CatalogResolvedConsumer: carga game_registry al arrancar, indexa por evento
└── tests/
    ├── unit/
    │   ├── test_embeddings.py   # 4 tests
    │   ├── test_indexer.py      # 21 tests (TestBuildDocument, TestBuildFilters, TestIndexBatch, TestJunkFilters)
    │   └── test_repository.py   # 4 tests
    └── integration/
```

### Cambios de VectorIndexer (2026-03-06) — Reindex + multi-game wiring

**`game_registry` — dispatch por juego:**
- `VectorIndexer.__init__(game_registry: dict[UUID, str] | None = None)` — ahora opcional, default `{}`
- `build_document()` mapea `card.game_id → game_code` → builder específico del juego
- Builders disponibles: `mtg`, `lairen`, `pokemon`, `yugioh`, `generic` (fallback)
- CLI `index-all` e `index-card`: cargan el registry con `SELECT id, code FROM game` antes de crear el indexer
- `consumer.py`: carga el registry una vez en `start()`, lo reutiliza en cada mensaje `evt.catalog.resolved.v1`

**Junk filters ampliados:**
- `_JUNK_LAYOUTS` += `"host"`, `"augment"` — Unstable acorn creatures (~46 cartas silver-border)
- `_JUNK_TYPE_LINES` += `"Conspiracy"`, `"Conspiracy — Secret Mission"` — cartas solo para draft (~30)
- `_JUNK_TYPE_LINES` += `"Hero"` — promos Magic Origins no jugables (~16)
- `_JUNK_TYPE_LINES` += `"Dungeon"` — mazmorras de AFR que van a command zone (~8)

**Nombres traducidos en MTG doc_text:**
- `_build_mtg_document()` incluye sección `Names:` al inicio del documento
- Formato: `Names: Lightning Bolt | Rayo | Éclair | Fulmine | ...`
- Solo se agrega si hay al menos un `printed_name_*` disponible (ES, FR, IT, PT, DE)
- Mejora búsqueda en español/francés/etc. sin ir a `/search/by-translated-name`
- Cartas sin traducciones no incluyen la sección (sin impacto en documentos previos)

**Nuevo orden de campos en MTG doc_text:**
```
Names: Lightning Bolt | Rayo          ← NUEVO (solo si hay traducciones)
Type: Instant
Color identity: Red
Colors: Red
Keywords: ...
Mana: {R}
CMC: 1
<oracle_text limpio>
```

### Cambios de VectorIndexer (2026-02-23)

**Eliminado (simplificación de doc_text):**
- `_KEYWORD_TRANSLATIONS` dict (bilingual EN↔ES keywords mapping)
- `reindex_stale_translations()` method
- `--stale` CLI option en `index-all`
- Keywords section (keywords ya en oracle_text)
- Rarity, Set (no semántico)

**Agregado (junk filtering inicial):**
- `_JUNK_TYPE_LINES` frozenset: `{"Card", "Card // Card", "Stickers", "Emblem // Card"}`
- `MIN_DOC_LENGTH = 50` (embeddings genéricos < 50 chars)
- `_has_semantic_content()` method: rechaza junk type_lines o type_line vacío
- `build_document()` returns `str | None` (None = sin contenido semántico)
- `index_batch()` filtra None documents, retorna `skipped` count
- `index_all()` tracking de `total_skipped` para offset correcto (evita infinite loops)

**Resultados (2026-02-23):**
- Embeddings eliminados: 5,871 (1,990 basura inicial + 3,284 old-format + 103 junk type_line)
- Embeddings re-indexados: 2,998 (cartas faltantes)
- Estado: ~35,000 embeddings limpios → 37,476 tras reindex completo con traducciones

## Embedding Providers

### multilingual-e5-large (default, local)
- Modelo: `intfloat/multilingual-e5-large` via sentence-transformers
- Dimensiones: 1024
- Ejecución: CPU (sin GPU requerida)
- Cache: Volume Docker `vector-hf-cache` (~1-2GB primera descarga)
- Multilenguaje: Sí (100+ idiomas)
- **IMPORTANTE - Prefijos E5:**
  - Documentos (indexación): `"passage: "` + texto → `embed()`
  - Queries (búsqueda): `"query: "` + texto → `embed_single()`
  - Sin estos prefijos, el modelo no activa correctamente su capacidad cross-language

### GLM/Zhipu (cloud fallback)
- API: `https://open.bigmodel.cn/api/paas/v4/embeddings`
- Modelo: `embedding-3`
- Requiere: `VECTOR_GLM_API_KEY`
- Uso: Fallback cuando E5-large no es viable (ej: memoria limitada)

## Document Building

Cada carta se convierte en un documento de texto simplificado para embedding, enfocado en contenido semántico de mecánicas:

```
passage: Names: Lightning Bolt | Rayo | Éclair | Fulmine | Raio | Blitzschlag
Type: Instant
Color identity: Red
Colors: Red
Mana: {R}
CMC: 1
this card deals 3 damage to any target.
```

Ejemplo sin traducciones (carta sin `printed_name_*`):
```
passage: Type: Instant
Color identity: Red
Colors: Red
Mana: {R}
CMC: 1
this card deals 3 damage to any target.
```

**Contenido incluido (orden priorizado — MTG):**
1. `Names:` (opcional): "Names: Lightning Bolt | Rayo | Éclair" — nombres traducidos para cross-language
2. `type_line`: "Type: Creature — Elf" (identidad principal)
3. `color_identity`: "Color identity: Red" (más amplio que colors, mejor para Commander)
4. `colors`: "Colors: Red" (crítico para "cartas azules")
5. `keywords`: "Keywords: Flying, Haste" (Scryfall-provided primero, oracle fallback)
6. `mana_cost`: "Mana: {1}{R}" (relevante para coste)
7. `cmc`: "CMC: 2"
8. `power/toughness`: "P/T: 2/2" (criaturas)
9. `loyalty`: "Loyalty: 4" (planeswalkers)
10. `oracle_text` limpio: sin nombre de carta, capped a 500 chars

**Contenido excluido (mejora señal semántica):**
- Reminder text entre paréntesis (semántico, no se elimina — aporta información de reglas)
- Nombre de carta en oracle_text (reemplazado con "this card")
- Rarity, set_code (no semántico)

**Filtrado de cartas basura:**
- `_JUNK_TYPE_LINES`: tokens, emblems, stickers, dungeons, schemes, vanguards, Conspiracy, Hero, Dungeon
- `_JUNK_LAYOUTS`: token, emblem, stickers, double_faced_token, art_series, planar, scheme, vanguard, host, augment
- Rechaza documentos < 50 caracteres (embeddings demasiado genéricos)

**Filtros JSONB pre-computados:**
```json
{
  "game_id": "uuid",
  "set_code": "ONE",
  "rarity": "mythic",
  "cmc": 4.0,
  "colors": ["U", "R", "W"],
  "is_creature": true,
  "is_spell": false,
  "is_land": false,
  "is_enchantment": false,
  "is_artifact": false,
  "is_planeswalker": false,
  "is_battle": false,
  "legal_in": ["standard", "modern", "commander"]
}
```

## CLI

```bash
# Indexar todo el catálogo
docker compose exec vector vector-service index-all

# Indexar solo MTG
docker compose exec vector vector-service index-all --game mtg

# Indexar solo Lairen
docker compose exec vector vector-service index-all --game lairen

# Indexar carta individual
docker compose exec vector vector-service index-card <UUID>

# Ver estado de indexación
docker compose exec vector vector-service status

# Iniciar HTTP API (port 8006)
docker compose exec vector vector-service serve
```

## API Endpoints

| Método | Path | Descripción |
|--------|------|-------------|
| POST | `/vector/embed` | Generar embeddings para texto (query-time) |
| GET | `/vector/status` | Estado de indexación (total, coverage) |
| POST | `/vector/search` | Búsqueda semántica con pre-filtrado |
| POST | `/vector/search-collection` | Búsqueda semántica restringida a catalog_item_ids |
| GET | `/health` | Health check |

### POST /vector/search (con filtros)

**Request:**
```json
{
  "query": "red creatures with haste",
  "limit": 20,
  "game_id": "uuid",
  "min_similarity": 0.5,
  "colors": ["R"],
  "color_mode": "include",
  "card_type": "creature",
  "min_cmc": 0,
  "max_cmc": 3,
  "set_code": null,
  "rarity": null
}
```

**Filtros soportados:**
| Parámetro | Tipo | Descripción |
|-----------|------|-------------|
| `colors` | `list[str]` | Colores: W, U, B, R, G, C |
| `color_mode` | `str` | `exact`, `include`, `any` |
| `card_type` | `str` | `creature`, `instant`, `sorcery`, `land` |
| `min_cmc` | `float` | CMC mínimo |
| `max_cmc` | `float` | CMC máximo |
| `set_code` | `str` | Código del set |
| `rarity` | `str` | Rareza |

**BFF endpoints (expuestos al cliente):**
| Método | Path | Descripción |
|--------|------|-------------|
| POST | `/search/hybrid` | Búsqueda híbrida (full-text + semántica) |
| GET | `/search/hybrid` | Búsqueda híbrida via GET |
| GET | `/search/semantic` | Búsqueda semántica global |
| GET | `/search/my-collection` | Búsqueda semántica en colección del usuario |

### POST /vector/search-collection
Request:
```json
{
  "query": "una carta con sinergia para haste",
  "catalog_item_ids": ["uuid1", "uuid2", "..."],
  "limit": 20,
  "game_id": null
}
```

## Configuración (env vars)

| Variable | Default | Descripción |
|----------|---------|-------------|
| `VECTOR_API_PORT` | `8006` | Puerto HTTP |
| `VECTOR_EMBEDDING_PROVIDER` | `bge-m3` | Provider: `bge-m3` o `glm` |
| `VECTOR_EMBEDDING_DIMENSIONS` | `1024` | Dimensiones del vector |
| `VECTOR_EMBEDDING_MODEL_NAME` | `intfloat/multilingual-e5-large` | Modelo HuggingFace (multilingual) |
| `VECTOR_INDEX_BATCH_SIZE` | `100` | Batch size para embedding |
| `VECTOR_INDEX_DB_BATCH_SIZE` | `500` | Batch size para DB upsert |
| `VECTOR_GLM_API_KEY` | (vacío) | API key para GLM (fallback) |
| `HF_HOME` | `/app/.cache/huggingface` | Cache de modelos |
| `HF_HUB_OFFLINE` | (vacío) | Usar caché offline (recomendado: `1`) |

## Migración DB

**Migración 26** (`infra/postgres/init/26_vector_dimension_1024.sql`):
- Cambia `catalog_embedding.embedding` de `vector(1536)` a `vector(1024)`
- Recrea índice HNSW con parámetros `m=16, ef_construction=64`
- **Estado:** ✅ Aplicada

## Tests

```bash
cd microservices/vector && source .venv/bin/activate && pytest tests/ -v
# 29/29 passing
```

**Test coverage:**
- `TestBuildDocument` (8 tests): básico, creature P/T, colorless, keywords, vanilla lands, junk cards, oracle text filtering, __REDACTADO_INTERNAL_API_SECRET__ doc_text
- `TestBuildFilters` (3 tests): basic filters, creature/spell/land type detection
- `TestIndexBatch` (5 tests): empty batch, provider calls, correct data building, skipped cards
- `TestJunkFilters` (5 tests): Conspiracy, host layout, Dungeon, traducciones presentes, traducciones ausentes
- `TestEmbeddings` (4 tests): provider initialization
- `TestRepository` (4 tests): embedding CRUD

## Fases de Implementación

### Fase 1: MVP ✅ Completa (2026-02-15)
- [x] Estructura de directorios
- [x] Config + embeddings (E5-large + GLM)
- [x] Indexer service (build_document, build_filters, index_batch, index_all)
- [x] Repository (embedding CRUD + semantic search)
- [x] CLI (serve, index-all, index-card, status)
- [x] API (embed, status, search, health)
- [x] Dockerfile + docker-compose
- [x] Migración DB 26 (dimensiones 1536→1024)
- [x] Tests unitarios (20/20)

### Fase 2: Indexación + BFF Integration ✅ Completa (2026-02-23)
- [x] Aplicar migración 26 a `mtcg`
- [x] Indexar catálogo: MTG 36,245 unique names + Lairen 920
- [x] Re-indexar con E5 prefixes (2026-02-17): 37,165 embeddings → TRUNCATE + index-all con `"passage: "`
- [x] E5 prefixes en provider (`"passage: "` / `"query: "`)
- [x] `POST /vector/search-collection` (búsqueda restringida a IDs)
- [x] BFF: `GET /library/items/catalog-ids` + flujo invertido en `/search/my-collection`
- [x] BFF: VectorServiceClient.semantic_search() + semantic_search_in_collection()
- [x] BFF: `GET /search/semantic` — endpoint global
- [x] Frontend: página `/search` con UI completa (ScopeSelector, GameFilter, SimilarityBadge, result cards)
- [x] **✅ BÚSQUEDA SEMÁNTICA FUNCIONA** — Optimización de doc_text (2026-02-23):
  - Simplificación: solo type_line, mana_cost, oracle_text, colors, P/T
  - Filtrado de junk cards: rechaza ads, decklists, blank cards, checklists, bios, tokens
  - MIN_DOC_LENGTH = 50: elimina embeddings genéricos
  - Limpieza de DB: 5,871 embeddings deletados (old format + junk), 2,998 re-indexados
  - Resultados: English queries excelentes (Anger, Fervor top 5 para "haste synergy")
  - Limitación known: Spanish queries → preferencia Lairen (language affinity de E5). Usar `game_id` filtering en UI.
- [x] NATS consumer para `evt.catalog.resolved.v1` (`nats/consumer.py`, carga game_registry al arrancar)
- [ ] Emitir eventos `evt.vector.indexed.v1` (pendiente)
- [ ] Tests de integración E2E (pendiente)

### Fase 3: Mejoras (2026-03-06) ✅ Completada
- [x] game_registry dispatch (multi-game: MTG, Lairen, Pokémon, Yu-Gi-Oh!, generic)
- [x] Traducciones ES/FR/IT/PT/DE en doc_text MTG (mejora cross-language)
- [x] Junk filters ampliados (Conspiracy, Hero, Dungeon, host, augment)
- [x] Reindex completo con `--force` (37,476 embeddings)
- [ ] Tests E2E
- [ ] Deckbuilder integration
