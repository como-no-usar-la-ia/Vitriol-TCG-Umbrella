# .claude/architecture.md
# Mapa de abstracciones reutilizables del proyecto Vitriol TCG.
# El agente lee esto ANTES de crear código nuevo para evitar duplicación.

# Generado por discover-project — 2026-04-01
# NO es una enciclopedia del codebase. Es una checklist de "esto ya existe, usalo".

## Patrones base

| Patrón | Ubicación | Cuándo usar |
|--------|-----------|-------------|
| `BaseConsumer` | `packages/mtcg-nats-common/src/.../consumer.py` | Todo consumer NATS JetStream (durable, ACK explícito). Subclasses: `UserProfileConsumer` (social) — escucha `evt.auth.user_updated.v1`, UPSERT en `social_user_profile_cache` |
| `BaseOutboxRelay` | `packages/mtcg-nats-common/src/.../outbox_relay.py` | Todo publicador de eventos vía outbox (ingest, catalog, library, social, auth). Subclasses: `SocialOutboxRelay` (`social/nats/publisher.py`), `AuthOutboxRelay` (`auth/src/auth_service/nats/publisher.py`) |
| `BaseOutboxRepository` | `packages/mtcg-nats-common/src/.../repository.py` | Acceso a la tabla outbox en cada servicio |
| `BaseServiceSettings` | `packages/mtcg-common/src/mtcg_common/config.py` | Config de cualquier microservicio (extiende con prefijo propio) |
| `BaseDatabaseManager` | `packages/mtcg-common/src/mtcg_common/database.py` | Engine + session factory async (SQLAlchemy) |
| `EventEnvelope` | `packages/events/src/mtcg_events/envelope.py` | Wrapper estándar para publicar eventos (con correlation_id, idempotency_key) |
| `BusinessEventEnvelope` | `packages/events/src/mtcg_events/envelope.py` | Variante para eventos de dominio (usa en producers) |
| `NATSMessageTracker` | `packages/mtcg-common/src/mtcg_common/nats_metrics.py` | Context manager para métricas Prometheus de NATS |
| `BaseServiceClient` | `microservices/bff/src/bff_service/services/base_client.py` | HTTP client inter-servicio desde BFF (retry, error mapping, headers) |
| `AuthUser`, `Tenant` | `packages/mtcg-common/src/mtcg_common/db/models.py` | Modelo de usuario y tenant compartido. Auth, Social, BFF, Library lo importan de aquí |
| `JWTService` | `packages/mtcg-common-security/src/mtcg_common_security/jwt.py` | Creación/validación JWT (HS256/384/512). Access + Refresh tokens. Constructor desacoplado: recibe `secret_key`, `algorithm`, expiraciones — sin acoplarse a `get_settings()`. Consumido por auth, bff y social vía shim local con `get_jwt_service()` que inyecta config local. Excepciones tipadas: `InvalidTokenError`, `ExpiredTokenError`, `WrongTokenTypeError` |
| `PasswordService` | `microservices/auth/src/auth_service/security/password.py` | bcrypt hash/verify/needs_rehash. Compartido entre Auth y cualquier servicio que necesite verificar passwords |
| `AuthRateLimiter` | `microservices/auth/src/auth_service/security/auth_rate_limit.py` | Rate limiting por IP y email para endpoints de auth. Estado en memoria (TODO: migrar a Redis) |
| `get_trusted_client_ip` | `microservices/auth/src/auth_service/security/trusted_ip.py` | Resolución de IP real via X-Forwarded-For con CIDRs confiables. Usado por rate limiter y audit |
| `AuthRepository` | `microservices/auth/src/auth_service/db/repository.py` | Data access layer para auth: users, refresh tokens, one-time tokens, audit. Inyecta AsyncSession, NO maneja commit/rollback |
| `AuthService` | `microservices/auth/src/auth_service/services/auth_service.py` | Lógica de negocio auth: registro, login, refresh, logout, password. Usa AuthRepository para queries |
| ASGI JWT middleware | `microservices/auth/src/auth_service/api/middleware/auth.py` | JWT validation como ASGI puro (NO BaseHTTPMiddleware). Escribe en `scope["state"]` para propagar a dependencies. Skip paths con exact match para `/` |
| `GameQueryExtractor` | `microservices/bff/src/bff_service/services/extractors/base.py` | Protocolo para extractores de filtros de búsqueda por juego. Implementaciones: `MTGQueryExtractor` (extractors/mtg.py), `LairenQueryExtractor` (extractors/lairen.py). Usar al agregar soporte de búsqueda para un nuevo juego. |

## Estructura de módulos

### Microservicio Python estándar

```
microservices/<servicio>/
├── pyproject.toml             # Deps + CLI entry point: [project.scripts]
├── requirements.txt           # Pip requirements
├── .venv/                     # Virtualenv del servicio (NO compartido)
├── src/<service_name>/
│   ├── main.py                # CLI entry point (Click groups: serve, consumer, outbox-relay)
│   ├── config.py              # Settings(BaseServiceSettings), prefijo SERVICE_
│   ├── database.py            # DatabaseManager(BaseDatabaseManager)
│   ├── api/
│   │   ├── routes.py          # FastAPI router (GET/POST/PUT/DELETE)
│   │   ├── schemas.py         # Pydantic Request/Response models
│   │   └── dependencies.py    # DI: get_session, get_current_user, RequestContext
│   ├── db/
│   │   ├── models.py          # SQLAlchemy ORM models
│   │   └── repository.py      # Data access layer (async, session injected)
│   ├── nats/                  # Solo servicios con NATS
│   │   ├── consumer.py        # Consumer(BaseConsumer)
│   │   ├── handlers.py        # Lógica de procesamiento de mensajes
│   │   └── publisher.py       # OutboxRelay(BaseOutboxRelay)
│   └── services/
│       ├── <domain>.py        # Lógica de negocio (NO endpoints, NO DB directo)
│       ├── <service>_client.py # Cliente HTTP a otro servicio (extiende BaseServiceClient)
│       └── extractors/        # BFF: extractores de filtros de búsqueda por juego (GameQueryExtractor)
│           ├── base.py        # Protocolo GameQueryExtractor
│           ├── mtg.py         # MTGQueryExtractor
│           └── lairen.py      # LairenQueryExtractor
└── tests/
    ├── conftest.py             # Fixtures de mtcg-common-tests + overrides locales
    └── test_<módulo>.py
```

### Packages compartidos

```
packages/<pkg>/
├── pyproject.toml             # Dependencias del paquete
├── .venv/
└── src/<pkg_name>/
    └── __init__.py            # Exports públicos del paquete
```

### Frontend SvelteKit

```
frontend/
├── src/
│   ├── lib/
│   │   ├── components/        # Componentes Svelte reutilizables
│   │   ├── stores/            # Svelte stores (estado global)
│   │   └── api/               # Clientes HTTP al BFF
│   └── routes/                # Páginas SvelteKit (file-based routing)
└── android/                   # Capacitor Android bridge
```

### Flutter Mobile

```
mobile/lib/
├── core/
│   ├── router/                # GoRouter con refresh notifier (auth + onboarding redirect)
│   ├── theme/                 # VitrioleColors, VitrioleSpacing, VitrioleRadius, VitrioleFont, VitrioleTheme
│   ├── prefs/                 # AppPrefs — flutter_secure_storage (onboarding flag, futuras prefs)
│   └── config/                # AppConfig (baseUrl, etc.)
├── models/                    # Freezed + json_serializable models
├── services/                  # HTTP services (Dio + BaseOptions)
├── providers/                 # Riverpod providers (StateNotifier)
│   └── onboarding_provider.dart  # StateProvider<bool> — flag de onboarding completado
└── features/
    ├── home/                  # HomeScreen "El Athanor" — dashboard (KPIs + mazos + actividad)
    ├── collection/            # CollectionScreen — lista y CRUD de ítems
    ├── scan/                  # ScanScreen — cámara + OCR
    ├── decks/                 # DecksScreen + DeckDetailScreen + AnalysisTab
    ├── search/                # SearchScreen — búsqueda semántica
    ├── locations/             # LocationsScreen — contenedores físicos
    ├── profile/               # ProfileScreen — stats + avatar alquímico
    ├── import/                # ImportScreen — CSV/XLSX
    ├── auth/                  # Login, Register, ForgotPassword
    ├── onboarding/            # OnboardingScreen — 3 slides alquímicos con CustomPainter
    └── shared/
        └── widgets/
            ├── app_scaffold.dart    # Bottom nav (El Athanor | Destilación | Perfil)
            ├── app_drawer.dart      # Menú lateral completo
            ├── kpi_card.dart        # KpiCard — métrica con número grande + ícono
            ├── rarity_badge.dart    # RarityBadge — C/U/R/M con colores Vitriol
            ├── language_badge.dart  # LanguageBadge — pill de código de idioma
            ├── empty_state.dart     # EmptyState — variantes alquímicas (collection, search, decks, locations)
            ├── deck_chip.dart       # DeckChip — chip de mazo/contenedor (active/inactive/batch)
            ├── skeleton_box.dart    # SkeletonBox — loading placeholder animado (shimmer fade)
            ├── vitriol_symbol.dart  # VitrioleSymbol — símbolo alquímico CustomPainter compartido
            └── ...                  # card_image_viewer, error_snackbar, similarity_badge, etc.
```

#### Tokens de diseño (usar SIEMPRE, nunca Colors.* raw)

| Token | Archivo | Cuándo usar |
|-------|---------|-------------|
| `VitrioleColors.*` | `core/theme/vitriol_theme.dart` | Todo color en widgets Flutter mobile |
| `VitrioleSpacing.*` | `core/theme/vitriol_theme.dart` | Todo padding/margin/gap |
| `VitrioleRadius.*` | `core/theme/vitriol_theme.dart` | Todo border radius |
| `VitrioleFont.display/body/mono` | `core/theme/vitriol_theme.dart` | Cuando se necesita fontFamily explícita |

#### Rutas (GoRouter)

| Path | Pantalla |
|------|----------|
| `/` | `HomeScreen` (dashboard El Athanor) |
| `/onboarding` | `OnboardingScreen` — 3 slides, se muestra una sola vez (flag en `AppPrefs`) |
| `/collection` | `CollectionScreen` |
| `/collection/:id` | `CollectionItemScreen` |
| `/scan` | `ScanScreen` |
| `/decks` | `DecksScreen` |
| `/decks/:id` | `DeckDetailScreen` |
| `/search` | `SearchScreen` |
| `/locations` | `LocationsScreen` |
| `/profile` | `ProfileScreen` |
| `/import` | `ImportScreen` |

#### Anti-patrones Flutter mobile

- NO usar `Colors.black54`, `Colors.white`, `Colors.black` en widgets de UI → usar `VitrioleColors.*`
- NO usar `BorderRadius.circular(N)` con número fijo → usar `VitrioleRadius.*`
- NO crear un badge/chip nuevo sin revisar si existe `RarityBadge`, `LanguageBadge`, `DeckChip`, `ConditionBadge`, `LegalityBadge`, `SimilarityBadge`
- NO crear un estado vacío genérico → usar `EmptyState(variant: EmptyStateVariant.*)` con variante apropiada
- NO hardcodear `fontFamily` string → usar `VitrioleFont.display`, `.body`, `.mono`
- NO usar `Container` estático como placeholder de carga → usar `SkeletonBox(height: N)` con shimmer animado
- NO mostrar onboarding en cada sesión → leer `AppPrefs.isOnboardingDone()` antes de redirigir; el router ya lo maneja vía `onboardingDoneProvider`
- `FakeDeckService` está disponible en `test/helpers/fake_services.dart` para tests de widgets que usan decks

## Contratos de eventos

Todos los eventos siguen el patrón:
- Nombre: `evt.{domain}.{action}.v{n}` o `cmd.{domain}.{action}.v{n}`
- Envelope: `BusinessEventEnvelope` (producer, tenant_id, user_id, correlation_id, idempotency_key)
- Schema en: `packages/events/src/mtcg_events/events/` y `commands/`

```
Ingest ──[evt.ingest.accepted.v1]──► Catalog
Catalog ──[evt.catalog.resolved.v1]──► Library, Vector
Library ──[evt.library.item_*.v1]──► Search
Auth ──[evt.auth.user_updated.v1]──► Social (UserProfileCache)
```

## Anti-patrones

- NO importar directamente desde otro microservicio → comunicar vía HTTP client o evento NATS
- NO crear un consumer sin extender `BaseConsumer` → importar de `packages/mtcg-nats-common`
- NO crear un outbox relay sin extender `BaseOutboxRelay` → importar de `packages/mtcg-nats-common`
- NO crear config sin extender `BaseServiceSettings` → importar de `packages/mtcg-common`
- NO crear DB engine directamente → usar `DatabaseManager(BaseDatabaseManager)`
- NO publicar eventos sin `EventEnvelope` o `BusinessEventEnvelope` → siempre wrappear
- NO duplicar modelos Pydantic entre servicios → usar `mtcg-events` para tipos compartidos
- NO duplicar modelos de Tenant o AuthUser entre servicios → importar de `mtcg_common.db.models`
- NO hardcodear URLs de servicios → leer de `Settings` (env vars: `BFF_*_SERVICE_URL`)
- NO compartir lógica de negocio entre microservicios copiando código → mover a packages
- NO instalar dependencias global ni con `--break-system-packages` → activar `.venv` primero
- NO usar `BaseHTTPMiddleware` para JWT auth — no propaga `request.state` a dependencies con TestClient. Usar ASGI middleware puro que escriba en `scope["state"]` (ver patrón en auth_service y BFF websocket_compat)
- NO ejecutar migraciones Alembic sin permiso explícito del usuario

## Anti-patrones de testing

- NO mockear `Settings` con `Mock(spec=Settings)` → usar instancia real de `Settings` con overrides en el constructor (evita desincronización con schema real)
- NO mockear la DB propia → testear contra PostgreSQL de test real (port 5432, DB mtcg_test)
- NO mockear NATS propio → usar instancia de test real (port 4223)
- NO mockear repositories para testear queries → ejecutar contra DB real
- NO mockear `BaseConsumer` o `BaseOutboxRelay` en integration tests → usar instancias reales
- SÍ mockear APIs externas (Scryfall, HuggingFace, GLM API)
- SÍ mockear otros microservicios desde el BFF (CatalogServiceClient, etc.) en unit tests
- SÍ mockear motores OCR externos para testear lógica de orquestación del servicio OCR:
  - Tesseract: `patch('ocr_service.core.processor.pytesseract')` + mock de `image_to_data`
  - RapidOCR: `processor._rapidocr = MagicMock(return_value=(result, None))`
  - Fallback dual-engine: `patch('ocr_service.core.processor._TESSERACT_AVAILABLE', False/True)`
  - Funciones puras (`_parse_set_info`, `_detect_language`, `_clean_text`, etc.) NO necesitan mock
- Regla de oro: si mockeás algo que vos escribiste, necesitás un integration test

## Notas de infraestructura

- **Prometheus alerts:** Editar `infra/prometheus/alerts.yml` con `sed` o reemplazo completo (el Edit tool cambia inode y rompe el bind-mount). Siempre hacer `docker compose restart prometheus` después.
- **Vector startup:** El contenedor tarda ~1-2min en cargar el modelo. DNS retries a HuggingFace son esperados. Agregar `HF_HUB_OFFLINE=1` en docker-compose para evitarlos.
- **E2E completo:** Requiere correr también `docker-compose.workers.yml` (consumers + outbox relays).
- **Integration tests:** Necesitan NATS en puerto 4223. Si hubo `docker system prune`, borrar contenedores `mtcg-nats-test*` antes de `make test-infra`.
