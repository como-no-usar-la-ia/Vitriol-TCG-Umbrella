# Mapa de proyecto VitriolTCG (raíz multi-repo)

> Generado por VIT-5 (Paperclip) el 2026-09-28, por inspección directa de la carpeta.
> Fuente de verdad operativa: `01_ARQUITECTURA.md` (servicios) y `02_INFRAESTRUCTURA.md` (infra).

## 1. Qué es esta carpeta

`/home/desarrollador/ProyectoMagicTCG` NO es un repo git: es la raíz física del proyecto VitriolTCG (internamente MTCG, Multi-TCG Card Collection Management). Plataforma para gestionar colecciones de cartas de trading card games (Magic: The Gathering, Lairen TCG), arquitectura event-driven con NATS JetStream, PostgreSQL 16 + pgvector, y 10 microservicios FastAPI.

En Paperclip: 1 company `VitriolTCG`, 1 project `VitriolTCG` cuyo workspace primario apunta a esta carpeta como `non_git_path` (decisión VIT-5, 2026-09-28; sustituye el "1 project por repo" de la decisión D5 de `PAPERCLIP_SETUP.md`).

## 2. Layout de la raíz

| Carpeta / archivo | Qué es |
|---|---|
| `microservices/` | Los 10 servicios FastAPI, cada uno su propio repo git |
| `packages/` | 5 paquetes Python compartidos, cada uno su propio repo git |
| `frontend/` | Web app SvelteKit (Svelte 5, Vite, Capacitor Android), repo git |
| `mobile/` | App Flutter `mtcg_mobile`, repo git |
| `infra/` | Docker Compose (base, servicios, workers, observabilidad, tunnel, test), Nginx, Alembic, dashboards; repo git |
| `ci-templates/` | Templates de CI para GitLab; repo git |
| `docs/` | Documentación de ingeniería (no es repo; `docs/feedback` sí es un repo externo clonado de GitHub) |
| `services/` | Especificación funcional original por microservicio (s01 a s08, dic 2025) |
| `agents/` | Instrucciones para agentes (ej. `DBA_INSTRUCTIONS.md`) |
| `mcp/` | Servidor MCP contra el BFF (client, tools, config) |
| `scripts/` | Scripts sueltos de soporte |
| `00_README.md` a `06_Etapas_Desarrollo.md` | Diseño original (dic 2025): requerimientos, arquitectura, NATS, modelo de datos, pgvector, etapas |
| `CLAUDE.md` | Reglas críticas del proyecto para agentes (ver sección 8) |

## 3. Inventario de repos git (20 `.git` encontrados)

19 repos propios + 1 externo clonado. Grupo GitLab: `vitriol-tcg` en `192.0.2.23` (GitLab VM101, HTTP 80, SSH 22).

| Repo | Rama | Último commit | Remote |
|---|---|---|---|
| microservices/auth | master | 2026-05-04 | GitLab |
| microservices/bff | master | 2026-05-09 | GitLab |
| microservices/catalog | master | 2026-04-22 | GitLab |
| microservices/ingest | master | 2026-04-11 | GitLab |
| microservices/library | master | 2026-05-09 | GitLab |
| microservices/ocr | master | 2026-04-11 | GitLab |
| microservices/rules | master | 2026-04-11 | GitLab |
| microservices/search | master | 2026-04-22 | GitLab |
| microservices/social | master | 2026-06-10 | SIN REMOTE |
| microservices/vector | master | 2026-04-22 | GitLab |
| packages/events | master | 2026-06-10 | GitLab |
| packages/mtcg-common | master | 2026-06-10 | GitLab |
| packages/mtcg-common-security | master | 2026-06-10 | SIN REMOTE |
| packages/mtcg-common-tests | master | 2026-04-11 | GitLab |
| packages/mtcg-nats-common | master | 2026-06-10 | GitLab |
| frontend | master | 2026-03-20 | GitLab |
| infra | master | 2026-05-03 | GitLab |
| mobile | master | 2026-05-09 | GitLab |
| ci-templates | master | 2026-06-10 | GitLab |
| docs/feedback | main | 2026-03-07 | GitHub (usuario-ejemplo/FeebackMTCG), externo |

Pendiente conocido: `social` y `mtcg-common-security` no tienen remote (no hay push de respaldo).

## 4. Microservicios (`microservices/`, todos FastAPI)

| Servicio | Puerto | Propósito |
|---|---|---|
| BFF API Gateway | 8000 | Entrada de clientes: routing, header propagation, orquestación, proxy, WebSocket, SSE |
| Catalog | 8001 | Resolución de nombres de cartas, adaptador Scryfall, CLI de importación |
| Library | 8002 | Fuente de verdad del inventario: colecciones, mazos (deckbuilder), ubicaciones, filtros |
| Ingest | 8003 | Validación y aceptación de batches de cartas (escaneo/importación) |
| Search | 8004 | Búsqueda híbrida (vectorial + keyword) y semántica |
| OCR | 8005 | RapidOCR + OpenCV, extracción multi-región, detección de idioma, condición foil |
| Vector | 8006 | Embeddings (BGE-M3, GLM), indexación pgvector, dim=1024 |
| Rules | 8007 | Validación de formatos, ban lists, restricciones (MTG + Lairen TCG) |
| Auth | 8008 | JWT (HS256/384/512), registro, login, refresh, reset de password, verificación de email |
| Social | 8009 | Features sociales (perfiles de usuario via consumer de eventos) |

Suite de tests reportada en `microservices/DEPLOYMENT.md` (2026-02-20, 6 servicios): 1031/1031 pasando. Instalación de dependencias locales: `microservices/install-deps.sh` o `make install SERVICE=<svc>`.

## 5. Backend event-driven (workers, `infra/docker-compose.workers.yml`)

Patrón outbox: cada servicio escribe `outbox_event` en su misma transacción; un relay publica a NATS.

| Worker | Tipo |
|---|---|
| ingest-outbox-relay | relay outbox a NATS |
| catalog-consumer | consumer NATS |
| catalog-outbox-relay | relay outbox |
| library-consumer | consumer NATS |
| library-outbox-relay | relay outbox |
| social-outbox-relay | relay outbox |
| social-user-profile-consumer | consumer NATS |
| auth-outbox-relay | relay outbox |
| vector-consumer | consumer NATS (indexa embeddings) |

Eventos: envelope estándar (event_id, event_type versionado, correlation_id, idempotency_key), deduplicación por consumer, DLQ tras max_deliver, partition_key `tenant_id:user_id`. Detalle en `03_EVENTOS.md` y `02_Arquitectura_EventDriven.md`.

## 6. Infraestructura (`infra/`)

### Base (`docker-compose.yml`)

| Componente | Puerto | Rol |
|---|---|---|
| PostgreSQL 16 + pgvector | 5432 | Persistencia + búsqueda vectorial |
| NATS JetStream | 4222 / 8222 | Broker de eventos, streams, DLQ |
| Redis 7 Alpine | 6379 | Rate limiting, caché de sesiones |
| Mailpit | (compose) | Email de desarrollo (Auth) |

### Servicios (`docker-compose.services.yml`)

Los 10 microservicios + Nginx (reverse proxy TLS, routing por path: `/api/v1/auth/*` a Auth, resto a BFF) + volúmenes de caché (nginx, HF models).

### Observabilidad (`docker-compose.observability.yml`)

Prometheus, Grafana, Loki, Promtail, Tempo, Alertmanager, cAdvisor, node-exporter, Pyroscope, Uptime Kuma, postgres-exporter. Tracing OpenTelemetry en los 10 servicios. Dashboards bajo `infra/grafana/`.

### Otros

- `docker-compose.tunnel.yml`: cloudflared, expone `test.vitrioltcg.com` sin abrir puertos del router.
- `infra/alembic/`: migraciones de base de datos (regla del proyecto: generar sí, ejecutar requiere permiso).
- `docker-compose.test.yml` + `reset-test-db.sh`: entorno de tests de integración.

## 7. Clientes y paquetes compartidos

| Componente | Stack | Notas |
|---|---|---|
| `frontend/` (mtcg-frontend) | SvelteKit, Svelte 5, Vite, TypeScript, Capacitor (Android) | Web app; `dev.sh` para desarrollo |
| `mobile/` (mtcg_mobile) | Flutter (Android/iOS/web/desktop) | App móvil "Vitriol TCG"; plan de migración en `docs/FLUTTER_MIGRATION_PLAN.md` |
| `packages/mtcg-common` | Python | BaseServiceSettings, BaseDatabaseManager, métricas, modelos |
| `packages/events` | Python (Pydantic v2) | Eventos, comandos, envelopes |
| `packages/mtcg-nats-common` | Python | BaseConsumer, BaseOutboxRelay, repository |
| `packages/mtcg-common-security` | Python | Seguridad compartida (SIN REMOTE) |
| `packages/mtcg-common-tests` | Python | Fixtures para tests de integración NATS |

Los paquetes se instalan como dependencias locales vía `microservices/install-deps.sh` (no copia manual a site-packages).

## 8. Reglas críticas del proyecto (de `CLAUDE.md`)

1. NUNCA escribir en la base de datos (producción ni test) sin permiso explícito: INSERT, UPDATE, DELETE, DROP, TRUNCATE, ALTER incluidos. SELECT libre.
2. Generar migraciones Alembic sí; ejecutarlas contra la DB requiere permiso explícito.
3. NUNCA instalar dependencias nuevas sin permiso explícito.
4. Warnings de compilación, linting y type checking se tratan como errores.
5. Código y comentarios en español; estilo detallado en `CLAUDE.md` y `docs/CODE_STYLE.md`.

## 9. Flujo canónico (resumen)

Alta por escaneo: Cliente a BFF (HTTP), BFF a Ingest (comando NATS), Ingest publica `evt.ingest.accepted`, Catalog resuelve contra catálogo (Scryfall) y publica `evt.catalog.resolved/unresolved`, Library aplica upsert del inventario, Vector Indexer genera embedding a nivel catálogo y publica `evt.vector.indexed`. Búsqueda: Search ejecuta vector search sobre pgvector (catálogo) + join contra biblioteca del usuario en Postgres. Decisiones estructurales: vectorización por `catalog_item` (no por usuario), outbox en todo publicador, HTTP solo para entrada de clientes, queries y admin.
