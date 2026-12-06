# 1. Requerimientos

## 1.1 Requerimientos funcionales

### A) Multi-juego (multi-TCG)
- El sistema debe soportar múltiples juegos (ej.: MTG, Pokémon, Yu-Gi-Oh!, etc.).
- El catálogo debe admitir atributos comunes y atributos específicos por juego.
- Las reglas de formato (tamaños, bans, restricciones) deben ser configurables por juego/formato.

### B) Ingesta (escaneo / importación)
- El cliente debe poder crear un “ingreso” (ingestion) a partir de:
  - escaneo + formulario
  - importación masiva (CSV / decklist / pegado de texto)
- El sistema debe almacenar evidencia mínima de la ingesta (payload, hash, referencias a imagen si aplica).
- Debe existir un estado de ingesta: accepted / resolved / unresolved / failed.

### C) Catálogo global
- Mantener un catálogo normalizado por juego:
  - identidad estable (`catalog_item_id`)
  - campos comunes (nombre canónico, set, texto, etc.)
  - `attributes` extensible (JSONB) para campos específicos de cada juego
- Resolver duplicados y reimpresiones con un criterio explícito (por set + collector_number o equivalente).
- Integración con fuentes externas es opcional, pero el catálogo debe poder poblarse por dumps o APIs.

### D) Biblioteca del usuario
- CRUD de biblioteca (agregar/actualizar/eliminar copias).
- Diferenciar “catálogo” vs “copia del usuario”.
- Manejar cantidad, idioma, foil, condición, ubicación, tags y notas.
- Auditoría de cambios por usuario.

### E) Vectorización y búsqueda semántica
- Vectorización debe hacerse a nivel de catálogo (global), no por usuario.
- Búsqueda debe ser híbrida:
  - semántica (embedding)
  - filtros estructurados (juego, set, tipo, atributos)
  - y, cuando se busca “en mi colección”, intersección con biblioteca del usuario.
- El sistema debe permitir búsqueda por “contexto/sinergia” basada en texto y atributos.

### F) Deckbuilding / automatización
- El usuario debe poder solicitar armado de mazos/listas con restricciones:
  - juego + formato + objetivo + constraints (presupuesto, colores, estilo, etc.)
  - usar solo cartas propias o permitir sugerencias externas
- La respuesta debe incluir explicación por selección (razones y rol dentro del mazo).

## 1.2 Requerimientos no funcionales

### A) Consistencia
- Se acepta consistencia eventual para:
  - indexación vectorial
  - cálculo de sinergias y deckbuilding
- Operaciones de biblioteca deben ser consistentes dentro del servicio Library (transacción local).

### B) Idempotencia
- Todos los consumidores de eventos deben ser idempotentes.
- Todos los comandos externos deben aceptar `idempotency_key`.
- Toda escritura en vector store debe ser upsert por clave estable.

### C) Resiliencia
- Reintentos con backoff.
- Cola de errores (DLQ) y procedimientos de re-proceso.
- Patrón Outbox en servicios con DB para garantizar publicación eventual.

### D) Observabilidad
- Logging estructurado.
- Tracing distribuido por `correlation_id`.
- Métricas por stream/consumer: lag, retries, DLQ, latencias.

### E) Seguridad
- Autenticación: JWT/OAuth2.
- Autorización por usuario y/o tenant.
- Protección de datos: TLS en tránsito; retención y borrado bajo políticas claras.

### F) Escalabilidad
- Escalado horizontal por consumer groups/consumidores paralelos.
- La clave de orden para inventario debe preservar secuencia por usuario.
