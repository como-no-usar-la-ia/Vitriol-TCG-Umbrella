# BFF / API Gateway

## Propósito
Punto de entrada del cliente. Enforce de auth, rate limiting, validación de payloads y traducción a comandos/eventos. No almacena estado de negocio.

## API (HTTP)
- POST /ingest (escaneo/import) -> dispara cmd.ingest.submit.v1
- GET /library (lista biblioteca del usuario) -> proxy a Library/Search según caso
- POST /deck/generate -> dispara cmd.deck.generate.v1 o llama HTTP a Deckbuilder
- GET /search -> proxy a Search Service

## Eventos consumidos (NATS)
- evt.deck.generated.v1 (si la generación es asíncrona)
- evt.deck.failed.v1 (si asíncrona)

## Eventos producidos (NATS)
- cmd.ingest.submit.v1
- cmd.deck.generate.v1

## Datos que administra (fuente de verdad)
- No aplica (stateless).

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
Escala horizontal __REDACTADO_PASSWORDS__. Mantener validaciones de esquema y compatibilidad de versiones en el borde.
