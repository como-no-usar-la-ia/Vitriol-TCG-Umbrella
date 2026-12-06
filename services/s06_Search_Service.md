# Search Service

## Propósito
API de consultas: filtros estructurados, semántica (pgvector) y resultados sobre catálogo o sobre la colección del usuario.

## API (HTTP)
- GET /search/catalog?q=...&filters=...
- GET /search/library?q=...&user_id=...&filters=...
- GET /search/synergy?seed=... (opcional; recomendaciones por contexto)

## Eventos consumidos (NATS)
- evt.vector.indexed.v1 (opcional, para cache invalidation)

## Eventos producidos (NATS)
- No produce eventos de negocio en el MVP (solo respuestas HTTP).

## Datos que administra (fuente de verdad)
- No es fuente de verdad; consume Postgres (catalog+library) y pgvector.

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
Implementar consultas híbridas: vector top-K en catálogo + join con library_item para 'solo mis cartas'.
