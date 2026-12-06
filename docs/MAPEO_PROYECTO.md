# MAPEO_PROYECTO — VitriolTCG (ProyectoMagicTCG)

> Generado por VIT-6 (Paperclip, agente DBA) el 2026-09-28 por inspección directa de la raíz multi-repo.
> Path runtime del agente: `/workspace/desarrollosPersonales/ProyectoMagicTCG` (vista Notebook: `/home/desarrollador/workspace/desarrollosPersonales/ProyectoMagicTCG`).
> Docs de soporte: `docs/MAPA_PROYECTO.md` (visión general VIT-5), `01_ARQUITECTURA.md`, `02_INFRAESTRUCTURA.md`, `03_EVENTOS.md`, `docs/environment-variables.md`, `.claude/manifest.yaml`.

## Índice

1. [Inventario de repos](#1-inventario-de-repos)
2. [Microservicios](#2-microservicios)
3. [Infraestructura](#3-infraestructura)
4. [Mobile y Frontend](#4-mobile-y-frontend)
5. [Grafo de dependencias repo→repo](#5-grafo-de-dependencias-repo-repo)
6. [Notas DBA (esquema y migraciones)](#6-notas-dba-esquema-y-migraciones)

---

## 1. Inventario de repos

19 repos propios, cada uno su propio git (la raíz NO es repo). Grupo GitLab `vitriol-tcg` en `192.0.2.23` (GitLab VM101, SSH 22). Pendiente conocido: `social` y `mtcg-common-security` sin remote.

| Repo | Propósito | Stack | Remote | Último commit |
|---|---|---|---|---|
| microservices/auth | Autenticación JWT, registro/login, refresh, reset, verificación email | Python 3.11, FastAPI, SQLAlchemy async, asyncpg | GitLab | 2026-05-04 |
| microservices/bff | API Gateway: routing, propagación de headers, orquestación, proxy, WebSocket/SSE | Python, FastAPI, httpx | GitLab | 2026-05-09 |
| microservices/catalog | Catálogo de cartas, resolución por Scryfall, fuzzy search, CLI importación | Python, FastAPI, SQLAlchemy, pgvector | GitLab | 2026-04-22 |
| microservices/ingest | Ingesta por lotes: CSV/XLSX, validación, comando a NATS | Python, FastAPI, SQLAlchemy | GitLab | 2026-04-11 |
| microservices/library | Inventario del usuario: colecciones, ubicaciones, mazos, deckbuilder | Python, FastAPI, SQLAlchemy | GitLab | 2026-05-09 |
| microservices/ocr | OCR de cartas: RapidOCR + Tesseract dual engine, multilingüe, foil | Python, FastAPI, OpenCV, RapidOCR, pytesseract | GitLab | 2026-04-11 |
| microservices/rules | Rule engine: formatos, ban lists, caché Redis, sync Scryfall | Python, FastAPI, Redis | GitLab | 2026-04-11 |
| microservices/search | Búsqueda full-text: filtros, autocomplete, nombres traducidos | Python, FastAPI, SQLAlchemy | GitLab | 2026-04-22 |
| microservices/social | Features sociales: amistades, invite codes, visibilidad de contenido | Python, FastAPI, SQLAlchemy | SIN REMOTE | 2026-06-10 |
| microservices/vector | Búsqueda semántica: embeddings BGE-M3/GLM, pgvector, dim 1024 | Python, FastAPI, sentence-transformers, pgvector | GitLab | 2026-04-22 |
| packages/events | Esquemas de eventos (Pydantic v2): envelopes, comandos, eventos v1 | Python, Pydantic v2 | GitLab | 2026-06-10 |
| packages/mtcg-common | Base compartida: BaseServiceSettings, BaseDatabaseManager, métricas | Python | GitLab | 2026-06-10 |
| packages/mtcg-common-security | Seguridad compartida (JWT verification) | Python | SIN REMOTE | 2026-06-10 |
| packages/mtcg-common-tests | Fixtures para tests de integración NATS (puerto 4223) | Python, pytest | GitLab | 2026-04-11 |
| packages/mtcg-nats-common | BaseConsumer, BaseOutboxRelay, repositorio outbox | Python, nats-py | GitLab | 2026-06-10 |
| frontend | Web app (mtcg-frontend) | SvelteKit, Svelte 5, Vite, TS, Capacitor 8 (Android) | GitLab | 2026-03-20 |
| mobile | App móvil (mtcg_mobile, "Vitriol TCG") | Flutter (Android/iOS/web/desktop) | GitLab | 2026-05-09 |
| infra | Docker Compose (base, servicios, workers, observabilidad, tunnel, test, deploy), Nginx, Alembic, dashboards Grafana | Docker, Alembic, Prometheus/Grafana/Loki/Tempo | GitLab | 2026-05-03 |
| ci-templates | Templates CI/CD GitLab: `templates/{infra,microservice,package}.yml` | GitLab CI YAML | GitLab | 2026-06-10 |

Fechas verificadas con `git log -1 --format=%cs` sobre cada repo (2026-09-28).

Otros elementos de la raíz (no repos): `docs/` (ingeniería), `services/` (spec funcional s01-s08, dic 2025), `agents/` (instrucciones para agentes IA), `mcp/` (servidor MCP contra el BFF), `scripts/` (soporte), `00_README.md` a `06_Etapas_Desarrollo.md` (diseño original), `CLAUDE.md` (reglas del proyecto).

---

## 2. Microservicios

Todos Python/FastAPI, config con pydantic-settings (heredan `BaseServiceSettings` de mtcg-common), misma DB Postgres 16 (`mtcg` en dev), NATS JetStream para eventos (streams `S_CMD`/`S_EVT`/`S_SYS`/`S_DLQ`), patrón outbox en los publicadores (ingest, catalog, library, auth, social). Instalación: `microservices/install-deps.sh <svc>` (instala packages locales en modo editable antes del servicio).

| Servicio | Puerto | Framework | DB | Consumer NATS (topic → stream) | Outbox / publica |
|---|---|---|---|---|---|
| auth | 8008 | FastAPI | Postgres (auth_user, auth_refresh_token, auth_one_time_token, auth_audit_log) | — | outbox: evt.auth.user_updated.v1 |
| bff | 8000 | FastAPI | Postgres (solo audit_log) | WebSocketBroadcastConsumer: evt.library.item_added/updated/removed, location_created/updated/removed, evt.catalog.resolved, evt.ingest.accepted (S_EVT) → retransmite a clientes WS | — |
| catalog | 8001 | FastAPI | Postgres (catalog_item, catalog_item_external_id, catalog_embedding) | evt.ingest.accepted.v1 (S_EVT); DLQ: dlq.evt.ingest.accepted.v1 (S_DLQ) | outbox: evt.catalog.resolved/unresolved/failed.v1 |
| ingest | 8003 | FastAPI | Postgres (ingestion, ingestion_item) | — | outbox: evt.ingest.accepted/failed.v1; cmd.ingest.submit.v1 |
| library | 8002 | FastAPI | Postgres (user_library, library_location, library_item, library_item_audit, deck, deck_card) | evt.catalog.resolved.v1 (S_EVT); DLQ: dlq.evt.catalog.resolved.v1 | outbox: evt.library.item_added/updated/removed, location_created/updated/removed; evt.deck.generated/failed.v1 |
| search | 8004 | FastAPI | Postgres (lectura de library/catalog) | — | — |
| ocr | 8005 | FastAPI | SIN DB (stateless, solo API) | — | — |
| vector | 8006 | FastAPI | Postgres (catalog_embedding, pgvector HNSW) | evt.catalog.resolved.v1 (S_EVT) | — (evt.vector.indexed/failed.v1 definidos en packages/events, sin publisher en código) |
| rules | 8007 | FastAPI | Postgres (rule_game, rule_format, rule_format_constraint, rule_banned_card, rule_card_limit) + Redis caché | — | — |
| social | 8009 | FastAPI | Postgres (social_friendship, social_invite_code, social_user_profile_cache) | evt.auth.user_updated.v1 (S_EVT) → UPSERT social_user_profile_cache | outbox: evt.social.friendship_request_sent/accepted/removed, user_blocked.v1 |

Deps locales por servicio (pyproject): auth y social → mtcg-common, mtcg-common-security, mtcg-events; catalog, ingest, library, search, vector → mtcg-common + mtcg-events; ocr y rules → mtcg-common; bff no declara packages locales en pyproject. Todos los servicios con NATS usan mtcg-nats-common (BaseConsumer/BaseOutboxRelay), instalado en modo editable por install-deps.sh junto con mtcg-common, mtcg-events y mtcg-common-tests.

Envelope estándar de eventos (packages/events): event_id, event_type versionado (.v1), correlation_id, idempotency_key; deduplicación por consumer y DLQ tras max_deliver; partition_key `tenant_id:user_id`.

HTTP interno (del manifest + config.py): BFF → los otros 9 (BFF_*_SERVICE_URL, por nombre Docker en compose); library → rules (LIBRARY_RULES_SERVICE_URL, validación de formato/ban list sin fallback local). Nginx rutea además por path: `/api/v1/auth/*` directo a auth, `/api/v1/ocr/` y resto `/api/` a BFF, `/api/v1/ws/` a BFF (WebSocket).

---

## 3. Infraestructura (`infra/`, repo git)

| Compose | Qué levanta | Puertos publicados |
|---|---|---|
| docker-compose.yml (base) | PostgreSQL 16 + pgvector (pgvector/pgvector:pg16), NATS 2.10 JetStream, Redis 7 Alpine, Mailpit | 5432, 4222/8222, host 6380→6379, 1025/8025 |
| docker-compose.services.yml | Los 10 microservicios (8000-8009, hot-reload montando código) + nginx + volúmenes nginx-cache, nginx-logs, vector-hf-cache | 8000-8009 |
| docker-compose.workers.yml | ingest-outbox-relay, catalog-consumer, catalog-outbox-relay, library-consumer, library-outbox-relay, social-outbox-relay, social-user-profile-consumer, auth-outbox-relay, vector-consumer | sin puertos |
| docker-compose.observability.yml | Prometheus, Grafana, Loki, Promtail, Tempo, Alertmanager, cAdvisor, node-exporter, Pyroscope, Uptime Kuma, postgres-exporter (+ volumes de datos) | según stack |
| docker-compose.tunnel.yml | cloudflared → `test.vitrioltcg.com` → http://bff:8000 (credenciales en `infra/tunnel/`, setup `make tunnel-create`) | 443 externo vía CF |
| docker-compose.test.yml | nats-test (4223) + nats-test-setup: NATS aislado para tests de integración | 4223 |
| docker-compose.deploy.yml | Los 10 servicios con imágenes de registro `${REGISTRY}/vitriol-tcg/*` (deploy prod vía CI) | — |
| docker-compose.override.yml | Intencionalmente vacío (comentario); perfiles workers/observability/all opcionales | — |

Volúmenes persistentes: postgres-data (DB), nats-data, nginx-cache, nginx-logs, vector-hf-cache, grafana-data, loki-data, tempo-data, alertmanager-data, pyroscope-data, uptime-kuma-data, nats-test-data. Red única `mtcg-network` (bridge).

Alembic (`infra/alembic/`): 20 migraciones (20260219 → 20260502), única fuente de verdad del esquema. Targets del Makefile: `alembic-upgrade`, `alembic-upgrade-test` (DB mtcg_test), `alembic-revision MSG=`, `make test-integration` (levanta NATS 4223), `make backup/restore`, `make dev/full/demo/obs/tunnel-up`, `make clean` (destructivo).

nginx (reverse proxy TLS): routing por path — `/api/v1/auth/` → auth_backend; `/api/v1/ocr/` y `/api/` → bff_backend; `/api/v1/ws/` → bff (WebSocket); `/` → bff; /health y /metrics → bff.

Variables de entorno raíz (`.env.example`, 92 claves): DATABASE_URL, NATS_URL/NATS_URL_DOCKER, REDIS_URL, POSTGRES_*, per-service BFF_*_SERVICE_URL, JWT (BFF_JWT_*), pools DB (DB_POOL_SIZE...), rate limiting BFF, tuning outbox/consumer/DLQ por servicio (INGEST_*, LIBRARY_*), CATALOG_SCRYFALL_*, SEARCH_*, GF_SECURITY_* (Grafana). Detalle por variable en `docs/environment-variables.md`.

---

## 4. Mobile y Frontend

### mobile/ (Flutter, "Vitriol TCG")

Base URL: `lib/core/config/app_config.dart` — `String.fromEnvironment('API_BASE_URL', defaultValue: 'https://vitrioltcg.com/api/v1')` (se sobreescribe con `--dart-define=API_BASE_URL=...`).

Rutas API consumidas: `/auth/{register,login,logout,refresh,me,profile,change-password,devices,forgot-password}`, `/games`, `/games/{id}/formats`, `/library/items` (CRUD), `/library/locations` (CRUD), `/library/stats`, `/library/import/preview`, `/library/import/start`, `/decks`, `/decks/{id}`, `/search/{semantic,hybrid,my-collection,names,versions,by-set}`, `/ocr/{extract,health}`.

Rutas internas (GoRouter): /login, /register, /forgot-password, /onboarding, / (home), /collection, /decks, /import, /scan, /search, /locations, /profile (+change-password, devices).

### frontend/ (SvelteKit, mtcg-frontend)

API: `src/lib/config.ts` — `PUBLIC_API_URL` (default `/api/v1` relativo, mismo origen via nginx; `.env.production` apunta a ngrok durante demos). `PUBLIC_APP_VERSION` para versionado.

Rutas API consumidas (`src/lib/api/*.ts` + componentes): `/auth/{register,login,logout,forgot-password,reset-password,verify-email,me}`, `/games`, `/games/{id}/formats`, `/decks` (CRUD + /stats), `/library/items` (CRUD), `/library/locations` (CRUD + /items), `/library/stats`, `/search/semantic`, `/search/my-collection`, `/ocr/{extract,health}`.

Capacitor 8 para Android (capacitor.config.ts). `dev.sh` para entorno local.

---

## 5. Grafo de dependencias repo→repo

```text
                 ┌──────────────┐
                 │ mtcg-common  │ (BaseServiceSettings, BaseDatabaseManager, métricas)
                 └──────┬───────┘
        ┌──────────┬───┴──────┬─────────┬────────┬────────┬────────┬───────┐
        ▼          ▼          ▼         ▼        ▼        ▼        ▼       ▼
       auth       bff      catalog   ingest   library  search    ocr    rules  vector  social
                 (todos los microservicios importan mtcg-common vía BaseServiceSettings)

  ┌───────────────┐   lo importan (pyproject): auth, catalog, ingest,
  │ mtcg-events   │   library, search, vector, social
  └───────────────┘

  ┌──────────────────┐  lo usan (BaseConsumer/BaseOutboxRelay): catalog,
  │ mtcg-nats-common │  library, social, vector, ingest (relay), auth (relay)
  └──────────────────┘  (bff tiene consumer WS custom)

  ┌──────────────────────┐  lo importan: auth, social
  │ mtcg-common-security │
  └──────────────────────┘

  ┌────────────────────┐  lo usan: tests de integración (NATS 4223)
  │ mtcg-common-tests  │
  └────────────────────┘

  infra ──builds/imágenes──► 10 servicios + nginx ──monta──► packages/* (build context PKGS)
  ci-templates ──include──► .gitlab-ci.yml de cada repo (infra, microservicios, packages)
  frontend ──HTTP──► nginx/BFF (/api/v1)
  mobile ──HTTP──► nginx/BFF (/api/v1)   [vitrioltcg.com o --dart-define]
  mcp/ ──HTTP──► BFF (servidor MCP)
```

En tiempo de ejecución (no código): BFF → HTTP → 9 servicios; library → HTTP → rules; catalog ← HTTP ← Scryfall; vector → HuggingFace (modelos BGE-M3, caché vector-hf-cache); auth → SMTP (Mailpit en dev).

Eventos NATS (producer → consumer):

```text
ingest  --evt.ingest.accepted.v1-->      catalog (S_EVT)
ingest  --evt.ingest.failed.v1-->        (S_EVT, sin consumer de código)
catalog --evt.catalog.resolved.v1-->     library, vector (S_EVT)
catalog --evt.catalog.unresolved/failed.v1--> (S_EVT)
library --evt.library.item_*.v1-->       search (S_EVT, indexación)
library --evt.library.location_*.v1-->   bff WS (S_EVT)
library --evt.deck.generated/failed.v1-->(S_EVT, solo paquete events)
auth    --evt.auth.user_updated.v1-->    social → social_user_profile_cache (S_EVT)
social  --evt.social.*.v1-->             (S_EVT, futuras notificaciones)
vector  --evt.vector.indexed/failed.v1--> (S_EVT: definidos en packages/events, sin publisher ni consumer en código)
ingest  --cmd.ingest.submit.v1-->        (S_CMD)
DLQ: dlq.<subject> en S_DLQ (catalog y library tienen DLQ consumer)
```

Nota: library→search en el manifest declara consumers ["search"] para evt.library.item_*, pero search no tiene directorio nats/ ni BaseConsumer (es API síncrona). La indexación de search se espera vía proyección directa de Postgres o consumer futuro; es una divergencia manifest vs código a confirmar con el dueño de search.

---

## 5b. manifest vs código — divergencias detectadas

| # | Tema | manifest.yaml | Código real | Severidad |
|---|---|---|---|---|
| 1 | Consumers de evt.library.item_*.v1 | search | search no tiene nats/ (sin consumer); BFF sí escucha estos topics para WS | Media |
| 2 | Eventos evt.library.location_*.v1 | no listados | publicados por library (location_created/updated/removed.v1), consumidos por BFF WS | Baja |
| 3 | evt.deck.generated/failed.v1 | no listados | definidos en packages/events, sin producer/consumer activo en código de servicios | Baja |
| 4 | bff has_nats_consumer | false | bff/nats/consumer.py WebSocketBroadcastConsumer escucha 8 topics de S_EVT | Media |
| 5 | Deps search | — | search pyproject depende de mtcg-common + mtcg-events (aunque no consume eventos aún) | Informativa |
| 6 | Patrón required `class .+Consumer.*BaseConsumer` en nats/consumer.py | exigiría BaseConsumer | BFF WebSocketBroadcastConsumer es custom (no extiende BaseConsumer) | Informativa |

---

## 6. Notas DBA (esquema y migraciones)

- 20 migraciones en `infra/alembic/versions/` (dic 2025→mayo 2026), naming AAAAMMDD_HHMM_hash_slug.
- Tablas (fuente: migraciones, única verdad): tenant, auth_user, auth_refresh_token, auth_one_time_token, auth_audit_log, catalog_item, catalog_embedding, catalog_item_external_id, ingestion, ingestion_item, user_library, library_location, library_item, library_item_audit, deck, deck_card, game, game_format, rule_format_constraint, rule_banned_card, rule_card_limit, social_friendship, social_invite_code, social_user_profile_cache, outbox_event_unified, outbox_poison_unified, processed_event_unified, audit_log.
- Extensión unaccent agregada por migración 20260225. Índice HNSW en catalog_embedding (20260317).
- `catalog_embedding` tiene modelo duplicado en catalog y vector (mismo __tablename__, distinta definición de servicio); es compartida por diseño (lectura de ambos), pero cualquier cambio de columnas debe coordinarse entre ambos repos.
- social_user_profile_cache se alimenta por consumer de evt.auth.user_updated.v1 (UPSERT), no por escritura directa de auth.
- Regla de DBA: SELECT/EXPLAIN libre; escribir o ejecutar migraciones exige permiso explícito del board. Generación de migraciones permitida.

---

## Pendientes de auditoría detectados durante el mapeo (informativo)

1. `social` y `mtcg-common-security` sin remote git: no hay push de respaldo (riesgo de pérdida). Ya conocido en MAPA_PROYECTO.md.
2. Cambios sin commit: ocr (9 archivos), mobile (7), infra (6), auth (1). Revisar si son trabajo en progreso antes de cualquier branch nueva.
3. Manifest `.claude/manifest.yaml` desactualizado en consumers de events (ver tabla de divergencias) — candidato a issue de manifest-sync.
4. `evt.vector.indexed/failed.v1` y `evt.deck.generated/failed.v1` definidos en packages/events sin publisher activo en código; `evt.library.location_*.v1` publicados pero no listados en `contracts.dependencies` del manifest (candidato a manifest-sync).
