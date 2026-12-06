# Integración de Lairen TCG

Documentación para agregar Lairen TCG al proyecto Multi-TCG.

## Resumen

Lairen TCG es un juego de cartas coleccionables argentino (lairentcg.com.ar). Dado que no existe una API pública como Scryfall para MTG, se implementó un adaptador manual con datos estáticos.

## Estado: ✅ Completado

- **Fecha**: 2026-04-08
- **Versión**: 0.1.0

## Archivos Modificados/Creados

### 1. Eventos (`packages/events/`)
- `src/mtcg_events/types.py`: Agregado `LAIREN = "lairen"` al enum `TCGType`

### 2. Catalog Service (`microservices/catalog/`)
- `src/catalog_service/adapters/lairen.py`: Nuevo adaptador Lairen
- `src/catalog_service/adapters/__init__.py`: Exportado `LairenAdapter`
- `src/catalog_service/main.py`: Actualizados comandos CLI para soportar `--game`

### 3. Base de Datos (`infra/postgres/`)
- `migrations/0006_add_lairen_game.sql`: Migración para agregar Lairen a la tabla `game`

## Uso

### Importar el catálogo de Lairen

```bash
cd microservices/catalog
source .venv/bin/activate
catalog-service import-catalog --game lairen
```

### Buscar cartas de Lairen

```bash
catalog-service search "Yorō" --game lairen
catalog-service search "DAÑO ELÉCTRICO" --game lairen
```

## Cartas Incluidas

El adaptador actual incluye 17 cartas de ejemplo extraídas de metalairen.com.ar:

1. Yorō, leyenda del fin (Legendary)
2. DAÑO ELÉCTRICO (Common)
3. ORÁCULO DEL DESTINO (Rare)
4. RITUAL DE NEGACIÓN (Uncommon)
5. AVANZADA CORAL LIGERO (Common)
6. ERUDITO CORAL (Uncommon)
7. INVESTIGANDO LA HISTORIA (Common)
8. INVOCAR LA SOLUCIÓN (Rare)
9. TRIDENTE DE THALASSOR (Rare)
10. CONDENADO A OTRA DIMENSIÓN (Uncommon)
11. FERVOR DE LA BATALLA (Common)
12. FLOR DE HIEDRA (Uncommon)
13. HUEVO DE DRAGÓN (Rare)
14. HUEVOS DE PANTANO (Common)
15. MALEFICIO DE LA MISERIE (Uncommon)
16. NUBE DE DESTRUCCIÓN (Rare)
17. VENDAJE DE GUERRA (Common)

## Actualizar el Catálogo

### Opción 1: Scraping Automático (Recomendado)

Usar el script de scraping para extraer todas las cartas de metalairen.com.ar:

```bash
cd microservices/catalog
source .venv/bin/activate

# Instalar dependencias (si no están instaladas)
pip install requests beautifulsoup4

# Ejecutar el scraper
python scripts/scrape_metalairen.py

# El script genera data/lairen_cards.json con ~900 cartas
# El adaptador lo cargará automáticamente en la próxima importación

# Importar al catálogo
catalog-service import-catalog --game lairen
```

**Ventajas:**
- Extrae ~900 cartas automáticamente
- Incluye todas las expansiones (PACTO SECRETO, FUNDAMENTOS, TRONO COMPARTIDO, etc.)
- Se puede re-ejecutar para actualizar los datos
- Mantiene IDs originales de MetaLairen

**Ver:** `microservices/catalog/scripts/README.md` para más detalles

### Opción 2: Edición Manual

Para agregar cartas manualmente, editar `microservices/catalog/src/catalog_service/adapters/lairen.py`:

```python
LAIREN_CARDS = [
    {
        "name": "NOMBRE DE LA CARTA",
        "set_code": "BASE",
        "collector_number": "000",
        "rarity": "common",  # common, uncommon, rare, legendary
        "type_line": "Criatura",  # Criatura, Hechizo, etc.
        "oracle_text": "Texto de la carta",
        "mana_cost": "2",
        "cmc": 2.0,
        "attributes": {
            "subtypes": ["DRAGON"],  # tribus de la carta
            # atributos específicos de Lairen
        },
        "image_uri": "URL de la imagen",
    },
    # ... más cartas
]
```

**Nota:** Si existe `data/lairen_cards.json`, el adaptador lo usará en lugar de las cartas hardcodeadas.

### Fuentes de Datos

- **metalairen.com.ar**: Sitio de comunidad con ~900 cartas (fuente del scraper)
- **lairentcg.com.ar**: Sitio oficial

### Opciones Futuras

1. **Contactar a los desarrolladores**: correo-redactado@example.invalid - solicitar API oficial
2. **Base de datos comunitaria**: Crear un repo abierto para que la comunidad contribuya
3. **Imágenes locales**: Descargar y cachear imágenes localmente

## Arquitectura

### Adaptor Pattern

El `LairenAdapter` implementa la interfaz `GameAdapter`:

```python
class LairenAdapter(GameAdapter):
    @property
    def game_code(self) -> str:
        return "lairen"

    async def fetch_bulk_data(self) -> list[CatalogCardData]:
        # Retorna todas las cartas desde datos estáticos

    async def search_by_name(self, query: str, set_code: str | None = None):
        # Búsqueda local en la lista de cartas

    def normalize_card(self, raw_card: dict) -> CatalogCardData:
        # Convierte carta Lairen a formato estándar
```

## Modelo de datos de Lairen TCG

### Tipos de carta (`original_type`)

Lairen tiene 6 tipos de carta, distintos a MTG:

| Tipo Lairen | Equivalente MTG | type_line generado |
|-------------|-----------------|-------------------|
| `UNIDAD` | Creature | `"Criatura - TRIBU"` |
| `ACCION` | Instant/Sorcery | `"Hechizo - SUBTIPO"` |
| `TESORO` | Treasure token | `"Artefacto"` |
| `ARMA` | Equipment | `"Artefacto"` |
| `MONUMENTO` | Enchantment | `"Encantamiento"` |
| `FICHA` | Token | Filtrado por `_has_semantic_content` |

### Tribus / Subtipos (`subtypes`)

Las facciones de Lairen son **tribus** (no "elementos" o colores como MTG). Hay 26 tribus:

ANIMAL, ARTIFICE, BRUJA, COMUN, DEMONIO, DESERTOR, DJINN, DRAGON, DROW, ELEMENTAL, ELFO, ENANO, ETERNO, GIGANTE, HUMANO, INSECTO, JAKARI, MAGO, MIMETICO, MONJE, MONSTRUO, PIRATA, RAPIDA, REALEZA, SOLDADO, TRITON

Se pueden combinar: una carta puede ser `"Criatura - DRAGON ETERNO"` con `subtypes: ["DRAGON", "ETERNO"]`.

Un mazo puede tener hasta 2 subtipos de unidad.

### Atributos por tipo

| Atributo | Disponible en | Descripción |
|----------|--------------|-------------|
| `subtypes` | UNIDAD, ACCION | Tribus de la carta (array) |
| `power` / `defense` | UNIDAD | Fuerza y Durabilidad |
| `prohibited` | todos | Ban status (bool) |
| `vault_cost` | algunos | Costo de bóveda |
| `original_type` | todos | Tipo original del scraper |

### Rarezas

| Rareza Lairen | Equivalente |
|---------------|------------|
| common | Bronze |
| uncommon | Silver |
| rare | Gold |
| legendary | Diamond |
| (especial) | Emerald (colección) |

---

## Estado de Integración por Capa (2026-04-08)

### Capas funcionales

| Capa | Estado | Detalle |
|------|--------|---------|
| **Catálogo** | ✅ | `LairenAdapter` + scraper MetaLairen (921 cartas, 9 expansiones) |
| **Search (full-text)** | ✅ | ILIKE sobre `catalog_item`, filtra por `game_id` correctamente |
| **Search (names/autocomplete)** | ✅ | Funciona con `game_id` de Lairen |
| **Rules Service - Formatos** | ✅ | 8 formatos desde `data/lairen_formats.json` + constraints |
| **Rules Service - Constraints** | ✅ | `guardian_required`, `single_tribe`, `rarity_restriction` validados por el rule engine |
| **Rules Service - Bans** | ✅ | `seed_lairen_bans()` lee `catalog_item.attributes.prohibited` |
| **DeckValidator** | ✅ | `game_code` dinámico desde `GameFormat → Game` JOIN |
| **BFF catalog_client** | ✅ | `game_code` parametrizado (sin hardcode "mtg") |
| **OCR pipeline** | ✅ | BFF bypass ya implementado para Lairen en resolución de catálogo |
| **Búsqueda híbrida (query parser)** | ✅ | `LairenQueryExtractor` extrae tribus, tipos, formatos, keywords y coste en español |
| **Búsqueda semántica (vector filters)** | ✅ | `build_filters()` con `_lairen_type_flags()` para type_lines en español. Filtro JSONB por subtipo/tribu |
| **Vector indexer (Lairen doc)** | ✅ | `_build_lairen_document()` con prioridad semántica: tribus, P/D, keywords, effect_type, tokens, transform_into |
| **Búsqueda híbrida E2E** | ✅ | `game_code="lairen"` resuelve a `game_id`. Filtro de tribu verificado (782/920 cartas con subtypes) |

### Filtros JSONB en `catalog_embedding.filters` para Lairen

Después del re-indexado (2026-04-08), cada embedding de Lairen tiene:

```json
{
  "game_id":     "568a7dd6-3fb5-4867-a1ee-0cf51f6f4e6d",
  "set_code":    "trono compartido",
  "cmc":         3.0,
  "rarity":      "common",
  "is_creature": true,
  "is_spell":    true,
  "subtypes":    ["DRAGON", "ETERNO"]
}
```

- `subtypes`: Array de tribus. 782/920 cartas lo tienen. Filtrable con `@>` (array contains).
- `is_creature`, `is_spell`, `is_artifact`: Flags de tipo derivados del `type_line` en español.
- `element` ya no se usa (no existe en el juego real).

### Queries de lenguaje natural soportadas (verificadas en E2E)

| Query | Filtros extraídos | Resultado |
|-------|-------------------|-----------|
| `"criaturas"` | `card_type=criatura` | Solo Criaturas ✅ |
| `"hechizos"` | `card_type=hechizo` | Solo Hechizos ✅ |
| `"artefactos baratos"` | `card_type=artefacto`, `max_cmc=2` | Artefactos CMC≤2 ✅ |
| `"dragones"` | `subtype=DRAGON` | Solo cartas DRAGON ✅ |
| `"piratas baratos"` | `subtype=PIRATA`, `max_cmc=2` | Piratas CMC≤2 ✅ |
| `"magos eterno"` | `subtype=MAGO`, `subtype=ETERNO` | Magos ✅ |
| `"criaturas soldado"` | `card_type=criatura`, `subtype=SOLDADO` | Soldados ✅ |
| `"hechizo de daño"` | `card_type=hechizo`, `effect_type=damage` | Hechizos semánticos ✅ |
| `"cartas para dominación"` | `format=dominacion` | Filtro de formato ✅ |
| `"interrupción"` | `card_type=interrupcion` | 0 resultados (sin datos aún) |

### Data gaps actuales

| Gap | Causa | Para resolverlo |
|-----|-------|-----------------|
| Tipo `Interrupción` ausente | Ninguna carta del scraper tiene ese type_line | Verificar si el juego tiene cartas de ese tipo en metalairen.com.ar |
| Nombres con caracteres especiales | "Yorō" no matchea bien por fulltext (ō) | El normalizado de nombres ya maneja esto; es limitación del fulltext search |
| `power`/`defense` no en todas las cartas | El scraper no extrae stats de todas las cartas | Actualizar scraper para capturar Fuerza/Durabilidad |

### Archivos modificados (2026-04-08)

| Archivo | Cambio |
|---------|--------|
| `microservices/bff/src/bff_service/services/extractors/base.py` | `GameQueryExtractor` protocol |
| `microservices/bff/src/bff_service/services/extractors/mtg.py` | Lógica MTG extraída de query_parser |
| `microservices/bff/src/bff_service/services/extractors/lairen.py` | `LairenQueryExtractor` con tribus reales (26 subtipos) |
| `microservices/bff/src/bff_service/services/query_parser.py` | Refactor multi-game, despacha a extractores |
| `microservices/bff/src/bff_service/api/routes/search.py` | `game_code→game_id`, filtro `subtype` |
| `microservices/bff/src/bff_service/services/vector_client.py` | Parámetro `subtype` en `semantic_search()` |
| `microservices/vector/src/vector_service/services/indexer.py` | `_build_lairen_document()` con tribus, `build_filters()` con `subtypes` JSONB array |
| `microservices/vector/src/vector_service/api/routes.py` | Campo `subtype` en `SemanticSearchRequest` |
| `microservices/vector/src/vector_service/db/repository.py` | `type_mapping` con tipos Lairen + filtro `subtypes` JSONB con `@>` |

Ver `docs/SEMANTIC_SEARCH_IMPROVEMENTS.md` para el diseño general del pipeline de búsqueda.

## Referencias

- Sitio oficial: https://lairentcg.com.ar
- Sitio de comunidad: https://metalairen.com.ar
- Email: correo-redactado@example.invalid
- Instagram: @lairentcg (25K+ seguidores)
