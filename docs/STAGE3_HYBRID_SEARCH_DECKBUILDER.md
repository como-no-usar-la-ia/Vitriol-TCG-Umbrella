# Stage 3: Hybrid Search & Deckbuilder v1

**Implementado:** 2026-02-28

Este documento describe las funcionalidades de Stage 3:

1. **Hybrid Search** - Búsqueda combinada full-text + semántica
2. **Auto-Indexing** - Indexación automática de embeddings via NATS
3. **Deckbuilder v1** - Validación, análisis y sugerencias de mazos

---

## 1. Hybrid Search

### Descripción

El endpoint `/search/hybrid` combina resultados de búsqueda full-text (ILIKE) y semántica (embeddings) para proporcionar resultados más relevantes.

### Algoritmo

```
1. Ejecutar ambas búsquedas en paralelo (full-text + semántica)
2. Normalizar scores a 0-1:
   - Full-text: posición-based (1er resultado = 0.9, último = 0.5)
   - Semántico: similarity ya es 0-1
3. Combinar con pesos configurables (default: 0.6 fulltext + 0.4 semantic)
4. Deduplicar por canonical_name
5. Ordenar por hybrid_score descendente
```

### Endpoint

```
POST /api/v1/search/hybrid
GET  /api/v1/search/hybrid?q=query&limit=20
```

### Parámetros

| Parámetro | Tipo | Default | Descripción |
|-----------|------|---------|-------------|
| `query` | string | required | Query de búsqueda |
| `limit` | int | 20 | Máximo resultados (1-100) |
| `game_id` | UUID | null | Filtrar por juego |
| `min_similarity` | float | 0.3 | Umbral mínimo de similitud semántica |
| `fulltext_weight` | float | 0.6 | Peso para resultados full-text |
| `semantic_weight` | float | 0.4 | Peso para resultados semánticos |

### Response

```json
{
  "query": "dragón rojo volar",
  "results": [
    {
      "id": "uuid",
      "canonical_name": "Shivan Dragon",
      "set_code": "LEA",
      "type_line": "Creature — Dragon",
      "hybrid_score": 0.6355,
      "fulltext_score": 0.5,
      "semantic_score": 0.8387,
      "source": "hybrid"
    }
  ],
  "total": 5,
  "metadata": {
    "search_type": "hybrid",
    "fulltext_count": 15,
    "semantic_count": 15,
    "fulltext_weight": 0.6,
    "semantic_weight": 0.4
  }
}
```

### Campo `source`

- `"hybrid"` - Carta encontrada en ambas búsquedas
- `"fulltext"` - Solo en búsqueda full-text
- `"semantic"` - Solo en búsqueda semántica

---

## 2. Auto-Indexing

### Descripción

El servicio Vector Indexer ahora escucha automáticamente eventos `evt.catalog.resolved.v1` para generar embeddings de nuevas cartas sin intervención manual.

### Arquitectura

```
[OCR Scan] → [Ingest] → [Catalog] → evt.catalog.resolved.v1
                                          ↓
                              [Vector Consumer] → Embedding generado
```

### Verificar que está activo

```bash
# Verificar que el container está corriendo
docker ps | grep vector-consumer

# Ver logs del consumer
docker logs mtcg-vector-consumer --tail 20

# Deberías ver:
# "Consumer started for evt.catalog.resolved.v1 (stream: S_EVT)"
```

### Flujo E2E de prueba

1. Escanear una carta nueva via OCR
2. Verificar que se publicó el evento:
   ```bash
   docker exec mtcg-nats nats stream view S_EVT --last
   ```
3. Verificar que se generó el embedding:
   ```bash
   curl http://localhost:8006/status | jq '.indexed_count'
   ```

---

## 3. Deckbuilder v1

### Descripción

Sistema de construcción y análisis de mazos con:

- **Validación** contra reglas de formato MTG
- **Análisis** de mana curve, colores, tipos
- **Sugerencias** de cartas para mejorar el mazo

### Formatos Soportados

| Formato | Min Deck | Max Copies | Sideboard | Notas |
|---------|----------|------------|-----------|-------|
| Standard | 60 | 4 | 15 | Sets recientes |
| Modern | 60 | 4 | 15 | Desde 8th Edition |
| Legacy | 60 | 4 | 15 | Vintage sin Power 9 |
| Vintage | 60 | 4* | 15 | *Algunas restringidas a 1 |
| Commander | 99 + 1 | 1 | — | Singleton, requiere comandante |
| Pioneer | 60 | 4 | 15 | Desde Return to Ravnica |
| Pauper | 60 | 4 | 15 | Solo comunes |

### Endpoints

#### Validar Mazo

```
POST /api/v1/decks/{deck_id}/validate?format_name=standard
```

**Response:**
```json
{
  "deck_id": "uuid",
  "is_valid": false,
  "format_name": "Standard",
  "issues": [
    {
      "severity": "error",
      "code": "DECK_TOO_SMALL",
      "message": "Deck has 45 cards, minimum is 60",
      "details": {"actual": 45, "required": 60}
    },
    {
      "severity": "error",
      "code": "TOO_MANY_COPIES",
      "message": "'Lightning Bolt' has 5 copies, maximum is 4",
      "details": {"card_name": "Lightning Bolt", "actual": 5, "maximum": 4}
    }
  ],
  "total_cards": 45,
  "unique_cards": 30,
  "commander": null,
  "stats": {...}
}
```

**Códigos de error:**

| Código | Descripción |
|--------|-------------|
| `DECK_TOO_SMALL` | Menos cartas del mínimo |
| `DECK_TOO_LARGE` | Más cartas del máximo (Commander) |
| `TOO_MANY_COPIES` | Más de 4 copias (o 1 en Commander) |
| `BANNED_CARD` | Carta prohibida en el formato |
| `RESTRICTED_CARD` | Más de 1 copia de carta restringida (Vintage) |
| `MISSING_COMMANDER` | Formato Commander sin comandante |

#### Analizar Mazo

```
GET /api/v1/decks/{deck_id}/analyze
```

**Response:**
```json
{
  "deck_id": "uuid",
  "deck_name": "My Red Deck",
  "total_cards": 60,
  "unique_cards": 35,
  "mana_curve": [
    {"cmc": 0, "count": 3, "cards": ["Mox Ruby"]},
    {"cmc": 1, "count": 12, "cards": ["Lightning Bolt", "..."]},
    {"cmc": 2, "count": 8, "cards": [...]},
    ...
    {"cmc": 7, "count": 2, "cards": ["..."]}  // 7+ CMC
  ],
  "average_cmc": 2.45,
  "color_distribution": [
    {"color": "R", "count": 45, "percentage": 75.0, "symbols": "{R}"},
    {"color": "C", "count": 15, "percentage": 25.0, "symbols": "{C}"}
  ],
  "color_identity": ["R"],
  "type_distribution": [
    {"type_name": "Creature", "count": 20, "percentage": 33.3},
    {"type_name": "Instant", "count": 15, "percentage": 25.0},
    {"type_name": "Land", "count": 20, "percentage": 33.3}
  ],
  "land_count": 20,
  "creature_count": 20,
  "spell_count": 15,
  "commander": null
}
```

#### Sugerencias de Cartas

```
GET /api/v1/decks/{deck_id}/suggestions?limit=10
```

**Response:**
```json
{
  "deck_id": "uuid",
  "deck_name": "My Red Deck",
  "current_card_count": 60,
  "suggestions": [
    {
      "card_name": "Lightning Bolt",
      "catalog_item_id": "uuid",
      "reason": "Format staple for R deck",
      "relevance_score": 0.8,
      "type_line": "Instant",
      "mana_cost": "{R}",
      "image_uri": "https://..."
    }
  ],
  "mana_curve_suggestions": [...],
  "color_balance_suggestions": [...],
  "archetype_suggestions": [...]
}
```

---

## Testing

### Hybrid Search

```bash
# Obtener token
TOKEN=$(curl -s -X POST http://localhost:8000/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","password":"__REDACTADO_PASSWORD__"}' \
  | jq -r '.access_token')

# Búsqueda híbrida
curl -X POST http://localhost:8000/api/v1/search/hybrid \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"query":"dragón rojo volar","limit":10}' | jq '.'

# Con GET
curl "http://localhost:8000/api/v1/search/hybrid?q=lightning+bolt&limit=5" \
  -H "Authorization: Bearer $TOKEN" | jq '.'
```

### Deckbuilder

```bash
# Listar mazos para obtener un ID
DECK_ID=$(curl -s http://localhost:8000/api/v1/decks \
  -H "Authorization: Bearer $TOKEN" \
  | jq -r '.items[0].id')

# Validar mazo contra Standard
curl -X POST "http://localhost:8000/api/v1/decks/$DECK_ID/validate?format_name=standard" \
  -H "Authorization: Bearer $TOKEN" | jq '.'

# Validar contra Commander
curl -X POST "http://localhost:8000/api/v1/decks/$DECK_ID/validate?format_name=commander" \
  -H "Authorization: Bearer $TOKEN" | jq '.'

# Analizar mazo
curl "http://localhost:8000/api/v1/decks/$DECK_ID/analyze" \
  -H "Authorization: Bearer $TOKEN" | jq '.'

# Obtener sugerencias
curl "http://localhost:8000/api/v1/decks/$DECK_ID/suggestions?limit=10" \
  -H "Authorization: Bearer $TOKEN" | jq '.'
```

### Auto-Indexing

```bash
# Verificar estado del consumer
docker logs mtcg-vector-consumer --tail 30

# Verificar embeddings indexados
curl http://localhost:8006/status | jq '.'
```

---

## Estructura de Archivos

### Hybrid Search

```
microservices/bff/src/bff_service/
├── api/routes/search.py          # Endpoint /search/hybrid
└── tests/test_search_routes.py   # Tests (4 nuevos)
```

### Deckbuilder

```
microservices/library/src/library_service/
├── deckbuilder/
│   ├── __init__.py
│   ├── format_rules.py           # Reglas de formatos MTG
│   ├── validator.py              # DeckValidator
│   ├── analyzer.py               # DeckAnalyzer (mana curve, etc)
│   └── suggester.py              # DeckSuggester
└── api/deck_routes.py            # Endpoints /decks/{id}/validate|analyze|suggestions
```

### BFF Proxy

```
microservices/bff/src/bff_service/
├── api/routes/deck.py            # Proxy endpoints
└── services/library_client.py    # Métodos validate_deck, analyze_deck, get_deck_suggestions
```

---

## Próximos Pasos (Stage 4)

1. **Multi-TCG Support**
   - Reglas de formato para Pokémon TCG
   - Reglas de formato para Yu-Gi-Oh!

2. **Deckbuilder Mejoras**
   - Integración con Vector Search para sugerencias semánticas
   - Análisis de sinergias entre cartas
   - Importar/exportar mazos (MTG Arena, Moxfield)

3. **UI Admin**
   - Panel de administración de catálogo
   - Gestión de formatos y banned lists

---

## Tests

```bash
# BFF Search (incluye hybrid)
cd microservices/bff && source .venv/bin/activate
pytest tests/test_search_routes.py -v

# BFF Deck
pytest tests/test_deck_routes.py tests/test_deck_client.py -v

# Library Deckbuilder
cd ../library && source .venv/bin/activate
python -c "from library_service.deckbuilder import *; print('OK')"
```
