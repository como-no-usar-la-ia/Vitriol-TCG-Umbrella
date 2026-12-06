# 6. Etapas del desarrollo

**Estado actual:** 2026-02-06
**Etapa activa:** Stage 1 - MVP Library (5/7 servicios completados) + Observabilidad ✅

---

## Etapa 0 - Fundaciones (infra y contratos) ✅ COMPLETADO
Entregables:
- Repos por microservicio y convenciones de naming.
- Especificación del envelope de eventos y schemas v1.
- NATS JetStream:
  - streams `S_CMD`, `S_EVT`, `S_SYS`
  - consumers base y política de DLQ
- Postgres:
  - migraciones base para catálogo/biblioteca/outbox
- Observabilidad mínima: logs estructurados + correlation_id.

Criterio de salida:
- Publicación/consumo de un evento de prueba end-to-end con outbox.

**Estado:** ✅ COMPLETADO (2026-01-27)
- NATS JetStream configurado con streams S_CMD, S_EVT, S_SYS, S_DLQ
- PostgreSQL con esquema base (18 tablas)
- Paquete mtcg-events con schemas Pydantic
- Outbox pattern implementado en Catalog y Library services

---

## Etapa 1 - MVP Biblioteca (sin AI) ✅ COMPLETADO

**Progreso:** 5/5 servicios completados (100%) + Observabilidad ✅ + Frontend Móvil Fase 2 ✅

### ✅ Observabilidad - COMPLETADO (2026-02-06)
- **Stack implementado:**
  - Prometheus: Recolección y almacenamiento de métricas
  - Loki: Centralización de logs
  - Grafana: Dashboards y visualización
  - cAdvisor: Métricas de contenedores Docker
  - Node Exporter: Métricas de hardware del host
- **Módulos compartidos en mtcg-common:**
  - `mtcg_common/metrics.py`: Métricas Prometheus estándar
  - `mtcg_common/logging.py`: Logging estructurado con structlog
  - `mtcg_common/db_metrics.py`: Placeholder para métricas DB (futuro)
- **Métricas por servicio:**
  - `http_requests_total`: Contador de requests HTTP
  - `http_request_duration_seconds`: Histograma de latencia
  - `http_requests_in_progress`: Gauge de requests en progreso
  - `service_info`: Metadata del servicio
- **Dashboards:**
  - MTCG Overview en Grafana con métricas de apps, infraestructura y hardware
- **Documentación:** `docs/observabilidad.md`

### ✅ Catalog Service - COMPLETADO (2026-01-28)
- **Features implementadas:**
  - Importación desde Scryfall (~24k cartas)
  - Búsqueda con pg_trgm
  - HTTP API: `/catalog/import`, `/catalog/items`, `/catalog/resolve`
  - NATS integration (consumer, outbox relay, resolution service)
  - CLI: `catalog-service serve`, `import-catalog`, `search`
- **Tests:** 74/74 passing (100%)
- **Documentación:** 8 archivos de documentación

### ✅ Library Service - COMPLETADO (2026-01-28)
- **Features implementadas:**
  - HTTP API completa: `/library/items`, `/library/locations`
  - Locations API con CRUD completo (8 endpoints)
  - Advanced filters: set_code, colors, price range
  - Observability: `/health`, `/metrics`, rate limiting
  - NATS integration (consumer, DLQ consumer, outbox relay)
  - Idempotencia con tabla processed_event
- **Tests:** 79/79 passing (100%)
- **Documentación:** 9 archivos de documentación

### ✅ Ingest Service - COMPLETADO (2026-02-06)
- Aceptar payload + evidencias de cartas escaneadas
- Validar formato de imágenes
- Publicar eventos `evt.ingest.accepted.v1`
- **Tests:** 43 (42 passing, 1 known failure)
- Observabilidad: Prometheus + structlog

### ✅ Search Service - COMPLETADO (2026-02-06)
- Búsqueda tradicional sin semántica
- Filtros por game, set, colors, type, etc.
- Integración con catálogo y biblioteca
- Full-text search con pg_trgm
- **Tests:** 36/36 passing (100%)
- Observabilidad: Prometheus + structlog

### ✅ BFF API Gateway - COMPLETADO (2026-02-06)
- API unificada para agregar y listar biblioteca
- Authentication & authorization (JWT)
- Rate limiting & request routing
- Aggregation & batching endpoints
- WebSocket support
- **Tests:** 627 (626 passing, 1 skip)
- Observabilidad: Prometheus + structlog

Criterio de salida:
- Un usuario puede cargar cartas y ver su biblioteca consistente.

## Etapa 2 - Vectorización y búsqueda semántica (catálogo) ⏳ PENDIENTE
Entregables:
- Vector Indexer (embeddings + pgvector).
- Search híbrido:
  - semántica global
  - semántica "en mi colección" por join
- Métricas de latencia y calidad básica (top-K razonable).

Criterio de salida:
- Consultas por contexto/sinergia devuelven resultados coherentes y filtrables.

**Estado:** No iniciado

---

## Etapa 3 - Deckbuilder v1 ⏳ PENDIENTE
Entregables:
- Deckbuilder Service con:
  - armado por reglas mínimas (tamaño, formato)
  - roles básicos (ramp/removal/draw/etc) por heurísticas
  - explicaciones por carta
- Historial de mazos (opcional) y export (texto/CSV).
- **Tokens __REDACTADO_AUTH__s por mazo:** Análisis de `oracle_text` para detectar cartas que generan tokens/fichas y listar qué tokens necesita el mazo. Multi-TCG (inglés: "create...token", español: "crea...ficha", etc.).

Criterio de salida:
- Un usuario puede pedir un mazo con restricciones y obtener una lista usable.

**Estado:** No iniciado

---

## Etapa 4 - Multi-TCG sólido + Backoffice ⏳ PENDIENTE
Entregables:
- Game adapters (normalización por juego).
- Rule Engine (formatos y bans por juego).
- Backoffice para `catalog.unresolved` y mantenimiento.
- Importadores por juego.

Criterio de salida:
- Agregar un juego nuevo requiere mínimo cambio (adapter + schemas + reglas).

**Estado:** No iniciado

---

## Etapa 5 - Optimización y escalado ⏳ PENDIENTE
Entregables:
- Cache y tuning de consultas.
- Particionado/optimización de tablas grandes en biblioteca.
- Estrategias avanzadas de ranking y reranking.
- Evolución a vector DB dedicado (Qdrant) si se justifica por tráfico.

**Estado:** No iniciado

---

## Resumen de Progreso Global

| Etapa | Estado | Servicios | Completado |
|-------|--------|-----------|------------|
| **Etapa 0** | ✅ Completo | Infra + Eventos | 100% |
| **Etapa 1** | ✅ Completo | 5 servicios + Observabilidad | 100% |
| **Etapa 2** | ⏳ Pendiente | 2 servicios | 0% |
| **Etapa 3** | ⏳ Pendiente | 1 servicio | 0% |
| **Etapa 4** | ⏳ Pendiente | 3 componentes | 0% |
| **Etapa 5** | ⏳ Pendiente | Optimización | 0% |

**Proyecto general:** ~20% completado

**Próximos pasos inmediatos:**
1. ~~Implementar Ingest Service~~ ✅ Completado
2. ~~Implementar Search Service~~ ✅ Completado
3. ~~Implementar BFF API Gateway~~ ✅ Completado
4. **Vector Indexer Service** (Stage 2) - Próximo objetivo

**Análisis técnico:** Ver `FASE_1_ANALISIS_COMPLETO.md` para análisis detallado de:
- Código duplicado (4.4% - 500 líneas)
- Tests con falsos positivos (23 identificados)
- Normalización de base de datos (6 tablas duplicadas)

---

## Frontend Móvil (SvelteKit + Capacitor)

**Estado:** Fase 2 de 6 completada (Auth + Dashboard + Búsqueda) | Última actualización: 2026-02-08

| Fase | Descripción | Estado |
|------|-------------|--------|
| Fase 0 | Setup del proyecto | ✅ Completado |
| Fase 1 | Auth + Layout Base | ✅ Completado |
| Fase 2 | Dashboard + Búsqueda | ✅ Completado |
| Fase 3 | CRUD Colección | ⏳ Pendiente |
| Fase 4 | Ubicaciones | ⏳ Pendiente |
| Fase 5 | Polish y Features | ⏳ Pendiente |
| Fase 6 | Features Avanzados | ⏳ Pendiente |

**Implementación actual:**
- Login/registro con JWT
- Búsqueda de cartas con autocomplete
- Bottom navigation (5 tabs)
- Configuración Android: IP `10.0.2.2` (ADB special IP)

**Configuración para desarrollo:**
```typescript
// frontend/capacitor.config.ts
server: {
  url: 'http://10.0.2.2:5173',  // IP especial ADB → localhost del host
  androidScheme: 'https',
  cleartext: true
}
```

**Para producción:**
- Eliminar `server.url` para usar assets compilados
- Configurar URL real del API del BFF
- Deshabilitar `allowMixedContent`

**Plan completo:** [`docs/PLAN_FRONTEND_MOBILE.md`](./docs/PLAN_FRONTEND_MOBILE.md)
