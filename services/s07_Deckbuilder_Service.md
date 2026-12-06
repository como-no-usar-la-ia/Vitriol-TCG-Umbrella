# Deckbuilder Service

## Propósito
Construye mazos/listas bajo reglas y constraints. Usa biblioteca, catálogo y búsqueda semántica para seleccionar cartas.

## API (HTTP)
- POST /deck/generate (síncrono para MVP)
- POST /deck/generate-async (opcional)
- GET /deck/jobs/{id} (si asíncrono)

## Eventos consumidos (NATS)
- cmd.deck.generate.v1 (si se implementa asíncrono)
- evt.library.item_added/updated/removed.v1 (opcional; para precomputar pools)

## Eventos producidos (NATS)
- evt.deck.generated.v1 (si asíncrono o si se desea auditoría)
- evt.deck.failed.v1

## Datos que administra (fuente de verdad)
- Historial de decks (opcional): deck_job, deck_result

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
Primer versión: heurísticas + reglas mínimas. Evolución: reranking y sinergias más complejas.
