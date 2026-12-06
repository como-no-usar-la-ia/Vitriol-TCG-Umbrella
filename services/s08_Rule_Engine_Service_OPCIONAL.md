# Rule Engine Service (Opcional)

## Propósito
Centraliza reglas por juego/formato: tamaños, restricciones, bans, legalidad. Provee API para validar decks y sugerir correcciones.

## API (HTTP)
- GET /rules/{game}/{format}
- POST /rules/validate-deck

## Eventos consumidos (NATS)
- evt.catalog.updated.v1 (futuro)

## Eventos producidos (NATS)
- No necesario en MVP.

## Datos que administra (fuente de verdad)
- Reglas por formato (tablas o archivos versionados)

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
Separar reglas del deckbuilder simplifica multi-juego y evita duplicación.
