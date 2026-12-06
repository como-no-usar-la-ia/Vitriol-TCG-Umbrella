# Especificación Técnica — Módulo Proxy Generator & Deckbuilder Redesign

**Fecha:** 2026-03-15
**Estado:** Borrador para revisión
**Área:** Library Service + BFF + Flutter Mobile

---

## 1. Problema

El módulo de deckbuilder actual tiene un defecto de diseño fundamental: **confunde "tener una carta en un mazo" con "poseer físicamente esa carta"**. Cada carta en un mazo es un `LibraryItem`, lo que implica que el usuario escaneó o registró esa carta físicamente.

Esto impide el caso de uso real:

> "Quiero construir un mazo Commander de 100 cartas. Tengo 40 cartas reales y el resto son proxies impresas. Quiero ver cuáles me faltan, elegir qué arte imprimir para cada una, y generar un PDF."

El modelo actual no puede representar "una carta en el mazo que no tengo físicamente". Si el usuario agrega Lightning Bolt al mazo, el sistema crea un `LibraryItem` que implica que lo posee.

### Consecuencias del diseño actual

| Problema | Impacto |
|----------|---------|
| No se puede armar un mazo sin tener las cartas | Usuario no puede planificar compras ni proxies |
| No hay distinción proxy / carta real | No se puede generar PDF solo de "lo que falta" |
| No se puede elegir qué versión/arte imprimir | Para proxies la estética importa |
| El mazo y el inventario están acoplados | Mover una carta de un mazo a otro requiere reasignar LibraryItems |

---

## 2. Solución Propuesta: Modelo DeckCard

### Concepto central

Un mazo pasa a tener **dos capas separadas**:

1. **DeckCard** (nueva tabla): "Quiero X copias de esta carta en mi mazo". Representa el mazo como lista abstracta. No implica posesión física.
2. **LibraryItem** (sin cambios): "Poseo físicamente esta carta". Representa el inventario.

El sistema cruza ambas capas para determinar: cuántas copias tenés disponibles vs cuántas necesitás en el mazo → la diferencia son proxies necesarios.

```
Deck "Commander Elves"
  ├─ DeckCard: "Llanowar Elves" × 1   → LibraryItem encontrado: 1 ✅ Real
  ├─ DeckCard: "Craterhoof Behemoth" × 1 → LibraryItem encontrado: 0 ⚠️ Proxy
  ├─ DeckCard: "Sol Ring" × 1         → LibraryItem encontrado: 1 ✅ Real
  └─ DeckCard: "Mana Crypt" × 1       → LibraryItem encontrado: 0 ⚠️ Proxy
```

### Qué cambia en LibraryItem

Los campos `deck_id` e `is_sideboard` **se eliminan** de `LibraryItem`. El inventario vuelve a ser puramente físico: carta + ubicación.

Un `LibraryItem` con `location_id = NULL` pasa a ser una carta sin ubicación asignada (en ningún contenedor ni mazo). Esto es el "almacén" del usuario.

### Cómo el sistema resuelve disponibilidad

Para cada DeckCard de un mazo, la app busca en la librería del usuario:

```
disponibles = COUNT(library_items WHERE canonical_name = deck_card.canonical_name
                    AND NOT asignada_a_otro_mazo)
proxies_necesarios = MAX(0, deck_card.quantity - disponibles)
```

La "asignación" de una carta real a un mazo se hace explícitamente por el usuario desde la UI (drag & drop o botón "Usar mi copia"). No es automática.

---

## 3. Modelo de Datos

### Nueva tabla: `deck_card`

```sql
CREATE TABLE deck_card (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    deck_id         UUID NOT NULL REFERENCES deck(id) ON DELETE CASCADE,

    -- La carta (versión canónica para reglas)
    catalog_item_id UUID NOT NULL REFERENCES catalog_item(id),

    -- Versión preferida para impresión de proxy (puede ser distinta edición/arte)
    -- NULL = usar catalog_item_id como fuente de imagen
    preferred_print_id UUID REFERENCES catalog_item(id),

    quantity        INTEGER NOT NULL DEFAULT 1 CHECK (quantity >= 1 AND quantity <= 99),
    is_sideboard    BOOLEAN NOT NULL DEFAULT FALSE,

    -- UUID de LibraryItem asignado explícitamente (NULL = no asignado = proxy)
    -- Array para soportar múltiples copias (ej: 4x Lightning Bolt → 4 library_item_ids)
    assigned_item_ids UUID[] NOT NULL DEFAULT '{}',

    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (deck_id, catalog_item_id, is_sideboard)
);

-- Índice para búsqueda por mazo
CREATE INDEX idx_deck_card_deck_id ON deck_card(deck_id);
```

### Cambios en `library_item`

```sql
-- ELIMINAR columnas que migraron a deck_card:
ALTER TABLE library_item DROP COLUMN deck_id;
ALTER TABLE library_item DROP COLUMN is_sideboard;

-- El UNIQUE constraint anterior:
-- UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id, deck_id, is_sideboard)
-- Se simplifica a:
-- UNIQUE(library_id, catalog_item_id, condition, language, is_foil, location_id)
```

### Cambios en `deck`

```sql
-- commander_id se mantiene (es el comandante del formato Commander)
-- location_id se mantiene (dónde se guarda el mazo físico)
-- card_count se recalcula desde deck_card, no desde library_item
-- Se agrega campo para conteo de proxies:
ALTER TABLE deck ADD COLUMN proxy_count INTEGER NOT NULL DEFAULT 0;
```

### Relaciones finales

```
Deck (1) ──→ (N) DeckCard ──→ CatalogItem (carta canónica)
                           └─→ CatalogItem (preferred_print, versión para imprimir)
                           └─→ LibraryItem[] (assigned_item_ids, cartas físicas asignadas)

UserLibrary (1) ──→ (N) LibraryItem ──→ CatalogItem
                                   └─→ LibraryLocation (nullable)
```

---

## 4. API — Endpoints Nuevos y Modificados

### 4.1 DeckCard CRUD (Library Service)

#### `POST /decks/{deck_id}/cards`
Agrega una carta a la lista del mazo.

**Request:**
```json
{
  "catalog_item_id": "uuid",
  "quantity": 1,
  "is_sideboard": false,
  "preferred_print_id": "uuid"  // opcional, para elegir arte de proxy
}
```

**Response 201:**
```json
{
  "id": "uuid",
  "deck_id": "uuid",
  "catalog_item_id": "uuid",
  "card_name": "Llanowar Elves",
  "quantity": 1,
  "is_sideboard": false,
  "preferred_print_id": null,
  "assigned_item_ids": [],
  "owned_count": 0,
  "proxy_count": 1,
  "image_uri": "https://..."
}
```

**Reglas de negocio:**
- Si ya existe un DeckCard con ese `catalog_item_id` e `is_sideboard` → incrementar `quantity` (no crear duplicado)
- Validar que no supere el límite del formato (ej: máx 1 para Commander singleton, máx 4 para otros)
- `owned_count` se calcula en tiempo real cruzando con library_items disponibles
- `proxy_count = quantity - owned_count`

#### `PATCH /decks/{deck_id}/cards/{card_id}`
Modifica una carta en la lista.

**Request:**
```json
{
  "quantity": 2,
  "preferred_print_id": "uuid"
}
```

#### `DELETE /decks/{deck_id}/cards/{card_id}`
Elimina una carta de la lista del mazo.

#### `GET /decks/{deck_id}/cards`
Lista todas las cartas del mazo con estado de disponibilidad.

**Query params:** `?is_sideboard=false&only_proxies=false&page=1&limit=100`

**Response:**
```json
{
  "items": [
    {
      "id": "uuid",
      "catalog_item_id": "uuid",
      "card_name": "Llanowar Elves",
      "type_line": "Creature — Elf Druid",
      "mana_cost": "{G}",
      "cmc": 1.0,
      "quantity": 1,
      "is_sideboard": false,
      "owned_count": 1,
      "proxy_count": 0,
      "assigned_item_ids": ["uuid-library-item"],
      "preferred_print_id": null,
      "image_uri": "https://cards.scryfall.io/...",
      "proxy_image_uri": "https://cards.scryfall.io/..."  // imagen de preferred_print o fallback
    }
  ],
  "total": 99,
  "proxy_count": 23,  // total de proxies en el mazo
  "owned_count": 76   // total de cartas reales en el mazo
}
```

### 4.2 Asignación de cartas físicas

#### `POST /decks/{deck_id}/cards/{card_id}/assign`
Asigna un LibraryItem específico a un slot del mazo.

**Request:**
```json
{
  "library_item_id": "uuid"
}
```

**Reglas:**
- El `library_item_id` debe pertenecer al mismo usuario
- El mismo library_item no puede estar asignado a dos mazos diferentes al mismo tiempo
- Si `assigned_item_ids.length >= quantity`: error (ya están todas las copias cubiertas)

#### `DELETE /decks/{deck_id}/cards/{card_id}/assign/{library_item_id}`
Desasigna una copia física. El slot queda como proxy.

### 4.3 Proxy PDF Generator (BFF)

#### `POST /proxy/generate`
Genera un PDF de proxies para una lista arbitraria de cartas.

**Request:**
```json
{
  "cards": [
    {
      "catalog_item_id": "uuid",  // versión de la imagen a imprimir
      "quantity": 1
    }
  ],
  "options": {
    "paper_size": "A4",           // "A4" | "Letter"
    "include_cut_lines": true,
    "card_back": false            // incluir dorso de carta al reverso (future)
  }
}
```

**Response:** `application/pdf` (streaming)

**Layout:**
- A4 (210×297mm): 3 columnas × 3 filas = 9 cartas por página
- Letter (216×279mm): 3 columnas × 3 filas = 9 cartas por página
- Cada carta: 63mm × 88mm (tamaño estándar TCG)
- Márgenes: centrado horizontal y vertical
- Líneas de corte: 3mm fuera del borde de la carta (opcional)
- Imágenes: descargadas de Scryfall en resolución `png` (745×1040px) y redimensionadas
- Caché de imágenes: almacenadas en disco por `catalog_item_id` (invalidar al actualizar catalog)

**Fuente de imágenes:** `CatalogItem.image_uri` (ya almacenada en DB, origen Scryfall)

#### `GET /decks/{deck_id}/proxy.pdf`
Genera el PDF de proxies directamente desde un mazo.

**Query params:**
- `?mode=proxies_only` (default) — solo cartas con `proxy_count > 0`
- `?mode=all` — todas las cartas del mazo
- `?is_sideboard=false` — incluir sideboard o no
- `?paper_size=A4`
- `?include_cut_lines=true`

**Flujo interno:**
1. Obtiene DeckCards del mazo
2. Si `mode=proxies_only`: filtra los que tienen `proxy_count > 0`
3. Para cada DeckCard: usa `preferred_print_id` si existe, si no usa `catalog_item_id`
4. Llama al motor PDF con esa lista
5. Retorna el stream del PDF

#### `GET /catalog/{catalog_item_id}/versions`
Lista todas las versiones/ediciones disponibles de una carta por nombre canónico.
Permite al usuario elegir qué arte quiere para el proxy.

**Response:**
```json
{
  "canonical_name": "Lightning Bolt",
  "versions": [
    {
      "catalog_item_id": "uuid",
      "set_code": "LEB",
      "set_name": "Limited Edition Beta",
      "collector_number": "161",
      "artist": "Christopher Rush",
      "rarity": "common",
      "image_uri": "https://cards.scryfall.io/..."
    }
  ]
}
```

**Nota:** Este endpoint puede existir ya como `/search` con filtros. Verificar y reusar antes de crear.

---

## 5. Reglas de Negocio — Deckbuilder con DeckCard

### Validación de formato (adaptada al nuevo modelo)

El validador recibe `deck_id`, consulta todos los `DeckCard` del mazo, y valida:

```
deck_cards = GET /decks/{id}/cards (todos, incluyendo sideboard)
main_deck  = [c for c in deck_cards if not c.is_sideboard]
sideboard  = [c for c in deck_cards if c.is_sideboard]

Validaciones:
  - total_cards = SUM(c.quantity for c in main_deck)
  - MIN_DECK_SIZE ≤ total_cards ≤ MAX_DECK_SIZE
  - MAX_COPIES: ninguna carta individual supera el límite del formato
  - BANNED: ninguna carta del mazo está en la ban list del formato
  - COMMANDER: si formato=Commander, deck tiene exactamente un commander_id válido
  - COLOR_IDENTITY: si formato=Commander, todas las cartas están en la identidad del commander
  - SIDEBOARD_SIZE: len(sideboard) ≤ formato.sideboard_size (generalmente 15)
```

### Cálculo de `owned_count` (disponibilidad)

La disponibilidad se calcula por `canonical_name`, no por `catalog_item_id`, porque una carta es "la misma" independientemente de la edición.

```python
def calculate_owned_count(canonical_name: str, quantity_needed: int, user_id: str) -> int:
    """
    Cuenta cuántas copias de esta carta tiene el usuario disponibles
    (no asignadas a otro mazo, en cualquier location).
    """
    available = query(
        LibraryItem
        WHERE canonical_name = catalog_item.canonical_name
          AND library.user_id = user_id
          AND NOT EXISTS (  -- no asignadas a otros deck_cards
              SELECT 1 FROM deck_card
              WHERE library_item.id = ANY(deck_card.assigned_item_ids)
                AND deck_card.deck_id != current_deck_id
          )
    ).count()
    return min(available, quantity_needed)
```

**Nota de performance:** Este cálculo puede ser costoso para mazos grandes. Calcular en batch al listar cartas del mazo, no carta por carta.

---

## 6. Estrategia de Migración

La migración es la parte más delicada porque hay datos existentes en producción (o en dev).

### Paso 1: Crear tabla `deck_card` (aditiva, sin romper nada)

```sql
-- Migración Alembic: create_deck_card_table
CREATE TABLE deck_card (...);
```

### Paso 2: Migrar datos existentes

```sql
-- Para cada LibraryItem con deck_id, crear un DeckCard equivalente
-- Preservar is_sideboard
INSERT INTO deck_card (deck_id, catalog_item_id, quantity, is_sideboard, created_at)
SELECT
    li.deck_id,
    li.catalog_item_id,
    SUM(li.quantity),  -- agregar si hay múltiples registros del mismo catalog_item
    li.is_sideboard,
    MIN(li.created_at)
FROM library_item li
WHERE li.deck_id IS NOT NULL
GROUP BY li.deck_id, li.catalog_item_id, li.is_sideboard;

-- Asignar las copias físicas automáticamente al DeckCard correspondiente
-- (migración best-effort: si el usuario tenía la carta en el mazo, se considera asignada)
UPDATE deck_card dc
SET assigned_item_ids = ARRAY(
    SELECT id FROM library_item li
    WHERE li.deck_id = dc.deck_id
      AND li.catalog_item_id = dc.catalog_item_id
      AND li.is_sideboard = dc.is_sideboard
);
```

### Paso 3: Eliminar columnas de `library_item` (después de validar migración)

```sql
-- Migración separada, ejecutar DESPUÉS de verificar datos migrados
ALTER TABLE library_item DROP COLUMN deck_id;
ALTER TABLE library_item DROP COLUMN is_sideboard;
```

### Paso 4: Actualizar `deck.card_count` y `deck.proxy_count`

```sql
UPDATE deck d SET
    card_count = (
        SELECT COALESCE(SUM(quantity), 0) FROM deck_card WHERE deck_id = d.id AND NOT is_sideboard
    ),
    proxy_count = (
        SELECT COALESCE(SUM(proxy_count_computed), 0) FROM deck_card WHERE deck_id = d.id
    );
-- proxy_count_computed requiere lógica en aplicación, no en SQL __REDACTADO_PASSWORDS__
```

---

## 7. Especificación Flutter — UI/UX

### 7.1 Deck Detail Screen (redesign)

**Tabs:** Main Deck | Sideboard | Proxies

**Tab "Main Deck":**
- Lista de cartas con `CardProxyRow` (ver componente abajo)
- Header: "76 reales · 23 proxies · 99 total"
- FAB: "+" → búsqueda de cartas para agregar
- Tap en carta → editar slot (cambiar cantidad, elegir arte para proxy)

**Tab "Proxies":**
- Solo muestra cartas con `proxy_count > 0`
- Botón prominente: "Generar PDF (23 cartas, 3 páginas)"
- Cada carta tiene botón "Cambiar arte" → VersionPickerSheet

**Tab "Sideboard":**
- Similar a Main Deck, máx 15 cartas

**CardProxyRow (nuevo widget):**
```
[imagen mini] [Llanowar Elves] [G]  ×1  [✅ / ⚠️ proxy]
              [Creature — Elf Druid] [1 disponible]
```
- Verde (✅): `owned_count >= quantity` → real
- Amarillo (⚠️): `proxy_count > 0` → necesita proxy
- Tap → `DeckCardDetailSheet`

### 7.2 DeckCardDetailSheet (nuevo bottom sheet)

Cuando el usuario toca una carta en el mazo:

```
┌─────────────────────────────────────┐
│  [Imagen grande]  Llanowar Elves    │
│                   Creature — Elf    │
│                   {G} · CMC 1       │
│                                     │
│  Cantidad en el mazo: [- 1 +]       │
│  Tipo: [Main deck ▾]                │
│                                     │
│  Estado: ✅ Tenés 2 copias          │
│  Asignado: [Alpha 1993 · Foil ×1]  │
│                                     │
│  [Cambiar arte de proxy ▾]          │
│  [Desasignar copia física]          │
│  [Eliminar del mazo]                │
└─────────────────────────────────────┘
```

### 7.3 CardSearchSheet (para agregar cartas al mazo)

- Reutiliza el buscador existente de la app
- Resultado muestra `owned_count` del usuario
- "Agregar" → crea DeckCard
- Si el usuario ya tiene la carta: asigna automáticamente una copia libre
- Si no: crea como proxy (0 asignadas)

### 7.4 VersionPickerSheet (para elegir arte del proxy)

Cuando el usuario toca "Cambiar arte de proxy":

```
┌─────────────────────────────────────┐
│  Elegí la versión para el proxy     │
│  "Llanowar Elves"                   │
│                                     │
│  [grid de imágenes, cada una con]   │
│  Set name · año · Artista           │
│  [seleccionada tiene borde verde]   │
│                                     │
│  [ Buscar por artista / set... ]    │
│                                     │
│  [Confirmar]                        │
└─────────────────────────────────────┘
```

- Consume `GET /catalog/{id}/versions`
- Guarda en `DeckCard.preferred_print_id`

### 7.5 ProxyGeneratorScreen (nuevo)

Accedido desde:
1. Deck Detail → tab "Proxies" → botón "Generar PDF"
2. Búsqueda de carta / detalle → "Imprimir proxy"
3. Menú global → "Generador de proxies" (modo libre)

**Modo desde mazo:**
```
┌─────────────────────────────────────┐
│  Generar proxies                    │
│  "Commander Elves" — 23 cartas      │
│                                     │
│  [Toggle] Solo proxies (23) / Todo  │
│  [Toggle] Incluir sideboard (15)    │
│  [Toggle] Líneas de corte ✅        │
│  Tamaño: [A4 ▾]                    │
│                                     │
│  Resultado: ~3 páginas A4           │
│                                     │
│  [Preview de primera página]        │
│                                     │
│  [Descargar PDF]  [Compartir PDF]   │
└─────────────────────────────────────┘
```

**Modo libre (desde carta individual):**
```
┌─────────────────────────────────────┐
│  Imprimir proxy                     │
│                                     │
│  [Imagen de la carta]               │
│  "Mana Crypt"                       │
│  Versión: [Eternal Masters ▾]       │
│                                     │
│  Cantidad: [- 1 +]  (máx 9)        │
│                                     │
│  [Descargar PDF]  [Compartir PDF]   │
└─────────────────────────────────────┘
```

---

## 8. Motor PDF — Decisiones Técnicas

### Librería

`fpdf2>=2.7.0` + `Pillow>=10.0.0` en el BFF.

**Por qué fpdf2:** Liviano, sin dependencias externas, soporte nativo para imágenes sin archivos temporales, manejo de bytes en memoria.

**Alternativa descartada: reportlab** — más pesado, licencia dual (LGPL/commercial).

### Layout

```
A4: 210mm × 297mm @ 72dpi interno (unidades mm)

Margen superior: (297 - 3×88) / 2 = 16.5mm
Margen izquierdo: (210 - 3×63) / 2 = 10.5mm
Espacio entre cartas: 0mm (se tocan, las cut lines hacen la separación visual)

Cut lines: líneas de 0.25pt en gris claro (RGB 180,180,180)
  - Horizontales: en Y = margen_superior y Y = margen_superior + N×88
  - Verticales: en X = margen_izquierdo y X = margen_izquierdo + N×63
```

### Caché de imágenes

```python
PROXY_IMAGE_CACHE_DIR = Path("/tmp/proxy_images")

async def get_card_image(catalog_item_id: UUID, image_uri: str) -> bytes:
    cache_path = PROXY_IMAGE_CACHE_DIR / f"{catalog_item_id}.jpg"
    if cache_path.exists():
        return cache_path.read_bytes()
    image_bytes = await download_image(image_uri)
    cache_path.write_bytes(image_bytes)
    return image_bytes
```

- Caché en disco (persistente entre requests del mismo proceso)
- Limpiar caché en `docker compose restart bff` (tmpfs ephemeral)
- Si la imagen no está disponible: insertar placeholder gris con el nombre de la carta

### Concurrencia

Descargar todas las imágenes necesarias en paralelo antes de generar el PDF:

```python
async def generate_proxy_pdf(cards: list[ProxyCard], options: ProxyOptions) -> bytes:
    # Descargar imágenes en paralelo (máx 10 concurrentes)
    semaphore = asyncio.Semaphore(10)
    images = await asyncio.gather(*[
        fetch_image_with_semaphore(card, semaphore) for card in cards
    ])
    # Generar PDF sincrónico (fpdf2 no es async)
    return _build_pdf(images, options)
```

---

## 9. Dependencias Nuevas (requieren aprobación)

| Librería | Versión | Servicio | Motivo |
|----------|---------|----------|--------|
| `fpdf2` | `>=2.7.0` | BFF | Generación del PDF |
| `Pillow` | `>=10.0.0` | BFF | Procesamiento de imágenes para el PDF |

`Pillow` ya existe en OCR. Para el BFF es nueva.

---

## 10. Fuera de Scope

Los siguientes puntos quedan fuera de esta especificación:

| Feature | Motivo |
|---------|--------|
| Dorso de carta en el PDF | Complejidad alta, baja demanda inmediata |
| Soporte multi-cara (DFC, MDFC) | Requiere manejar `card_faces` de Scryfall — Phase 2 |
| Preview del PDF en la app | Flutter PDF rendering es complejo, abrir el archivo es suficiente |
| Compartir deck list en texto (MTGO format) | Útil pero no bloqueante para lanzamiento |
| Precio estimado de cartas | Requiere integración con TCGPlayer/Cardmarket API — Phase 2 |
| Partners / Companion validation | Casos edge del Commander — Phase 2 |
| SvelteKit — UI de deckbuilder y proxies | Prioridad baja; el web es admin |
| Lairen TCG proxies | Sin demanda validada aún |

---

## 11. Decisiones Abiertas (requieren input del usuario)

| # | Pregunta | Opciones | Impacto |
|---|----------|----------|---------|
| 1 | ¿Ejecutar la migración de datos? | Sí (en la nueva migración Alembic) / No (arrancar con tabla vacía) | Preserva mazos existentes del usuario de prueba |
| 2 | ¿Caché de imágenes en disco o en Redis? | Disco (__REDACTADO_PASSWORDS__) / Redis (distribuido, para cuando haya múltiples instancias) | Para 1 instancia, disco es suficiente |
| 3 | ¿Límite de cartas por PDF? | 100 cartas = ~12 páginas (razonable) / Sin límite | Protección contra requests abusivos |
| 4 | ¿Asignación automática de cartas físicas al deck? | Auto (sistema asigna las disponibles) / Manual (usuario elige cuáles) | UX vs control |
| 5 | ¿El PDF se genera on-demand o se guarda? | On-demand (siempre actualizado) / Guardado (cacheable pero puede quedar viejo) | On-demand es más __REDACTADO_PASSWORDS__ |

---

## 12. Plan de Implementación (Chunks)

### Chunk 0 — Migración de base de datos
- Crear tabla `deck_card` (Alembic)
- Migrar datos existentes de `library_item.deck_id` → `deck_card`
- Eliminar columnas `deck_id` e `is_sideboard` de `library_item`
- Tests: verificar integridad de datos post-migración

### Chunk 1 — API DeckCard en Library Service
- Repositorio: CRUD de `DeckCard` con cálculo de `owned_count`
- Endpoints: POST/PATCH/DELETE/GET `/decks/{id}/cards`
- Endpoints de asignación: POST/DELETE `/decks/{id}/cards/{card_id}/assign`
- Tests unitarios y de integración

### Chunk 2 — Deckbuilder adaptado al nuevo modelo
- Validator: consume DeckCard en lugar de LibraryItem con deck_id
- Analyzer: igual
- Suggester: igual
- Tests: regresar todos los tests existentes de deckbuilder

### Chunk 3 — Motor PDF en BFF
- `proxy_service.py`: descarga de imágenes + layout A4/Letter + cut lines
- `POST /proxy/generate`
- `GET /decks/{id}/proxy.pdf`
- `GET /catalog/{id}/versions`
- Tests: mock de imágenes, verificar bytes de PDF

### Chunk 4 — Flutter: Deck Detail redesign
- Nuevo modelo `DeckCard` con freezed
- `DeckCardService`: llamadas a la API nueva
- Deck detail screen: tabs Main/Sideboard/Proxies
- `CardProxyRow`, `DeckCardDetailSheet`, `VersionPickerSheet`

### Chunk 5 — Flutter: Proxy Generator
- `ProxyGeneratorScreen` (modo mazo)
- `ProxyGeneratorScreen` (modo carta individual)
- Descarga y share de PDF desde Flutter

---

*Documento generado para revisión. Sujeto a cambios según decisiones de diseño.*
