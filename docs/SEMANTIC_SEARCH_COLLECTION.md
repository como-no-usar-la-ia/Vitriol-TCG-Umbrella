# Búsqueda Semántica en Colección Personal

**Fecha:** 2026-02-16
**Estado:** 🔄 Parcialmente implementado (indexación completada, endpoints parcialmente implementados)
**Última actualización:** 2026-04-10

## 🎯 Objetivo

Permitir a los usuarios buscar cartas en **su colección personal** usando lenguaje natural, mostrando **solo las impresiones que poseen**.

## 💡 Concepto

### Diferencia Clave

**❌ Búsqueda de Catálogo:**
```
Query: "cartas rojas que hacen daño"
Resultado: Todas las cartas MTG que matchean (20,000+)
Problema: El usuario no tiene la mayoría
```

**✅ Búsqueda en MI Colección:**
```
Query: "cartas rojas que hacen daño"
Resultado: Solo las cartas que YA TENGO
  - Lightning Bolt (M11 x4 + STA x1 Foil)
  - Shock (M21 x2)
Ventaja: Resultados accionables e inmediatos
```

## 🏗️ Arquitectura

### Flujo de Búsqueda

```
┌─────────┐  "rayo rojo"   ┌─────────────┐
│   BFF   │ ───────────────→│   Vector    │
│         │                 │   Service   │
└────┬────┘                 └─────────────┘
     │                             │
     │                             ↓
     │                    Semantic search:
     │                    cartas ÚNICAS
     │                    (canonical_name)
     │                             │
     │    canonical_names[]        │
     │←────────────────────────────┘
     │
     ↓
┌─────────────┐  user_id + canonical_names[]
│   Library   │←────────────┐
│   Service   │             │
└─────────────┘             │
     │                      │
     ↓                      │
Query library:              │
WHERE user_id = X           │
AND canonical_name IN (...)  │
                            │
     │                      │
     └──────────────────────┘
            │
            ↓
      Agrupar por
      canonical_name
            │
            ↓
┌─────────────────────────┐
│  Resultado: Solo cartas │
│  que el usuario tiene   │
│  con TODAS sus          │
│  impresiones            │
└─────────────────────────┘
```

## 📝 Endpoints

### 1. Búsqueda en Mi Colección (Principal)

```http
GET /api/v1/search/my-collection
Authorization: Bearer <jwt>

Query Parameters:
  - q: string (required) - Query en lenguaje natural
  - limit: int (default: 20) - Máximo de resultados
  - game: string (optional) - Filtrar por juego (mtg, lairen)
```

**Ejemplo Request:**
```bash
GET /api/v1/search/my-collection?q=cartas rojas que hacen daño&limit=10
```

**Ejemplo Response:**
```json
{
  "query": "cartas rojas que hacen daño",
  "results": [
    {
      "canonical_name": "Lightning Bolt",
      "similarity": 0.95,
      "game": "mtg",
      "type_line": "Instant",
      "mana_cost": "{R}",
      "colors": ["R"],
      "oracle_text": "Lightning Bolt deals 3 damage to any target.",

      "printings": [
        {
          "id": "819a625c-72d0-46e7-997b-b8528a5255ef",
          "set_code": "M11",
          "set_name": "Magic 2011",
          "collector_number": "146",
          "rarity": "common",
          "quantity": 4,
          "condition": "near_mint",
          "is_foil": false,
          "location_id": "loc-uuid-1",
          "location_name": "Red Deck Box",
          "image_uri": "https://cards.scryfall.io/large/..."
        },
        {
          "id": "bc26163f-8322-4466-8d7c-ce716dda24a7",
          "set_code": "STA",
          "set_name": "Strixhaven Mystical Archive",
          "collector_number": "42",
          "rarity": "rare",
          "quantity": 1,
          "condition": "mint",
          "is_foil": true,
          "location_id": "loc-uuid-2",
          "location_name": "Foil Binder",
          "image_uri": "https://cards.scryfall.io/large/..."
        }
      ],

      "total_quantity": 5,
      "total_printings": 2
    },
    {
      "canonical_name": "Shock",
      "similarity": 0.88,
      "printings": [
        {
          "set_code": "M21",
          "quantity": 2,
          "condition": "excellent"
        }
      ],
      "total_quantity": 2,
      "total_printings": 1
    }
  ],
  "total": 2,
  "metadata": {
    "search_type": "semantic_collection",
    "model": "intfloat/multilingual-e5-large"
  }
}
```

### 2. Búsqueda en Catálogo (Para agregar cartas)

```http
GET /api/v1/search/catalog
Authorization: Bearer <jwt>

Query Parameters:
  - q: string (required)
  - limit: int (default: 20)
  - game: string (optional)
```

**Response:**
```json
{
  "results": [
    {
      "canonical_name": "Lightning Bolt",
      "similarity": 0.95,

      "in_collection": true,
      "user_quantity": 5,
      "user_printings_count": 2,

      "recent_printings": [
        {"set_code": "MUL", "released_at": "2022-11-18"},
        {"set_code": "2X2", "released_at": "2022-07-08"},
        {"set_code": "STA", "released_at": "2021-04-23"}
      ],

      "total_printings_available": 23
    }
  ]
}
```

## 🛠️ Implementación

### BFF Service

```python
# microservices/bff/src/bff_service/api/search.py

@router.get("/search/my-collection")
async def search_my_collection(
    q: str,
    limit: int = 20,
    game: str | None = None,
    current_user: User = Depends(get_current_user),
    vector_client: VectorClient = Depends(get_vector_client),
    library_client: LibraryClient = Depends(get_library_client),
):
    """Semantic search within user's collection only.

    Returns cards that match the semantic query AND that the user owns.
    Each result includes all printings the user has of that card.
    """

    # 1. Semantic search (unique cards)
    # Request extra results since we'll filter by ownership
    vector_response = await vector_client.search(
        query=q,
        limit=limit * 3,  # Over-fetch to account for filtering
        game=game,
    )

    if not vector_response["items"]:
        return {
            "query": q,
            "results": [],
            "total": 0,
            "metadata": {"search_type": "semantic_collection"}
        }

    canonical_names = [item["canonical_name"] for item in vector_response["items"]]

    # 2. Get user's items for these canonical names (single query)
    user_items_response = await library_client.get_items_by_canonical_names(
        user_id=current_user.id,
        canonical_names=canonical_names,
    )

    user_items = user_items_response["items"]

    # 3. Group user items by canonical_name
    user_cards_map = {}
    for item in user_items:
        canonical = item["canonical_name"]
        if canonical not in user_cards_map:
            user_cards_map[canonical] = []
        user_cards_map[canonical].append(item)

    # 4. Combine vector results with user's printings
    results = []
    for vector_item in vector_response["items"]:
        canonical = vector_item["canonical_name"]

        # Only include if user owns this card
        if canonical in user_cards_map:
            user_printings = user_cards_map[canonical]

            results.append({
                **vector_item,  # canonical_name, similarity, oracle_text, etc.
                "printings": [
                    {
                        "id": p["id"],
                        "set_code": p["set_code"],
                        "set_name": p["set_name"],
                        "collector_number": p["collector_number"],
                        "rarity": p["rarity"],
                        "quantity": p["quantity"],
                        "condition": p["condition"],
                        "is_foil": p["is_foil"],
                        "location_id": p.get("location_id"),
                        "location_name": p.get("location_name"),
                        "deck_id": p.get("deck_id"),
                        "deck_name": p.get("deck_name"),
                        "image_uri": p["image_uri"],
                    }
                    for p in user_printings
                ],
                "total_quantity": sum(p["quantity"] for p in user_printings),
                "total_printings": len(user_printings),
            })

            # Stop when we reach desired limit
            if len(results) >= limit:
                break

    return {
        "query": q,
        "results": results,
        "total": len(results),
        "metadata": {
            "search_type": "semantic_collection",
            "model": vector_response.get("model", "unknown"),
        }
    }
```

### Library Service

```python
# microservices/library/src/library_service/api/routes.py

class CanonicalNamesRequest(BaseModel):
    canonical_names: list[str]


@router.post("/items/by-canonical-names")
async def get_items_by_canonical_names(
    request: CanonicalNamesRequest,
    current_user: UserDep,
    session: DbSessionDep,
):
    """Get user's library items filtered by canonical names.

    Used by semantic search to find which cards from vector search
    results the user actually owns.
    """

    from library_service.db.models import LibraryItem, CatalogItem

    stmt = (
        select(LibraryItem)
        .join(CatalogItem, LibraryItem.catalog_card_id == CatalogItem.id)
        .where(
            LibraryItem.user_id == current_user.id,
            CatalogItem.canonical_name.in_(request.canonical_names),
        )
        .order_by(
            CatalogItem.canonical_name,
            LibraryItem.created_at,
        )
    )

    result = await session.execute(stmt)
    items = result.scalars().all()

    # Serialize with card details
    items_data = []
    for item in items:
        items_data.append({
            "id": str(item.id),
            "catalog_card_id": str(item.catalog_card_id),
            "canonical_name": item.catalog_card.canonical_name,
            "card_name": item.catalog_card.name,
            "set_code": item.catalog_card.set_code,
            "set_name": item.catalog_card.set_name,
            "collector_number": item.catalog_card.collector_number,
            "rarity": item.catalog_card.rarity,
            "quantity": item.quantity,
            "condition": item.condition,
            "is_foil": item.is_foil,
            "location_id": str(item.location_id) if item.location_id else None,
            "location_name": item.location.name if item.location else None,
            "deck_id": str(item.deck_id) if item.deck_id else None,
            "deck_name": item.deck.name if item.deck else None,
            "image_uri": item.catalog_card.image_uri,
            "created_at": item.created_at.isoformat(),
            "updated_at": item.updated_at.isoformat(),
        })

    return {"items": items_data}
```

## 🎨 UX Frontend

### Vista Mobile

```
┌─────────────────────────────────────┐
│ 🔍 [buscar en mi colección...    ] │
├─────────────────────────────────────┤
│                                     │
│ "cartas rojas que hacen daño"      │
│                                     │
├─────────────────────────────────────┤
│                                     │
│ ⚡ Lightning Bolt            x5    │
│ ───────────────────────────────────│
│ Instant • {R}                       │
│ "Lightning Bolt deals 3 damage..." │
│                                     │
│ 📦 Tus impresiones:                │
│                                     │
│ [M11] x4 • Near Mint               │
│ 📦 Red Deck Box                    │
│                                     │
│ [STA] x1 • Mint • ✨ Foil          │
│ 📔 Foil Binder                     │
│                                     │
│ [Ver detalles →]                   │
│                                     │
├─────────────────────────────────────┤
│                                     │
│ ⚡ Shock                      x2    │
│ ───────────────────────────────────│
│ Instant • {R}                       │
│ "Shock deals 2 damage..."          │
│                                     │
│ 📦 Tus impresiones:                │
│                                     │
│ [M21] x2 • Excellent               │
│ 📦 Red Deck Box                    │
│                                     │
└─────────────────────────────────────┘
```

### Acciones Disponibles

Cada resultado permite:
- 📖 **Ver detalles** - Ver toda la info de la carta
- ✏️ **Editar cantidad** - Ajustar cantidad/condición
- 📦 **Mover** - Cambiar ubicación/deck
- 🗑️ **Eliminar** - Quitar de colección

## 🚀 Casos de Uso

### 1. Construir Deck

```
Usuario: "criaturas verdes que generan mana"
Resultado: Todas las criaturas verdes que tiene que hacen mana
Acción: Agregar al deck directamente desde resultados
```

### 2. Organizar Colección

```
Usuario: "cartas con daño a criaturas"
Resultado: Ver todas las removal que tiene
Acción: Moverlas todas a "Removal Box"
```

### 3. Trading

```
Usuario: "criaturas azules voladoras"
Resultado: Ver sus flyers azules
Acción: Ver cuáles tiene duplicadas para tradear
```

### 4. Deck Building Semántico

```
Usuario en deck editor: "necesito ramp"
Resultado: Sus cartas de ramp disponibles
Acción: Drag & drop al deck
```

## 📊 Métricas

### Performance

- **Vector Search:** ~50ms (con índice HNSW)
- **Library Query:** ~100ms (índice en user_id + canonical_name)
- **BFF Aggregation:** ~10ms
- **Total:** ~160ms (muy rápido)

### Escalabilidad

- **37k cartas únicas** indexadas
- **Query sobre librería** (no catálogo completo)
- Usuario promedio tiene ~500-5000 cartas
- Query filtrada es muy eficiente

## 🔒 Seguridad

✅ **Sanitización de queries** - Ya implementada en Vector Service
✅ **Auth JWT** - Solo ve sus cartas
✅ **Tenant isolation** - Queries filtradas por user_id
✅ **Rate limiting** - Ya configurado en BFF

## 🧪 Testing

### Test Cases

1. **Búsqueda exitosa con resultados**
   - Query: "rayo rojo"
   - Usuario tiene: Lightning Bolt, Shock
   - Resultado: 2 cartas con sus impresiones

2. **Búsqueda sin resultados en colección**
   - Query: "cartas azules"
   - Usuario NO tiene cartas azules
   - Resultado: `[]`

3. **Múltiples impresiones**
   - Usuario tiene Lightning Bolt en 5 sets diferentes
   - Resultado: 1 carta con 5 printings

4. **Filtro por juego**
   - Query: "tesoro" + game=lairen
   - Solo resultados de Lairen TCG

## 📝 Próximos Pasos

### Fase 1: Implementación Básica
- [x] Diseño documentado
- [x] Vector Service implementado (BGE-M3, dim=1024)
- [x] Search Service con búsqueda híbrida (vectorial + keyword)
- [ ] Endpoint dedicado "buscar en mi colección" en BFF (parcial — existe búsqueda general)
- [ ] Testing E2E de flujo completo

### Fase 2: UX Improvements
- [x] Filtros por color, tipo (implementados en Library como advanced filters)
- [ ] Ordenamiento por similarity score
- [ ] Paginación

### Fase 3: Features Avanzadas
- [ ] Búsqueda en deck específico
- [ ] Sugerencias de cartas similares
- [ ] "Encuentra reemplazos" (cartas similares que tienes)

## 🎯 Valor para el Usuario

✅ **Encuentra cartas rápido** - "tengo algo que haga X?"
✅ **Lenguaje natural** - No necesita sintaxis compleja
✅ **Resultados accionables** - Todo lo que ve, lo tiene
✅ **Construcción de decks más fácil** - Encuentra synergies
✅ **Organización inteligente** - Agrupa por función

---

**Estado actual (2026-04-10):** La indexación del catálogo está completa. El Vector Service y Search Service están operativos con BGE-M3 (dim=1024). Falta implementar el endpoint dedicado "buscar en mi colección" que intersecte resultados vectoriales con items del usuario.
**Próximo paso:** Implementar endpoint BFF que combine vector search + Library filter
