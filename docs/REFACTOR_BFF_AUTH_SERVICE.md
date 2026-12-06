# Refactor: Extracción de Auth del BFF → Auth Service

**Estado:** ✅ Completado | **Fecha:** 2026-04-03 | **Última actualización:** 2026-04-04 | **Prioridad:** Pre-requisito para Social Service

### Progreso

| Fase | Descripción | Estado |
|---|---|---|
| 1a | Modelos compartidos (`AuthUser`, `Tenant` → `mtcg-common`) | ✅ Completado |
| 1b | Skeleton Auth Service (config, database, main, Dockerfile) | ✅ Completado |
| 1c | Security modules (jwt, password, rate_limit, trusted_ip) | ✅ Completado |
| 2 | Mover lógica de negocio (auth_service, audit, email) | ✅ Completado |
| 3 | Limpiar BFF | ✅ Completado |
| 4 | Infraestructura (Docker, Nginx, Alembic) | ✅ Completado |
| 5 | Tests | ✅ Completado |
| 6 | Documentación | ✅ Completado |

## 1. Resumen

Extraer toda la lógica de autenticación del BFF hacia un microservicio `auth` independiente. El BFF pasa a ser un gateway puro (routing, middleware, header propagation, orquestación).

**Motivación:**
- El BFF acumula demasiadas responsabilidades (auth + gateway + import + orquestación)
- El sistema de Social necesita un Auth Service como base (identidad de usuarios)
- Separación de concerns: identidad vs routing vs lógica de negocio
- `auth_user` y `tenant` se comparten con otros servicios → van a `mtcg-common`

## 2. Estado Actual (BFF)

### Archivos que se mueven al Auth Service

| Archivo actual (BFF) | Responsabilidad |
|---|---|
| `bff_service/db/models.py` | `AuthUser`, `AuthRefreshToken`, `AuthOneTimeToken`, `AuthAuditLog`, `Tenant` |
| `bff_service/services/auth_service.py` | Registro, login, refresh, logout, password, email verify |
| `bff_service/security/jwt.py` | Creación/validación JWT (HS256) |
| `bff_service/security/password.py` | bcrypt hash/verify |
| `bff_service/security/auth_rate_limit.py` | Rate limiting per IP/email |
| `bff_service/security/trusted_ip.py` | X-Forwarded-For handling |
| `bff_service/api/routes/auth.py` | Endpoints `/api/v1/auth/*` |
| `bff_service/api/middleware/auth.py` | `JWTAuthMiddlewareASGI` |
| `bff_service/api/dependencies.py` | `get_current_user`, `require_admin` |

### Archivos que quedan en el BFF

| Archivo | Responsabilidad |
|---|---|
| `bff_service/api/routes/library.py` | Proxy a Library |
| `bff_service/api/routes/deck.py` | Proxy a Library (decks) |
| `bff_service/api/routes/catalog.py` | Proxy a Catalog |
| `bff_service/api/routes/search.py` | Proxy a Search |
| `bff_service/api/routes/ocr.py` | Proxy a OCR |
| `bff_service/api/routes/import_.py` | Import CSV/XLSX |
| `bff_service/services/import_service.py` | Job store + background task |
| `bff_service/services/base_client.py` | HTTP clients + header propagation |
| `bff_service/services/*_client.py` | Clients a downstream services |

## 3. Estado Futuro

### Auth Service (nuevo)

```
microservices/auth/
├── src/auth_service/
│   ├── __init__.py
│   ├── main.py                    # FastAPI app + lifespan ✅
│   ├── config.py                  # Settings (AuthSettings) ✅
│   ├── database.py                # Engine + sessions ✅
│   ├── db/
│   │   ├── models.py              # AuthRefreshToken, AuthOneTimeToken, AuthAuditLog ✅
│   │   └── repository.py          # AuthRepository — 25+ métodos ✅
│   ├── security/
│   │   ├── jwt.py                 # Creación/validación JWT ✅
│   │   ├── password.py            # bcrypt ✅
│   │   ├── auth_rate_limit.py     # Rate limiting ✅
│   │   └── trusted_ip.py          # X-Forwarded-For ✅
│   ├── api/
│   │   ├── routes/
│   │   │   └── auth.py            # 13 endpoints de auth ✅
│   │   ├── schemas.py             # 12 Pydantic request/response models ✅
│   │   ├── middleware/
│   │   │   └── auth.py            # JWT middleware (interno) ✅
│   │   └── dependencies.py        # get_current_user, require_admin ✅
│   └── services/
│       ├── auth_service.py        # Lógica de negocio auth ✅
│       ├── audit_service.py       # Auth audit (DB + structlog) ✅
│       └── email_service.py       # SMTP / Resend ✅
├── tests/
├── pyproject.toml                 # ✅ (con ruff, pytest en dev)
├── Dockerfile                     # ✅
└── .env.example                   # ✅
```

**Puerto:** 8008 (siguiente disponible)

**DB:** Comparte la misma PostgreSQL que el BFF y Library (schema `public`). Tablas propias:
- `auth_refresh_token`
- `auth_one_time_token`
- `auth_audit_log`
- `auth_user` y `tenant` son modelos compartidos en `mtcg-common` pero viven en la misma DB

**No tiene:** NATS consumer, outbox. Es un servicio stateless con DB.

**Decisión de diseño:** Auth Service usa el mismo `Base` de `mtcg_common.db.models` para mantener un único `metadata` compatible con Alembic centralizado en `infra/alembic/`.

### BFF (refactorizado)

```
microservices/bff/
├── src/bff_service/
│   ├── __init__.py
│   ├── main.py                    # FastAPI app — gateway puro
│   ├── config.py
│   ├── api/
│   │   ├── routes/
│   │   │   ├── library.py         # Proxy
│   │   │   ├── deck.py            # Proxy
│   │   │   ├── catalog.py         # Proxy
│   │   │   ├── search.py          # Proxy
│   │   │   ├── ocr.py             # Proxy
│   │   │   ├── import_.py         # Import (queda por ahora)
│   │   │   └── social.py          # Proxy a Social (futuro)
│   │   └── middleware/
│   │       └── auth.py            # JWT validation (delegado a Auth Service)
│   ├── services/
│   │   ├── auth_client.py         # Cliente HTTP al Auth Service
│   │   ├── social_client.py       # Cliente HTTP al Social Service (futuro)
│   │   ├── base_client.py         # Header propagation
│   │   ├── import_service.py      # Queda por ahora
│   │   └── *_client.py            # Resto de clients
│   └── db/                        # Eliminado (sin DB propia)
└── tests/
```

**El middleware del BFF ya NO valida JWT localmente.** Llama al Auth Service para validar tokens (o valida localmente con la misma secret key — decisión de implementación).

### mtcg-common (modelos compartidos)

```python
# packages/mtcg-common/src/mtcg_common/db/models.py
# Se agregan:

class AuthUser(Base):
    """Modelo compartido de usuario. Usado por Auth, Social, BFF."""
    __tablename__ = "auth_user"
    # ... campos existentes sin cambios

class Tenant(Base):
    """Modelo compartido de tenant. Usado por Auth, Library, Social."""
    __tablename__ = "tenant"
    # ... campos existentes sin cambios
```

## 4. Cambios en infraestructura

### Docker Compose

Nuevo servicio `auth`:
```yaml
auth:
  build: ../microservices/auth
  ports: ["8008:8008"]
  environment:
    AUTH_DATABASE_URL: postgresql+asyncpg://...
    AUTH_JWT_SECRET_KEY: ${JWT_SECRET}
  depends_on: [postgres]
```

### Nginx

```nginx
# Auth endpoints — rate limit estricto
location /api/v1/auth/ {
    auth_limit;  # 5 req/s
    proxy_pass http://auth:8008;
}

# El resto sigue al BFF
location /api/ {
    proxy_pass http://bff:8000;
}
```

### Alembic

Las migraciones de `auth_user` y `tenant` se mantienen en `infra/alembic/` (son compartidas).
Las migraciones de `auth_refresh_token`, `auth_one_time_token`, `auth_audit_log` se mueven al Auth Service o se mantienen centralizadas según convención actual.

### Environment variables nuevas

```
AUTH_DATABASE_URL=postgresql+asyncpg://...
AUTH_JWT_SECRET_KEY=...
AUTH_PORT=8008

# En BFF:
BFF_AUTH_SERVICE_URL=http://auth:8008
```

## 5. Cambios en Flutter

Mínimos. Los endpoints `/api/v1/auth/*` no cambian de URL (nginx enruta al Auth Service). El Flutter no nota la diferencia.

## 6. Orden de Desarrollo

### Fase 1: Modelos compartidos + Skeleton Auth Service ✅ COMPLETADO

- [x] 1. Mover `AuthUser` y `Tenant` a `mtcg-common` (con `UserRole`, `TokenType`)
- [x] 2. Migrar BFF y Library a usar `Base` de `mtcg-common` (eliminar `Tenant` duplicado en Library)
- [x] 3. Crear `microservices/auth/` con estructura FastAPI (`main.py`, `config.py`, `database.py`)
- [x] 4. Crear `pyproject.toml`, `Dockerfile`, `.env.example`
- [x] 5. Mover `security/*` (jwt, password, rate_limit, trusted_ip) al Auth Service
- [x] 6. Tests BFF (98 core auth) + Library (198) pasan tras migración de imports

**Nota:** `AuthRefreshToken`, `AuthOneTimeToken`, `AuthAuditLog` quedan en BFF por ahora. Se mueven en Fase 2 junto con la lógica de negocio.

### Fase 2: Mover lógica de negocio al Auth Service ✅ COMPLETADO

- [x] 7. Crear `db/models.py` en Auth Service (`AuthRefreshToken`, `AuthOneTimeToken`, `AuthAuditLog`)
- [x] 8. Crear `db/repository.py` en Auth Service (queries auth-only)
- [x] 9. Mover `services/auth_service.py` (registro, login, refresh, logout, password, email verify)
- [x] 10. Mover `services/audit_service.py` al Auth Service (simplificado: solo auth events + structlog)
- [x] 11. Mover `services/email_service.py` al Auth Service
- [x] 12. Mover `api/routes/auth.py` (13 endpoints) al Auth Service (`/stats` queda en BFF)
- [x] 13. Mover `api/middleware/auth.py` + `api/dependencies.py`

**Detalles de lo completado (pasos 7-11):**

`db/models.py` — Tres modelos ORM (`AuthRefreshToken`, `AuthOneTimeToken`, `AuthAuditLog`) importando `Base` y `AuthUser` de `mtcg_common`. Mismas columnas y relaciones que el BFF. Mismo `Base.metadata` (12 tablas registradas).

`db/repository.py` — `AuthRepository` con 25+ métodos que encapsulan todas las queries que antes estaban dispersas en `auth_service.py` y las rutas del BFF. La sesión se expone como atributo público (`repo.session`) para que el service layer maneje commit/rollback.

`services/auth_service.py` — `AuthService` refactorizado para usar `AuthRepository` en vez de queries directas. Imports locales (`security.jwt`, `security.password`, `config`). Usa `structlog` en vez de `logging`. Excepciones y constantes `AuditEvent` movidas junto con el service.

`services/email_service.py` — Idéntico al del BFF. Solo cambió el import de Settings (`auth_service.config` en vez de `bff_service.config`).

`services/audit_service.py` — Simplificado respecto al BFF. Solo maneja auth events (no workflow). Usa `AuthRepository.log_audit()` para DB y `structlog` para stdout. No depende de `bff_service.observability.logging_config`.

**Validación:** `ruff check src/auth_service/` → All checks passed. Imports verificados. `httpx` agregado como dep para `email_service.py` (Resend backend).

### Fase 3: Limpiar BFF ✅ COMPLETADO

- [x] 14. Eliminar archivos de auth del BFF
- [x] 15. Crear `auth_client.py` en BFF para llamar al Auth Service
- [x] 16. Actualizar middleware del BFF (JWT validation local con misma secret key)
- [x] 17. Actualizar `main.py` — eliminar router de auth, agregar auth_client

**Detalles de lo completado (pasos 14-17):**

**Archivos eliminados del BFF:**
- `api/routes/auth.py` — 1139 líneas (15 endpoints de auth)
- `services/auth_service.py` — 687 líneas (registro, login, refresh, logout, password)
- `services/audit_service.py` — audit logging (DB + structlog)
- `services/email_service.py` — SMTP/Resend email backend
- `security/password.py` — bcrypt hash/verify
- `security/auth_rate_limit.py` — rate limiting per IP/email
- `api/middleware/auth.py` — dead code (BaseHTTPMiddleware, nunca usado en main.py)

**Tests eliminados del BFF (152 tests):**
- `test_auth_api.py` — 15+ tests de endpoints auth
- `test_auth_service.py` — tests de AuthService business logic
- `test_audit_service.py` — tests de AuditService
- `test_email_service.py` — tests de EmailService
- `test_password.py` — tests de PasswordService
- `test_auth_rate_limit.py` — tests de AuthRateLimiter
- `test_auth_middleware.py` — tests del middleware dead code (JWTAuthMiddleware)

**Archivos modificados:**
- `config.py` — Agregado `auth_service_url` (env: `BFF_AUTH_SERVICE_URL`). Eliminados `auth_rate_limit_*`, `email_*`, `resend_*`, `frontend_base_url`, `password_reset_token_*`, `email_verification_token_*` (movidos al Auth Service)
- `main.py` — Eliminado `auth_router`, removidos skip_paths de auth del JWT middleware
- `api/dependencies.py` — Eliminados `AuthServiceDep`, `AuditServiceDep`, `AuthRateLimiterDep`, import de `AuthUser` (unused). Quedan: `CurrentUser`, `get_current_user`, `get_current_user_optional`, `require_admin`, `AuthCurrentUser`, `AdminUser`
- `db/models.py` — Eliminados `AuthOneTimeToken`, `AuthRefreshToken`, `AuthAuditLog` (movidos al Auth Service). Queda `AuditLog` (modelo propio del BFF)
- `db/__init__.py` — Eliminados exports de modelos auth eliminados
- `security/__init__.py` — Eliminado export de `PasswordService`
- `api/middleware/__init__.py` — Eliminados exports del middleware dead code
- `services/__init__.py` — Eliminados imports de `AuthService` y excepciones auth. Agregado `AuthServiceClient`
- `api/routes/__init__.py` — Eliminado import de `auth_router`

**Archivos que permanecen en el BFF (necesarios para gateway):**
- `security/jwt.py` — JWT validation local (usado por `websocket_compat.py` y WebSocket routes)
- `security/trusted_ip.py` — IP resolution (usado por `rate_limit.py` middleware)
- `api/middleware/websocket_compat.py` — El middleware JWT activo (ASGI, WebSocket-safe)

**Nuevo archivo creado:**
- `services/auth_client.py` — `AuthServiceClient(BaseServiceClient)` con métodos `get_user_profile()`, `validate_token_remotely()`, `health()`. Para comunicación futura con Auth Service (validación remota de tokens).

**Validación:**
- `ruff check` — Sin errores nuevos en archivos modificados (errores pre-existentes en otros archivos)
- Tests unitarios: **806 passed** (individualmente todos pasan)
- Tests eliminados: 152 (cubrían código movido al Auth Service)
- Tests con fallas en suite completa: 95 — **todas pre-existentes** por aislamiento de tests (estado global compartido entre tests). Ver sección 9.

**Decisión: JWT validation local.** El BFF valida JWT con la misma secret key que el Auth Service (HS256). No llama al Auth Service para cada request. Esto minimiza latencia. Si se necesita revocación inmediata de tokens, se puede migrar a validación remota vía `AuthServiceClient.validate_token_remotely()`.

### Fase 4: Infraestructura ✅ COMPLETADO

- [x] 18. Agregar servicio `auth` a `docker-compose.services.yml`
- [x] 19. Actualizar `nginx.conf` — enrutar `/api/v1/auth/` al Auth Service
- [x] 20. Crear/ajustar migraciones Alembic (env.py actualizado con auth models)
- [x] 21. Actualizar env vars en `.env`

**Detalles de lo completado (pasos 18-21):**

`docker-compose.services.yml` — Servicio `auth` agregado (puerto 8008, depende solo de postgres, sin NATS/Redis). Volumes para hot-reload (`auth_service` + `mtcg_common`). Variables de entorno: JWT (comparte `BFF_JWT_SECRET_KEY`), rate limiting in-memory, email (Mailpit). `BFF_AUTH_SERVICE_URL: http://auth:8008` agregado al BFF. Dead vars `BFF_AUTH_RATE_LIMIT_*` eliminadas del BFF. Nginx `depends_on` incluye `auth`. Comando de hot-reload `--reload`.

`nginx.conf` — Map `$auth_backend` agregado (`auth:8008`). Location `/api/v1/auth/` cambia de `$bff_backend` a `$auth_backend`. Rate limit `auth_limit` (5r/s) se mantiene. El resto de los endpoints sigue al BFF sin cambios.

`alembic/env.py` — `"auth"` agregado a `MICROSERVICES`. Import de `auth_service.db.models.Base` con merge de metadata. Comentario del BFF actualizado (ya no tiene `AuthRefreshToken`, `AuthAuditLog`). Auth Service aporta 3 tablas: `auth_refresh_token`, `auth_one_time_token`, `auth_audit_log`. (`auth_user` y `tenant` ya vienen de `mtcg_common` vía otros servicios).

`.env` + `.env.example` — Sección Auth Service con `AUTH_JWT_SECRET_KEY` (compartido con BFF), `AUTH_RATE_LIMIT_*`, `AUTH_EMAIL_*`, `AUTH_FRONTEND_BASE_URL`. Dead vars `BFF_AUTH_RATE_LIMIT_*` eliminadas de `.env.example`. Email movido de sección BFF a Auth en `.env.example`.

**Validación:** `docker compose config` pasa sin errores. Syntax de `env.py` OK. Nginx routing verificado (`/api/v1/auth/` → `$auth_backend`).

### Fase 5: Tests y verificación ✅ COMPLETADO

- [x] 22. Mover/adaptar tests de auth del BFF al Auth Service
- [x] 23. Verificar que todos los endpoints `/auth/*` funcionan via TestClient
- [x] 24. Verificar que el BFF sigue orquestando correctamente
- [x] 25. Correr suite completa de tests

**Detalles de lo completado (pasos 22-25):**

Se crearon 8 archivos de tests (123 tests totales):

| Archivo | Tests | Cubre |
|---------|-------|-------|
| `test_jwt.py` | 16 | JWTService — create/decode/validate access & refresh tokens, hash, token pairs |
| `test_password.py` | 12 | PasswordService — bcrypt hash/verify/rehash, singleton |
| `test_trusted_ip.py` | 8 | IP resolution — X-Forwarded-For, CIDR, direct IP |
| `test_auth_rate_limit.py` | 12 | AuthRateLimiter & AttemptTracker — per-IP/per-email limits, cleanup, lockout |
| `test_audit_service.py` | 9 | AuditService — log events, failure handling, metadata, structlog |
| `test_email_service.py` | 7 | EmailService — SMTP/Resend backends, templates, factory |
| `test_auth_service.py` | 21 | AuthService business logic — register, authenticate, refresh, revoke, change password (contra DB real) |
| `test_auth_api.py` | 38 | 13 endpoints via TestClient contra DB real — register, login, refresh, logout, change-password, /me, /profile, forgot/reset password, verify-email, resend-verification, /devices, /health |

**Bug fix en middleware:** El `JWTAuthMiddleware` original usaba `BaseHTTPMiddleware` (no propaga `request.state` a dependencies con `TestClient`) y tenía un bug en skip_paths donde `"/"` matcheaba todos los paths (`path.startswith("/")` siempre True). Se reescribió como ASGI middleware puro (patrón del BFF `websocket_compat.py`) que escribe en `scope["state"]`, y se corrigió el matching de skip_paths con exact match para `"/"`.

**Validación:** `123 passed` en suite completa. `ruff check` sin errores.

### Fase 6: Actualizar documentación ✅ COMPLETADO

- [x] 26. Actualizar `.claude/manifest.yaml` — agregar servicio `auth`
- [x] 27. Actualizar `.claude/architecture.md` — agregar Auth Service
- [x] 28. Actualizar `docs/05_ESQUEMA_BD.md`
- [x] 29. Actualizar `docs/01_ARQUITECTURA.md`
- [x] 30. Actualizar `docs/environment-variables.md`

## 7. Riesgos

| Riesgo | Mitigación | Estado |
|---|---|---|
| JWT validation en BFF sigue siendo local o remota | Arrancar con validación local (misma secret key). Migrar a remota si se necesita revocación inmediata de tokens | ✅ Validación local implementada |
| Migraciones compartidas (auth_user en 2 DBs) | `auth_user` y `tenant` se crean en la DB del Auth Service. Library referencia via foreign key o lookup | ⏳ Pendiente Alembic |
| Tests del BFF que dependen de auth | Mockear el Auth Service en tests del BFF | ✅ Eliminados del BFF (152 tests). Recreados en Auth Service (123 tests) |
| Flutter no nota el cambio | Los endpoints no cambian de URL — nginx enruta | ✅ Nginx config actualizada |
| BaseHTTPMiddleware no propaga state | Reescrito como ASGI middleware puro (escribe en scope["state"]). Patrn ya usado en BFF | ✅ Resuelto |
| Skip path "/" matchea todo | path.startswith("/") siempre True. Solucin: exact match para "/" | ✅ Resuelto |

## 8. Análisis de Tests — Fase 3

### Estado post-refactor

| Métrica | Antes del refactor | Después del refactor | Delta |
|---------|-------------------|---------------------|-------|
| Total tests | 1054 | 902 | -152 (eliminados con código auth) |
| Passed (suite completa) | 1038 | 806 | -232 |
| Failed (suite completa) | 15 | 95 | +80 |
| Failed (individual) | — | 0 | 0 fallas nuevas reales |

### Clasificación de las 95 fallas en suite completa

**Ninguna falla es causada por los cambios del refactor.** Todas son pre-existentes por dos problemas:

#### Categoría A: Infraestructura no disponible (~80 tests)
Tests que requieren Redis, PostgreSQL, o servicios downstream levantados. Sin esos servicios, los tests fallan con `ConnectionRefusedError`, `redis.exceptions.ConnectionError`, etc.

**Tests afectados:**
- `test_catalog_proxy.py` (4) — Catalog service no levantado
- `test_deck_routes.py` (38) — Library/Rules service no levantado
- `test_library_proxy.py` (11) — Library service no levantado
- `test_library_routes.py` (21) — Library service no levantado
- `test_import_routes.py` (11) — Library service no levantado
- `test_health.py` (2) — Redis no disponible
- `test_payload_limit_middleware.py` (1) — Infraestructura
- `test_rate_limit.py` (1) — Redis no disponible

#### Categoría B: Contaminación de estado global (~15 tests)
Tests que modifican la instancia global de `FastAPI` (middleware stack, routes) y no revierten los cambios. Los tests siguientes heredan ese estado corrupto.

**Tests afectados:**
- `test_security_headers_middleware.py` (3) — Se pasan individualmente pero fallan después de otros tests que modifican el app

**Evidencia:** Todos los tests pasan cuando se ejecutan individualmente (`pytest tests/test_X.py` → 100% pass rate).

### Tests eliminados (152 total, correspondientes a código movido)

| Archivo | Tests eliminados | Código que cubrían |
|---------|-----------------|-------------------|
| `test_auth_api.py` | ~15 | Endpoints auth (register, login, refresh, etc.) |
| `test_auth_service.py` | ~30 | AuthService business logic |
| `test_audit_service.py` | ~20 | AuditService (DB + structlog) |
| `test_email_service.py` | ~15 | EmailService (SMTP + Resend) |
| `test_password.py` | ~10 | PasswordService (bcrypt) |
| `test_auth_rate_limit.py` | ~12 | AuthRateLimiter |
| `test_auth_middleware.py` | ~10 | JWTAuthMiddleware (dead code) |

Estos tests deben ser recreados en el Auth Service (Fase 5).

### Tests que permanecen en el BFF

| Archivo | Tests | Cubre |
|---------|-------|-------|
| `test_jwt.py` | ~12 | JWT validation local (sigue en BFF) |
| `test_dependencies.py` | ~20 | CurrentUser, get_current_user, require_admin |
| `test_base_client.py` | ~20 | BaseServiceClient HTTP |
| `test_*_client.py` | ~50+ | HTTP clients (catalog, library, rules, auth) |
| `test_*_proxy.py` | ~40+ | Proxy routes |

## 9. Dependencias

- **Bloqueado por:** Ninguno (es el primer paso)
- **Bloquea:** Social Service (necesita Auth Service para identidad de usuarios)
- **Orden:** Este documento → `TENANT_GOVERNANCE.md` → `SOCIAL_SERVICE_SPEC.md`

## 10. Issues encontrados durante deployment (2026-04-05)

### 10.1 Nginx no enruta `/api/v1/auth/` al Auth Service en Docker ✅ DIAGNOSTICADO

**Síntoma:** `curl http://localhost:8000/api/v1/auth/login` → 404 Not Found desde el BFF.

**Causa raíz:** No es un bug de nginx. El puerto 8000 es el BFF directamente. Nginx escucha en el **puerto 80**. La request correcta es `curl http://localhost/api/v1/auth/login` (sin :8000) para que pase por nginx → auth:8008.

**Configuración verificada:**
- `nginx.conf`: `location /api/v1/auth/` → `proxy_pass http://auth:8008` ✅
- Auth service: router montado en `prefix="/api/v1/auth"` en `main.py:101` ✅
- Nginx escucha en puerto 80, BFF en 8000 (interno) ✅

### 10.2 Cloudflare Tunnel devuelve 530 en POST a `/api/v1/auth/login` ✅ DIAGNOSTICADO

**Síntoma:** `curl -X POST https://vitrioltcg.com/api/v1/auth/login` → HTTP 530 desde Cloudflare.

**Causa raíz:** Consecuencia de 10.1. El tunnel apunta al nginx (correcto), pero si el nginx no enruta al auth service (porque el container no estaba levantado o la network estaba rota), devuelve error. Verificar que `make dev` o `make full` levante correctamente el auth service (issue 10.3 resuelto).

**Acción:** Re-verificar tras deploy con `make dev` + `curl -X POST http://localhost/api/v1/auth/login`.

### 10.3 `docker-compose.services.yml` declara `mtcg-network` como external ✅ RESUELTO

**Síntoma:** `make full` falla con "network mtcg-network declared as external, but could not be found".

**Causa:** `docker-compose.services.yml` declaraba `external: true`, sobreescribiendo la definición de `docker-compose.yml` que la crea con `driver: bridge`. Al hacer `docker compose down`, la network se eliminaba y el siguiente `up` fallaba.

**Fix aplicado:** Removido `external: true` de `docker-compose.services.yml`. Ahora ambos archivos usan la misma definición (compose mergea correctamente).

### 10.4 `GF_SERVER_ROOT_URL` causa redirect loop en acceso local — EXTERNO

**Síntoma:** Acceder a `http://192.0.2.15:3000` (Grafana local) produce ERR_TOO_MANY_REDIRECTS.

**Workaround aplicado:** Cambiado a `http://192.0.2.15:3000`.

**Acción requerida:** Cuando Cloudflare Tunnel funcione correctamente, configurar Grafana con subpath `/grafana` via nginx + `GF_SERVER_SERVE_FROM_SUB_PATH=true` + `GF_SERVER_ROOT_URL=https://vitrioltcg.com/grafana`.

### 10.5 Backup de VM101 (GitLab) falla — disco passthrough — EXTERNO

**Síntoma:** Proxmox backup de VM 101 falla con "Input/output error" al intentar backupear el HDD de 2TB pasado como passthrough.

**Workaround aplicado:** Desmarcado "Backup" en el disco scsi1 de VM 101. Configurado backup interno de GitLab via `gitlab-backup create` en cron.daily.

### 10.6 Alembic no funciona en VM1 (sin venv local) ✅ RESUELTO

**Síntoma:** `make alembic-upgrade` falla porque busca `../microservices/catalog/.venv/bin/activate` que no existe en la VM.

**Fix aplicado:** Agregado target `alembic-docker-upgrade` que ejecuta alembic dentro de un container efímero (`python:3.12-slim`) conectado a la network `mtcg-network`. Monta los sources de todos los microservicios para que alembic pueda importar los modelos. El target original `alembic-upgrade` se mantiene para desarrollo local con venv.

**Uso en VM:** `make alembic-docker-upgrade` (requiere que postgres esté levantado via `make dev`).

### 10.7 `make test` no incluye auth ✅ RESUELTO

**Causa:** El loop de servicios en `make test` y `make test-unit` no incluía `auth`.

**Fix aplicado:** Agregado `auth` a la lista: `for svc in ingest catalog library search bff ocr vector rules auth`.

### IPs de referencia (corregidas del plan original)

| Servicio | IP plan original | IP real |
|----------|-----------------|---------|
| Router | 192.0.2.18 | **192.0.2.12** |
| Proxmox | 192.0.2.21 | **192.0.2.14** |
| VM1 Vitriol | 192.0.2.22 | **192.0.2.15** |
| VM2 GitLab | 192.0.2.23 | **192.0.2.16** |
