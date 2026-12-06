# Ingest Service

## Propósito
Recibe ingestas (escaneo/formulario/import). Persiste evidencia mínima y emite evento de aceptación para iniciar normalización.

## API (HTTP)
- POST /internal/ingest (opcional si BFF envía directo por HTTP)
- GET /ingestion/{id} (estado)

## Eventos consumidos (NATS)
- cmd.ingest.submit.v1

## Eventos producidos (NATS)
- evt.ingest.accepted.v1
- evt.ingest.failed.v1

## Datos que administra (fuente de verdad)
- Tabla ingestion (evidencia + estado)
- Outbox propia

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
No resolver catálogo aquí. Este servicio debe ser liviano y confiable.
