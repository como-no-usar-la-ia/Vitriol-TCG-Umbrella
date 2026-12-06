# 3. NATS JetStream (Streams, Subjects y Políticas)

## 3.1 Convenciones de subjects
- Comandos: `cmd.<dominio>.<accion>.v1`
- Eventos: `evt.<dominio>.<hecho>.v1`
- Sistema/observabilidad: `sys.<...>`

## 3.2 Streams propuestos

### Stream: `S_CMD`
- Subjects: `cmd.>`
- Retención: WorkQueue (los mensajes se eliminan al ser ack-eados)
- Uso: solicitudes de trabajo (ingesta, generación de mazos, tareas internas)

### Stream: `S_EVT`
- Subjects: `evt.>`
- Retención: por tiempo y/o límites (ej.: 7 a 30 días)
- Uso: eventos de negocio; permite reprocesos y debugging reciente

### Stream: `S_SYS`
- Subjects: `sys.>`
- Retención: por tiempo corto (ej.: 7 días)
- Uso: estados técnicos (indexación ok/fail, health, métricas internas)

## 3.3 Lista base de subjects (MVP)

### Ingest
- `cmd.ingest.submit.v1`
- `evt.ingest.accepted.v1`
- `evt.ingest.failed.v1`

### Catalog
- `evt.catalog.resolved.v1`
- `evt.catalog.unresolved.v1`
- `evt.catalog.failed.v1`

### Library
- `cmd.library.upsert_item.v1` (opcional; normalmente Library se acciona desde eventos)
- `evt.library.item_added.v1`
- `evt.library.item_updated.v1`
- `evt.library.item_removed.v1`

### Vector
- `evt.vector.indexed.v1`
- `evt.vector.failed.v1`

### Deckbuilder
- `cmd.deck.generate.v1`
- `evt.deck.generated.v1`
- `evt.deck.failed.v1`

## 3.4 Clave de orden (message key)
- Para subjects de Library:
  - `key = tenant_id:user_id` (principal)
- Para indexación y jobs:
  - `key = tenant_id:library_item_id` (si aplica)
  - `key = tenant_id:deck_job_id`

## 3.5 Idempotencia y deduplicación
- En publicación: usar `idempotency_key` y una ventana de deduplicación (según configuración).
- En consumo: mantener un registro de `event_id` procesados por consumer para evitar duplicados.

## 3.6 Reintentos y DLQ
Política recomendada:
- `max_deliver`: 5 a 10 (según criticidad)
- `ack_wait`: definido por el p95 del procesamiento (con margen)
- Al exceder max_deliver:
  - mover a DLQ lógico (subject `dlq.<original_subject>`), o
  - registrar el caso y requerir reproceso manual
Se recomienda DLQ explícita para errores de datos (schema, integridad) y reproceso controlado.

## 3.7 Observabilidad mínima
- Exportar métricas: lag por consumer, redeliveries, acks, DLQ rate.
- Trazabilidad: propagar `correlation_id` y `event_id` en logs.
