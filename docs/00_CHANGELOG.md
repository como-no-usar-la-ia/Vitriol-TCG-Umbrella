# Changelog

All notable changes to the Multi-TCG Card Collection Management System will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [Unreleased]

### Importación de Colecciones (CSV/XLSX) — 2026-03-07

#### Added

**Library Service**
- `POST /library/items/batch`: nuevo endpoint para insertar múltiples items en una sola llamada. Procesa cada item independientemente — errores individuales no abortan el lote. Devuelve `{created, skipped, errors}`.

**BFF API Gateway**
- `POST /library/import/preview`: recibe un archivo CSV o XLSX como multipart, detecta automáticamente columnas (aliases en ES/EN), retorna muestra de 5 filas + mapeo detectado. Límite: 1000 filas.
- `POST /library/import/start` (202): inicia procesamiento background con `asyncio.create_task()`. Resuelve nombres de cartas via Search Service, inserta en lotes de 50 via Library batch. Retorna `{job_id, status, total}`.
- `GET /library/import/{job_id}/status`: consulta estado de un job de importación. Solo el usuario dueño puede consultarlo.
- Progreso en tiempo real via WebSocket: mensajes tipo `{"type": "import_progress", "job_id": "...", "processed": N, ...}`
- Job store en memoria (`import_service._import_jobs`) — no persistente, se pierde al reiniciar.
- Dependencia `openpyxl>=3.1.0` agregada para parseo XLSX.

**Flutter Mobile**
- Modelos freezed: `ImportPreview`, `ImportStartResponse`, `ImportJobStatus` (`lib/models/import.dart`).
- `ImportService`: `previewFile()` (multipart), `startImport()`, `getStatus()` (`lib/services/import_service.dart`).
- `ImportNotifier` (wizard state machine): 6 estados — `file → mapping → destination → progress → done/error`, WebSocket para progreso en tiempo real + polling fallback manual.
- `ImportScreen`: wizard 3 pasos (elegir archivo → mapear columnas → destino) + pantalla de progreso con `LinearProgressIndicator` + resumen final.
- Dependencias agregadas a `pubspec.yaml`: `file_picker: ^6.1.1`, `web_socket_channel: ^3.0.0`.
- Ruta `/import` registrada en `app_router.dart`.
- Entrada "Importar colección" agregada al `AppDrawer` (bajo Buscar).

#### Tests
- `microservices/bff/tests/test_import_routes.py`: 11 tests (preview CSV, detección de aliases, límite de filas, start job, status, seguridad 403/404).

---

### Flutter Mobile

#### Added - 2026-02-26
- **CardImageViewer**: Modal reutilizable para ver cartas con zoom/pinch
  - Integrado en: search_screen, item_card, collection_item_screen, scan_result_sheet, quick_add_form, item_form_sheet
  - Muestra nombre, set code, rareza cuando disponible
- **Cámara de escaneo optimizada**:
  - `ResolutionPreset.max` para máxima calidad OCR
  - Auto-focus con punto central + botón de refocus manual
  - Heurística para seleccionar cámara principal (sensorOrientation=90, ID más bajo)
  - Orientación portrait bloqueada durante escaneo
  - Aspect ratio correcto sin estirar (LayoutBuilder + FittedBox)
- **Location detail**: Ahora muestra mazos + items sueltos
- **DeckService.getDecks()**: Nuevo parámetro `locationId` para filtrar

#### Fixed - 2026-02-26
- **CollectionPrinting**: Campos `setName` y `rarity` ahora nullable (corrige error con cartas Lairen)

#### Known Issues - 2026-02-26
- Enfoque de cámara puede no ser óptimo en todos los dispositivos
- Preview vs captura puede tener discrepancia menor de framing

### Vector Indexer - Doc Optimization

#### Changed - 2026-02-23
- **VectorIndexer.build_document() simplification**: Refactored to focus on semantic content only
  - **Removed**: translated names (`printed_name_{es,fr,it,pt,de}`), keyword translations, rarity, set_code
  - **Kept**: type_line, mana_cost, oracle_text, colors, power/toughness
  - **Rationale**: Maximizes signal-to-noise for E5 multilingual embeddings; name search via `/search/by-translated-name` instead
- **Junk card filtering**: Added robust filtering to prevent ads, decklists, blank cards from polluting search
  - `_JUNK_TYPE_LINES` frozenset: rejects `{"Card", "Card // Card", "Stickers", "Emblem // Card"}`
  - `MIN_DOC_LENGTH = 50`: eliminates embeddings from very __REDACTADO_INTERNAL_API_SECRET__ doc_text (too generic)
  - `_has_semantic_content()`: single point of filtering logic
- **Index tracking fixes**: Corrected offset tracking for skipped items in `index_all()`
  - Issue: skipped cards (without semantic content) reappeared in `get_unindexed_items()`, causing infinite loops
  - Fix: `total_skipped` counter to advance offset past non-indexable cards
- **Database cleanup**: Removed stale/junk embeddings and re-indexed gaps
  - Deleted: 5,871 embeddings (1,990 junk initial, 3,284 old-format with rarity/set, 103 junk type_line)
  - Re-indexed: 2,998 missing cards (cartas faltantes)
  - Final state: ~35,000 clean embeddings
- **Tests updated**: Added 4 new tests for junk/__REDACTADO_INTERNAL_API_SECRET__ doc_text filtering
  - Total: 24/24 tests passing (was 20/20)
- **Search quality verification**: Confirmed good English query results (Anger, Fervor for "haste synergy")
  - Known limitation: Spanish queries preferentially match Spanish Lairen cards (E5 language affinity). Mitigated via `game_id` filtering in UI.
- **Documentation**: Updated VECTOR_INDEXER.md with new architecture and limitations

### Infrastructure

#### Changed - 2026-02-20
- **Credentials sync**: Reverted `.env` to development credentials for local development
  - `POSTGRES_PASSWORD=__REDACTADO_CLAVE_EN_DATABASE_URL__`, `REDIS_PASSWORD=__REDACTADO_REDIS_PASSWORD__`, etc.
- **Catalog re-import**: Restored full catalog after DB recreation
  - MTG: 112,527 cards from Scryfall
  - Lairen: 921 cards from JSON file
  - Created `lairen` game entry in database
- **Test fixtures**: Fixed INSERT statements in library tests to include `is_active`, `created_at`, `updated_at`
- **BFF /readiness endpoint (#9 INFRA_MEJORAS)**: Implemented real health checks
  - Checks Redis connectivity with PING command
  - Checks downstream services (catalog, library, search, vector) via HTTP GET /health
  - Returns detailed status with latency information
  - Returns 503 if critical services (catalog, library) are unhealthy
- **Catalog /health endpoint**: Added health check endpoint for catalog service
- **NATS setup health gate (#10 INFRA_MEJORAS)**: Added stream verification
  - Script now verifies all required streams (S_CMD, S_EVT, S_SYS, S_DLQ) exist after creation
  - Returns exit code 1 if any stream is missing, preventing workers from starting with incomplete NATS setup
- **NATS separation for tests (#6 INFRA_MEJORAS)**: Implemented isolated NATS instance for tests
  - Created `docker-compose.test.yml` with separate NATS on port 4223
  - Added `make test-infra`, `make test-infra-down`, `make test-integration` targets
  - Updated all test conftest.py files to use `TEST_NATS_URL` environment variable
  - Prevents test flakiness caused by real workers consuming test messages
- **Integration tests fixes**: Fixed test isolation issues
  - **Tenant codes**: Changed from shared `"integration-test"` to unique codes per service:
    - Library: `"library-integration-test"`
    - Ingest: `"ingest-integration-test"`
    - Catalog: Uses UUID-based codes (already unique)
  - **Catalog conftest DB URL**: Changed default from `mtcg` to `mtcg_test` to match `.env.test`
  - **Catalog test session**: Fixed `test_complete_ingestion_flow` to use `integration_db_session` instead of production `async_session_maker()` for verification
  - **Makefile test-integration**: Fixed to use `bash -c` wrapper for `.env.test` sourcing
  - **Result**: All 37 integration tests now pass consistently (`make test-integration`)

#### Changed - 2026-02-19
- **Alembic Option A implementation**: DB recreated from SQLAlchemy models
  - New initial migration `2fc13b966c44_initial_schema_from_models.py` generated from models
  - Database `mtcg` dropped and recreated from Alembic migrations
  - Extensions added: `uuid-ossp`, `vector`, `pg_trgm`
- **OutboxPoison model**: Added `original_id` column to track original outbox event
- **mtcg_nats_common**: Fixed `move_to_poison()` SQL to include all required columns
- **Integration tests**: Fixed tenant/ingestion/catalog_item INSERT statements to match current schema
  - Catalog: `conftest.py`, `test_nats_real.py`
  - Library: `conftest.py`, `test_nats_real.py`, `test_real_database_workflow.py`

---

## [0.2.0] - 2026-02-07

### Stage 1 - MVP Library ✅ COMPLETADO

#### Added

**Todos los servicios de Stage 1 están completados y en producción:**

**Catalog Service** ✅
- Scryfall API client con rate limiting (75ms delay)
- Importación masiva desde Scryfall (~24k cartas MTG)
- Normalización a esquema unificado de cartas
- Búsqueda difusa con pg_trgm
- HTTP API: `/catalog/items`, `/catalog/resolve`, `/catalog/search`
- CLI: `catalog-service serve`, `import-catalog`, `search`, `consumer`, `outbox-relay`, `dlq-consumer`
- Integración NATS con Outbox pattern
- Consumer para `evt.ingest.accepted.v1`
- Publisher para `evt.catalog.resolved.v1`, `evt.catalog.unresolved.v1`, `evt.catalog.failed.v1`
- DLQ Consumer para monitoreo de cola de mensajes fallidos
- Procesamiento idempotente de eventos con tabla `processed_event`
- **103 tests** (100% passing - ✅ tests de integración NATS corregidos)

**Library Service** ✅
- HTTP API con validación de tenant_id
- Locations API: `/library/locations` CRUD completo
- Filtros avanzados: set_code, colors (MTG), price range
- Observabilidad: `/health`, `/metrics` (Prometheus), rate limiting por tenant
- NATS Consumer para `evt.catalog.resolved.v1`
- NATS DLQ Consumer para monitoreo de DLQ
- Outbox Relay para publicación confiable de eventos
- Procesamiento idempotente de eventos
- Aislamiento de datos multi-tenant
- **97 tests** (93 passing, 4 failing - tests de integración NATS)
- CLI: `library-service serve`, `consumer`, `outbox-relay`, `dlq-consumer`

**Search Service** ✅
- Búsqueda full-text con pg_trgm
- Filtros: game, set, colors, type, subtype, rarity, CMC
- Autocompletar de términos de búsqueda
- Endpoint de metadatos para obtener filtros disponibles
- **36 tests** (100% passing)
- CLI: `search-service serve`, `search`

**Ingest Service** ✅
- Aceptación de payloads de cartas escaneadas
- Validación de formato de imágenes
- Publicación de eventos `evt.ingest.accepted.v1`
- Integración con base de datos para persistencia
- Outbox Relay para eventos
- DLQ Consumer
- **43 tests** (42 passing, 1 failing - test de integración NATS)
- CLI: `ingest-service serve`, `consumer`, `outbox-relay`, `dlq-consumer`, `health`

**BFF API Gateway** ✅
- API unificada para todos los servicios backend
- Autenticación JWT (access tokens, refresh tokens)
- Rate limiting (por tenant, por usuario, por IP)
- Endpoints de aggregation y batching
- Streaming endpoint (`/library/items/stream`) con NDJSON/SSE
- WebSocket support para actualizaciones en tiempo real
- Middleware de autenticación con rutas excluidas
- Tests de integración con Library y Catalog Service reales
- **718 tests** (718 passing, 0 skip, 0 failed) ✅
- CLI: `bff-service serve`

**Observabilidad** ✅ (NUEVO - 2026-02-06)
- Stack completo de observabilidad implementado:
  - **Prometheus** (port 9090): Recolección y almacenamiento de métricas
  - **Loki** (port 3100): Centralización de logs
  - **Grafana** (port 3000): Dashboards y visualización
  - **cAdvisor** (port 8080): Métricas de contenedores Docker
  - **Node Exporter** (port 9100): Métricas de hardware
- Módulos compartidos en `mtcg-common`:
  - `mtcg_common/metrics.py`: Métricas Prometheus estándar
  - `mtcg_common/logging.py`: Logging estructurado con structlog
  - `mtcg_common/db_metrics.py`: Placeholder para métricas DB (futuro)
- Métricas HTTP por servicio:
  - `http_requests_total`: Contador de requests
  - `http_request_duration_seconds`: Histograma de latencia
  - `http_requests_in_progress`: Gauge de requests en progreso
  - `service_info`: Metadata del servicio
- Documentación: `docs/observabilidad.md`

**Shared Packages**
- `mtcg-common`: Configuración base, DB, métricas, logging
- `mtcg-events`: Schemas de eventos Pydantic
- `mtcg-nats-common`: Cliente NATS reutilizable
- `mtcg-common-tests`: Fixtures de tests compartidos

**Tests**
- **993 tests totales** en 5 servicios
- ~97% passing rate (984 passing, 9 failed)
- Tests de integración con PostgreSQL real
- Tests de integración con NATS real
- Tests de integración BFF con servicios reales
- Estado actual por servicio:
  - Catalog: 103/103 ✅
  - Library: 93/97 (4 failed - NATS integration)
  - Ingest: 42/43 (1 failed - NATS integration)
  - Search: 36/36 ✅
  - BFF: 718/718 ✅

#### Fixed (2026-02-07)

**Library Service - Bugs en creación de items**
- Corregido `upsert_item()` en `repository.py`: faltaba asignar `condition_enum` al crear `LibraryItem`, causando violación NOT NULL → HTTP 500
- Corregido `POST /library/items` en `routes.py`: `catalog_card_id` ahora se usa directamente como UUID cuando es válido, en lugar de derivar siempre via UUID v5 (que no coincidía con los IDs reales de `catalog_item`)

**BFF API Gateway - Route ordering y streaming tests**
- Corregido orden de rutas: `/library/items/stream` movido ANTES de `/library/items/{item_id}` para evitar que el path parameter capture "stream" como `item_id`
- Implementados 4 tests de streaming endpoint usando `httpx.AsyncClient` + `ASGITransport` (reemplaza `pytest.skip("TestClient streaming limitations")`)

**BFF API Gateway - Integration tests**
- Corregido `test_library_delete_item`: campo `catalog_item_id` → `catalog_card_id` (nombre incorrecto causaba 422)
- Corregido `test_library_update_item`: método HTTP `PUT` → `PATCH` (la ruta usa `@router.patch`)
- Corregido `test_library_location_stats`: assertions actualizadas (`item_count`/`total_value` → `total_items`/`total_cards`)
- Corregido fixture `test_library_item`: búsqueda robusta de cartas en catálogo (múltiples nombres como fallback)
- Corregido fixture `test_library_location`: nombre único con UUID suffix para evitar conflictos 409

**Archivos modificados:**
- `microservices/library/src/library_service/db/repository.py` - Agregado `condition_enum=condition`
- `microservices/library/src/library_service/api/routes.py` - UUID resolution para `catalog_card_id`
- `microservices/bff/src/bff_service/api/routes/library.py` - Reordenamiento de rutas streaming
- `microservices/bff/tests/test_streaming.py` - 4 streaming tests implementados
- `microservices/bff/tests/integration/conftest.py` - Fixtures robustos
- `microservices/bff/tests/integration/test_library_service.py` - Correcciones de campo, método y assertions
- **Resultado BFF**: 718/718 tests passing (antes 629 passing, 1 failed, 88 skip → reducido a 9 skip → 0 skip)

**Catalog Service - Tests de Integración NATS**
- Corregido `test_handler_processes_ingest_event`: Usar `ProcessedEventRepository` en lugar de modelo ORM inexistente
- Corregido `test_complete_ingestion_flow`: Crear función helper `create_ingestion_items_for_batch()` para popular datos de prueba
- Corregido `test_high_throughput_handler_processing`: Mock retorna `ResolvedCardInfo` (Pydantic) en lugar de dict
- Corregido `test_publish_and_consume_event`: Usar API correcta de NATS JetStream `pull_subscribe(subject, durable, stream)`
- **Resultado**: 103/103 tests passing (antes 99/99 con 4 failed)

**Archivos modificados:**
- `microservices/catalog/tests/integration/test_nats_real.py`
  - Agregada función helper `create_ingestion_items_for_batch()`
  - Corregido uso de `ProcessedEventRepository`
  - Corregido API de `pull_subscribe()` de NATS JetStream
  - Corregido factory de sesión para que sea síncrono
  - Agregada verificación por `event_id` para evitar mensajes de tests anteriores

#### Infrastructure

- Docker Compose con:
  - PostgreSQL 16 + pgvector
  - NATS JetStream 2.10
  - Prometheus, Loki, Grafana, cAdvisor, Node Exporter
- Configuración de observabilidad lista para producción
- Health checks en todos los servicios
- Métricas Prometheus expuestas en `/metrics`

#### Documentation

- Guía completa de observabilidad: `docs/observabilidad.md`
- Documentación de infraestructura actualizada: `infra/README.md`
- Plan de desarrollo actualizado: `06_Etapas_Desarrollo.md`
- Documentación específica por servicio:
  - Catalog: 8 documentos
  - Library: 5 documentos
  - Search: 3 documentos
  - Ingest: 4 documentos
  - BFF: 11 documentos

#### Changed

- **Migración a Prometheus**: Todos los servicios ahora usan `prometheus_client` en lugar de métricas custom
- **Logging estructurado**: Reemplazo de logging básico por `structlog` con formato JSON
- **Estandarización**: Módulos compartidos para métricas y logging

---

## [0.1.0] - 2026-01-15

### Stage 0 - Foundation ✅ COMPLETADO

#### Added

**Project Structure**
- Arquitectura de microservicios especificada
- Patrones de comunicación event-driven
- Documentación de microservicios para 7 servicios
- Diseño de esquema de base de datos con 18 tablas

**Event Schemas**
- Paquete Python `mtcg-events` con modelos Pydantic
- Event envelope estándar (event_id, event_type, schema_version, etc.)
- Command events: `cmd.<domain>.<action>.v1`
- Business events: `evt.<domain>.fact>.v1`
- System events: `sys.<...>`

**Infrastructure**
- Docker Compose setup
- PostgreSQL 16 con pgvector
- NATS Server 2.10 con JetStream
- NATS Monitor UI
- Health check endpoints

**Catalog Service (MVP)**
- HTTP API para gestión de cartas
- Integración con Scryfall
- Modelos de base de datos (Game, CatalogItem, CatalogItemExternalId)
- Comandos CLI
- 39 tests unitarios

**Documentation**
- 01_ARQUITECTURA.md - Arquitectura del sistema
- 02_INFRAESTRUCTURA.md - Guía de infraestructura
- 03_EVENTOS.md - Esquemas de eventos
- 04_GUIA_RAPIDA.md - Guía rápida
- 05_ESQUEMA_BD.md - Esquema de base de datos

---

## Version Naming Convention

This project uses a modified version of Semantic Versioning:

- **MAJOR**: Cambios breaking a API o esquemas de eventos
- **MINOR**: Nuevas features, microservicios, o etapas
- **PATCH**: Bug fixes, documentación, tests

### Stages as Milestones

Las etapas representan hitos principales del proyecto:

- **Stage 0**: Foundation ✅
- **Stage 1**: MVP Library ✅
- **Stage 2**: Vector Search ⏳ Próximo
- **Stage 3**: Deckbuilder v1
- **Stage 4**: Multi-TCG Support
- **Stage 5**: Scale & Optimization

---

## Upcoming Releases

### [0.3.0] - Stage 2: Vector Search (Próximo)

**Features planeadas:**
- Vector Indexer Service (embeddings + pgvector)
- Búsqueda semántica global
- Búsqueda híbrida (semántica + full-text)
- Métricas de latencia y calidad de búsqueda

---

## References

- [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
- [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
- [How to Write a Changelog](https://github.com/Stebbens/changelog-template)
