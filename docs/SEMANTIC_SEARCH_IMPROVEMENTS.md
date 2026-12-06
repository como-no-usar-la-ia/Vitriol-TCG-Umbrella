# Mejoras de Búsqueda Semántica - Stage 3.5

**Estado:** ✅ Completado | **Fecha:** 2026-03-02 | **Tests:** 143/143

## Resumen

Implementación de mejoras en el pipeline de búsqueda semántica e híbrida para resolver los problemas de calidad en resultados:

- **Problema raíz:** `oracle_text` dominaba el embedding → cartas que *mencionan* "blue" aparecen antes que cartas que *son* blue
- **Solución:** Query understanding + pre-filtrado + reestructuración de embeddings

## Arquitectura del Pipeline Mejorado

```
Query del Usuario: "cartas azules con vuelo standard"
           │
           ▼
┌─────────────────────────────────────────────────────────────┐
│                    BFF Query Parser                          │
│  - Extrae: colors=["U"], keywords=["flying"], format="standard"│
│  - Limpia: semantic_query="cartas vuelo"                     │
│  - Detecta: query_type="mechanic"                            │
└─────────────────────────────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────────────────────────────┐
│              Vector Service (Pre-filtered)                   │
│  - Filtra por colors @> ["U"] en JSONB                       │
│  - Filtra por legal_in @> ["standard"]                       │
│  - Embedding search solo sobre cartas que cumplen filtros    │
└─────────────────────────────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────────────────────────────┐
│              Hybrid Score Fusion (BFF)                       │
│  - full-text: 0.4 (mechanic query)                          │
│  - semantic: 0.6 (mechanic query)                           │
│  - Re-ranking boost si type match (+0.10)                   │
└─────────────────────────────────────────────────────────────┘
           │
           ▼
        Resultados ordenados por hybrid_score
```

## Componentes Implementados

### 1. Query Parser (BFF)

**Archivo:** `microservices/bff/src/bff_service/services/query_parser.py`

Extrae filtros de lenguaje natural en ES/EN:

| Query | Filtros Extraídos |
|-------|-------------------|
| `"cartas azules"` | `colors=["U"]` |
| `"red creatures with haste"` | `colors=["R"], card_type="creature", keywords=["haste"]` |
| `"cheap removal standard"` | `max_cmc=2, format="standard"` |
| `"3 drop instant"` | `max_cmc=3, card_type="instant"` |
| `"criaturas con vuelo"` | `card_type="creature", keywords=["flying"]` |

**Patrones soportados:**
- **Colores:** blanco/azul/negro/rojo/verde + plurales (ES/EN)
- **Tipos:** creature/instant/sorcery/enchantment/artifact/land (ES/EN)
- **Keywords:** flying/haste/trample/vigilance/deathtouch/lifelink/... (ES/EN)
- **Formatos:** standard/modern/commander/legacy/vintage/pioneer/pauper (ES/EN)
- **CMC:** cheap/barato/expensive/caro/N-drop

**Tests:** 103 casos cubriendo todos los patrones

### 2. Pre-filtrado JSONB (Vector Service)

**Archivos:**
- `microservices/vector/src/vector_service/api/routes.py`
- `microservices/vector/src/vector_service/db/repository.py`

Filtros soportados en `/vector/search`:

```python
class SemanticSearchRequest(BaseModel):
    query: str
    limit: int = 20
    game_id: UUID | None = None
    min_similarity: float = 0.5
    # Pre-filters (aplicados ANTES del vector search)
    colors: list[str] | None = None      # ["U", "R"]
    color_mode: str = "include"          # exact, include, any
    card_type: str | None = None         # creature, instant, sorcery, land
    min_cmc: float | None = None
    max_cmc: float | None = None
    set_code: str | None = None
    rarity: str | None = None
```

**Implementación JSONB:**

```python
# Filtrar por colores (include mode)
for color in colors:
    stmt = stmt.where(
        CatalogEmbedding.filters["colors"].contains([color])
    )

# Filtrar por tipo (usando flags pre-computados)
if card_type == "creature":
    stmt = stmt.where(
        CatalogEmbedding.filters["is_creature"].as_boolean() == True
    )

# Filtrar por CMC
if max_cmc:
    stmt = stmt.where(
        CatalogEmbedding.filters["cmc"].as_float() <= max_cmc
    )
```

### 3. Reestructuración de Embeddings (Indexer)

**Archivo:** `microservices/vector/src/vector_service/services/indexer.py`

**Antes (oracle_text dominaba ~80% del documento):**
```
Lightning Bolt
Instant
Mana: {R}
Lightning Bolt deals 3 damage to any target.
Colors: Red
```

**Después (identidad primero):**
```
Type: Instant
Colors: Red
Keywords:
Mana: {R}
this card deals 3 damage to any target.
```

**Cambios clave:**
1. **Type line primero:** Identidad principal de la carta
2. **Colors segundo:** Crítico para "cartas azules"
3. **Keywords extraídas:** Detectadas automáticamente del oracle_text
4. **Oracle text limpio:**
   - Sin nombre de carta (reemplazado con "this card")
   - Sin reminder text (paréntesis)
   - Limitado a 500 caracteres

**Filtrado de tokens basura:**

```python
_JUNK_TYPE_LINES = frozenset({
    "Card", "Card // Card", "Stickers", "Emblem // Card",
    "Token", "Token Creature", "Token Artifact",
    "Double-Faced Token", "Emblem", "Card // Token",
    # ... más tipos basura
})

_JUNK_LAYOUTS = frozenset({
    "token", "emblem", "stickers", "double_faced_token",
    "art_series", "planar", "scheme", "vanguard",
})
```

**Filtros JSONB extendidos:**

```json
{
  "game_id": "uuid",
  "set_code": "ONE",
  "rarity": "mythic",
  "cmc": 4.0,
  "colors": ["U", "R"],
  "is_creature": true,
  "is_spell": false,
  "is_land": false,
  "is_enchantment": true,
  "is_artifact": false,
  "is_planeswalker": false,
  "is_battle": false,
  "legal_in": ["standard", "modern", "commander"]
}
```

### 4. Hybrid Search Dinámico (BFF)

**Archivo:** `microservices/bff/src/bff_service/api/routes/search.py`

**Pesos dinámicos según tipo de query:**

| Query Type | Full-text | Semantic | Ejemplo |
|------------|-----------|----------|---------|
| `exact_name` | 0.8 | 0.2 | "Lightning Bolt" |
| `mechanic` | 0.4 | 0.6 | "creatures with flying" |
| `descriptive` | 0.6 | 0.4 | "good removal for control" |

**Re-ranking post-búsqueda:**

```python
def _apply_filter_boost(results, filters):
    for result in results:
        boost = 0.0

        # Card type match: +0.10
        if filters.get("card_type") in result.type_line.lower():
            boost += 0.10

        # CMC range match: +0.05
        if mana_cost_matches_range(result.mana_cost, filters):
            boost += 0.05

        result.hybrid_score = min(1.0, result.hybrid_score + boost)
```

**Response extendida:**

```json
{
  "query": "red creatures with haste",
  "semantic_query": "creatures haste",
  "results": [...],
  "metadata": {
    "query_type": "mechanic",
    "fulltext_weight": 0.4,
    "semantic_weight": 0.6,
    "filter_boost_applied": true
  },
  "parsed_filters": {
    "colors": ["R"],
    "card_type": "creature",
    "keywords": ["haste"]
  }
}
```

## API Endpoints

### POST /search/hybrid (Mejorado)

```json
{
  "query": "cartas azules con vuelo",
  "limit": 20,
  "game_id": "uuid",
  "min_similarity": 0.3,
  "fulltext_weight": 0.6,
  "semantic_weight": 0.4,
  "filters": {
    "colors": ["U"],
    "color_mode": "include",
    "card_type": "creature",
    "min_cmc": 0,
    "max_cmc": 5,
    "format_name": "standard"
  }
}
```

### GET /search/hybrid (Con filtros URL)

```
GET /search/hybrid?q=cartas+azules&colors=U&card_type=creature&format_name=standard
```

## Tests

| Servicio | Tests | Comando |
|----------|-------|---------|
| BFF Query Parser | 103 | `cd bff && pytest tests/test_query_parser.py -v` |
| BFF Search Routes | 16 | `cd bff && pytest tests/test_search_routes.py -v` |
| Vector Indexer | 24 | `cd vector && pytest tests/unit/test_indexer.py -v` |
| **Total** | **143** | `cd infra && make test` |

## Métricas de Calidad

### Antes (Baseline)
- "red creatures with haste" → resultados mezclados, cartas que mencionan "red" o "haste" en oracle text
- "cartas azules" → cartas con "blue" en oracle text antes que cartas de color azul

### Después (Con mejoras)
- "red creatures with haste" → solo cartas con `colors @> ["R"]` y `is_creature = true`
- "cartas azules" → solo cartas con `colors @> ["U"]`
- Keywords como "vuelo" correctamente mapeados a `flying`

## Configuración

### Variables de Entorno (BFF)

```bash
# Habilitar/deshabilitar query parsing
QUERY_PARSING_ENABLED=true

# Habilitar/deshabilitar pre-filtrado vector
VECTOR_PREFILTERING_ENABLED=true
```

### Re-indexación

Para aplicar los cambios de doc_text y filtros:

```bash
# Re-indexar todo el catálogo (lento, ~30 min)
cd infra && docker compose exec vector vector-service index-all --force

# Re-indexar solo un juego
docker compose exec vector vector-service index-all --game mtg --force
```

## Próximos Pasos

1. **Feature Flags:** Implementar toggles para rollout gradual
2. **Shadow Mode:** Comparar resultados nuevo vs. viejo sin afectar usuarios
3. **A/B Testing:** Medir satisfacción de usuarios con métricas de click-through
4. ~~**Rule Engine Service:** Integrar detección de formato para validación de legalidad~~ ✅ Implementado — ver sección [Filtro por Legalidad](#filtro-por-legalidad)
5. **Analytics:** Logging de queries para mejorar patrones de extracción

## Filtro por Legalidad

**Estado:** ✅ Backend implementado (Abril 2026). Requiere re-import + re-index para activar.

### Qué se implementó

El filtro `legal_in` permite buscar cartas que son legales en un formato específico (Standard, Modern, Commander, etc.). Funciona tanto en búsqueda fulltext como semántica/híbrida.

**Archivos modificados:**

| Archivo | Cambio |
|---------|--------|
| `catalog/.../adapters/scryfall.py` | Extraer `legalities` de Scryfall bulk data |
| `search/.../db/repository.py` | `SearchFilter.legal_in` + filtro JSONB |
| `search/.../api/schemas.py` | `SearchRequest.legal_in` |
| `bff/.../search_client.py` | Parámetro `legal_in` en cliente HTTP |
| `bff/.../routes/search.py` | `HybridSearchResult.legalities` + propagar al fulltext |

**Cómo funciona:**

1. Scryfall provee `legalities: {"standard": "legal", "vintage": "restricted", ...}` en cada carta
2. El adapter ahora extrae ese dict y lo guarda en `catalog_item.attributes.legalities` (JSONB)
3. El Search Service filtra via JSONB: `attributes->'legalities'->>'standard' IN ('legal', 'restricted')`
4. El Vector Indexer construye `filters["legal_in"]` desde `legalities` para embedding search
5. El BFF hybrid search propaga `format_name` → `legal_in` a ambos backends (fulltext + vector)
6. `HybridSearchResult` incluye `legalities` en la respuesta para uso en UI

### Pasos post-deploy para activar

```bash
# 1. Re-importar catálogo (puebla legalities en catalog_item.attributes)
curl -X POST http://localhost:8000/api/v1/catalog/import \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"game_code": "mtg"}'

# 2. Re-indexar vectores (puebla legal_in en catalog_embedding.filters)
docker compose exec vector vector-service index-all --game mtg --force
```

### Uso del API

```bash
# Búsqueda híbrida filtrada por formato
curl -X POST "http://localhost:8000/api/v1/search/hybrid" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"query": " Lightning Bolt", "format_name": "standard"}'

# Búsqueda fulltext directa con legal_in
curl -X POST "http://localhost:8004/search" \
  -H "X-Tenant-ID: $TENANT_ID" \
  -d '{"query": "counter spell", "legal_in": ["standard", "modern"]}'
```

**Respuesta incluye legalities:**
```json
{
  "canonical_name": "Lightning Bolt",
  "legalities": {
    "standard": "legal",
    "modern": "legal",
    "commander": "legal",
    "vintage": "legal",
    "legacy": "legal",
    "pioneer": "legal",
    "pauper": "legal"
  },
  "hybrid_score": 0.92
}
```

## Referencias

- [Plan Original](./STAGE3_HYBRID_SEARCH_DECKBUILDER.md)
- [Vector Indexer](./VECTOR_INDEXER.md)
- [Rule Engine Spec](./RULE_ENGINE_SERVICE_SPEC.md)
