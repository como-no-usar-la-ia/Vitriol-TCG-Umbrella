# 4. Modelo de Datos (PostgreSQL)

Este esquema es lógico. La implementación final puede dividirse por schema o por bases separadas por microservicio.

## 4.1 Tablas base

### `game`
- `id` UUID PK
- `code` text unique (ej.: mtg)
- `name` text
- `is_active` bool

### `game_format`
- `id` UUID PK
- `game_id` FK
- `code` text (ej.: commander)
- `ruleset_version` text/int
- `constraints` jsonb

### `game_attribute_schema` (opcional)
- `game_id` FK
- `schema_version` int
- `json_schema` jsonb

## 4.2 Catálogo

### `catalog_item`
- `id` UUID PK
- `game_id` FK
- `canonical_name` text (index)
- `set_code` text (index)
- `collector_number` text (index)
- `rarity` text
- `type_line` text
- `oracle_text` text
- `attributes` jsonb (campos específicos por juego)
- timestamps

Índices recomendados:
- unique `(game_id, set_code, collector_number)` si aplica al juego
- index `(game_id, canonical_name)`
- GIN sobre `attributes` si vas a filtrar por keys/values

### `catalog_item_external_id`
- `id` UUID PK
- `catalog_item_id` FK
- `source` text
- `external_id` text
Unique `(source, external_id)`

## 4.3 Biblioteca

### `user_library`
- `id` UUID PK
- `tenant_id` text/uuid
- `user_id` text/uuid
Unique `(tenant_id, user_id)`

### `library_item`
- `id` UUID PK
- `library_id` FK
- `catalog_item_id` FK
- `quantity` int
- `condition` text
- `language` text
- `is_foil` bool
- `location_id` FK nullable
- `tags` text[] (o tabla normalizada)
- `notes` text
- timestamps

Unique sugerida (definir “misma pila”):
- `(library_id, catalog_item_id, condition, language, is_foil, location_id)`

Índice clave para consultas:
- `(library_id, catalog_item_id)`

### `library_location`
- `id` UUID PK
- `library_id` FK
- `name` text
- `meta` jsonb

### `library_item_audit`
- `id` UUID PK
- `library_item_id` UUID
- `action` text
- `delta` jsonb
- `actor_user_id`
- `occurred_at`

## 4.4 Ingesta

### `ingestion`
- `id` UUID PK
- `tenant_id`, `user_id`
- `game_id`
- `source` text
- `raw_payload` jsonb
- `image_ref` text (obj storage key)
- `status` text
- `correlation_id` text
- timestamps

## 4.5 Outbox (por servicio)
Cada servicio persistente mantiene su propia outbox.

### `outbox_event`
- `id` UUID PK
- `occurred_at` timestamptz
- `topic` text
- `key` text
- `payload` jsonb
- `published_at` timestamptz nullable
- `retry_count` int
- `last_error` text

## 4.6 Embeddings en pgvector (catálogo global)

### `catalog_embedding`
- `catalog_item_id` UUID PK (1:1 por versión, o PK compuesto)
- `embedding` vector
- `embedding_model` text
- `embedding_version` int
- `doc_text` text (opcional, para debugging)
- `filters` jsonb (ej.: set_code, colors, types, etc.)
- `updated_at` timestamptz

Índices recomendados:
- índice ANN (HNSW o IVFFlat) sobre `embedding`
- GIN sobre `filters` si se usa filtro estructurado dentro de Postgres
