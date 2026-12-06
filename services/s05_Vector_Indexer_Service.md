# Vector Indexer Service (pgvector)

## Propósito
Genera embeddings para items del catálogo (global) y mantiene el índice en pgvector. Se activa por eventos de biblioteca o por cambios de catálogo.

## API (HTTP)
- POST /admin/reindex (reindex por lote)
- GET /admin/index/status

## Eventos consumidos (NATS)
- evt.library.item_added.v1
- evt.library.item_updated.v1
- evt.catalog.resolved.v1 (opcional, si querés indexar por catálogo al poblar)

## Eventos producidos (NATS)
- evt.vector.indexed.v1
- evt.vector.failed.v1

## Datos que administra (fuente de verdad)
- Tabla catalog_embedding (o schema dedicado)

## Reglas de idempotencia y consistencia
- Todas las operaciones externas deben aceptar `idempotency_key`.
- En consumo de eventos, deduplicar por `event_id` y/o `idempotency_key`.
- Los cambios de estado deben persistirse antes de publicar eventos (Outbox).

## Manejo de errores
- Errores transitorios: reintentos por redelivery (sin ack).
- Errores de datos: enviar a DLQ / marcar caso para intervención.
- Registrar `correlation_id` y `event_id` en logs.

## Seguridad
- Autenticación: JWT/OAuth2 validado en BFF; el servicio puede revalidar si se expone directamente.
- Autorización: siempre filtrar por `tenant_id` y `user_id` en queries.

## Notas operativas
Vectorización global: 1 embedding por catalog_item (por versión). No generar embeddings por usuario.
