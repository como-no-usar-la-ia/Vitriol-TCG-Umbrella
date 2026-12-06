# 2. Arquitectura Event-Driven

## 2.1 Principios
- Dominio desacoplado por microservicios.
- Comunicación interna por eventos (NATS JetStream).
- HTTP se usa para:
  - entrada desde clientes (BFF)
  - queries (Search, Deckbuilder)
  - administración/observabilidad

## 2.2 Microservicios
Obligatorios para el MVP:
- BFF / API Gateway
- Ingest Service
- Catalog Service
- Library Service (fuente de verdad del inventario)
- Vector Indexer Service (pgvector)
- Search Service (búsqueda híbrida)
- Deckbuilder Service (primera versión)

Opcionales (recomendados para evolución):
- Rule Engine Service
- Admin/Backoffice UI (para ingestas unresolved y mantenimiento de catálogo)

## 2.3 Flujos principales

### Flujo A: Alta por escaneo/importación
1) Cliente -> BFF (HTTP)
2) BFF -> Ingest (command por NATS)
3) Ingest persiste ingestion + publica `evt.ingest.accepted`
4) Catalog consume, resuelve contra catálogo y publica:
   - `evt.catalog.resolved` o `evt.catalog.unresolved`
5) Library consume `evt.catalog.resolved` y aplica upsert de biblioteca (transacción local)
6) Library publica `evt.library.item_added/updated/removed`
7) Vector Indexer consume cambios de biblioteca:
   - genera documento vectorizable (a nivel de catálogo)
   - genera embedding
   - upsert en pgvector
   - publica `evt.vector.indexed` o `evt.vector.failed`

### Flujo B: Búsqueda semántica “en mi colección”
1) Cliente -> Search (HTTP, query)
2) Search ejecuta:
   - vector search sobre catálogo (pgvector) para obtener `catalog_item_id` candidatos
   - intersección/join contra biblioteca del usuario en Postgres
3) Search devuelve resultados con metadatos y (si corresponde) detalles de posesión del usuario.

### Flujo C: Armado de mazo
1) Cliente -> Deckbuilder (HTTP o command)
2) Deckbuilder valida reglas de formato (si existe Rule Engine)
3) Obtiene pool de candidatos:
   - biblioteca del usuario (obligatorio si `use_only_owned=true`)
   - opcional: candidatos externos del catálogo según constraints
   - semántica: “cartas que cumplan roles” usando pgvector
4) Construye lista final, estadísticas y explicaciones.
5) Publica `evt.deck.generated` (persistencia/historial opcional).

## 2.4 Envelope estándar de eventos

Todos los mensajes de negocio deben respetar este envelope:

- `event_id` (UUID)
- `event_type` (string versionado, ej. `evt.library.item_added.v1`)
- `schema_version` (int)
- `occurred_at` (UTC ISO8601)
- `producer` (service name)
- `tenant_id`
- `user_id` (cuando aplica)
- `correlation_id` (traza end-to-end)
- `idempotency_key` (string estable)
- `payload` (objeto)

Requisito: cada consumer debe registrar deduplicación por `(event_type, event_id)` o por `idempotency_key`.

## 2.5 Patrón Outbox
Servicios que escriben en DB y publican eventos deben implementar Outbox:
- en la misma transacción que cambia el estado, se inserta un registro en `outbox_event`
- un publicador (relay) lee outbox y publica a NATS
- si NATS falla, los eventos quedan pendientes y se reintentan
Esto evita inconsistencias “DB commit OK / publish fail”.

## 2.6 Errores, reintentos y DLQ
- Los consumidores deben usar `ack` explícito.
- Si el procesamiento falla, no se hace ack y el mensaje se reentrega.
- Tras superar `max_deliver`, el evento debe terminar en DLQ o quedar marcado para intervención manual (según política elegida).

## 2.7 Claves de orden y particionado lógico
Para inventario y operaciones sensibles al orden:
- `partition_key = tenant_id:user_id` (o `user_id` si no hay multi-tenant)
Esto preserva secuencia lógica de cambios de biblioteca por usuario.

## 2.8 Vectorización: decisión estructural
- Se vectoriza por `catalog_item` (global), no por `library_item`.
- Para “mi colección” se filtra por join en Postgres.
- Justificación: evita crecimiento explosivo (vectores por usuario).
