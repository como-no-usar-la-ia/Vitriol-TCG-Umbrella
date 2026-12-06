# Plan de Remediación — Deuda Técnica `microservices/social/`

**Estado:** Pendiente de inicio
**Última actualización:** 2026-04-29
**Fuente del análisis:** Auditoría de `microservices/social/` realizada en sesión previa.

---

## Contexto

Análisis de deuda técnica en el Social Service identificó 25 hallazgos. Este plan
remedia los **7 prioritarios** (4 críticos + 3 arquitectónicos). El resto queda
documentado al final como backlog.

El plan está pensado para ejecutarse en **múltiples sesiones**: cada chunk es
autoconscientemente verificable y commiteable de forma independiente.

---

## Decisión arquitectónica clave

**`JWTService` se extrae a un nuevo paquete compartido `packages/mtcg-common-security/`.**

Justificación:
- Existen **dos implementaciones duplicadas** hoy: `microservices/auth/src/auth_service/security/jwt.py` y `microservices/bff/src/bff_service/security/jwt.py`.
- `boundaries.forbidden_imports` en el manifest prohíbe imports cross-service, así que ningún servicio puede importar el JWTService de otro.
- El `architecture.md` ya proyecta `JWTService` como abstracción reutilizable, pero su ubicación actual (dentro de `auth_service/`) hace imposible cumplir con esa promesa.
- Crear un paquete dedicado a `security` (separado de `mtcg-common`) deja espacio para sumar a futuro `PasswordService`, `AuthRateLimiter`, `get_trusted_client_ip` (todos hoy duplicables).

Estructura objetivo:
```
packages/mtcg-common-security/
├── pyproject.toml
└── src/mtcg_common_security/
    ├── __init__.py            # Re-exports de la API pública
    ├── jwt.py                 # JWTService, TokenPayload, TokenPair
    └── exceptions.py          # InvalidTokenError, ExpiredTokenError, ...
```

`JWTService` actual depende de `auth_service.config.get_settings()`. Al extraerlo
debe pasar a recibir su configuración por **inyección** (constructor params:
`secret_key`, `algorithm`, `access_token_expire_minutes`, `refresh_token_expire_days`),
sin acoplarse a `BaseServiceSettings` ni a un `get_settings` específico.

---

## Abstracciones a reutilizar

| Patrón | Ubicación | Uso en este plan |
|--------|-----------|------------------|
| `BaseDatabaseManager` | `packages/mtcg-common/src/mtcg_common/database.py` | Reemplaza `social/database.py` (chunk 5) |
| `BaseServiceSettings` | `packages/mtcg-common/src/mtcg_common/config.py` | Ya extendido — agregar `internal_api_secret` y guard de prod (chunks 2, 3) |
| `verify_internal_token` (patrón) | `microservices/{catalog,library,ingest,search}/src/.../api/dependencies.py` | Replicar en social (chunk 2) |
| `BaseServiceClient` | `microservices/bff/src/bff_service/services/base_client.py:200` | Ya envía `X-Internal-Token` — solo verificar (chunk 2) |
| `JWTService` | `packages/mtcg-common-security/` (nuevo, ver chunk 5) | Consolidar las 2 copias actuales y consumir desde social |
| ASGI middleware pattern | `microservices/auth/src/auth_service/api/middleware/auth.py` | Modelo estructural del nuevo middleware (chunk 5) |
| `BaseOutboxRelay`, `BaseOutboxRepository`, `BaseConsumer` | `packages/mtcg-nats-common/src/...` | Chunk 6 |
| `BusinessEventEnvelope` | `packages/events/src/mtcg_events/envelope.py` | Chunk 6 |
| Outbox de Library | `microservices/library/src/library_service/{db/outbox.py,nats/publisher.py}` | Plantilla para chunk 6 |

---

## Estado de tests pre-tarea

`Tests: ⚠️ parcial — 33 unit tests de servicios. 0 tests de routes, 0 tests de middleware, 0 tests de repository directo.`

Política TDD por chunk: tests de regresión **antes** del fix (deben FALLAR sin el código nuevo, PASAR con él).

Comando de test del servicio:
```bash
cd /home/desarrollador/ProyectoMagicTCG/microservices/social && source .venv/bin/activate && pytest tests/ -x -q
```

---

## Reglas operativas (todas las sesiones)

1. **Antes de escribir código:** ejecutar el skill `scope-guard` y marcar el flag.
2. **Antes de crear algo nuevo:** revisar abstracciones (tabla de arriba) — `grep -r "class Base" packages/` toma 2 segundos.
3. **Después de cada cambio:** `ruff check .` (warnings = errores).
4. **Después de cada chunk:** ejecutar `test-sample` skill o `pytest tests/ -x -q` directo. 0 tests ejecutados ≠ éxito.
5. **Si toca contratos compartidos:** correr tests de los consumers afectados (chunks 2, 5, 6).
6. **Commits:** formato `{type}: descripción` con `--no-gpg-sign`, sin Co-Authored-By, sin body. Un commit por chunk.
7. **NO ejecutar migraciones Alembic sin permiso explícito del usuario** (regla CLAUDE.md).
8. **NO instalar dependencias sin permiso explícito del usuario** (regla CLAUDE.md).

---

## Chunks

> **Cómo usar este documento entre sesiones:**
> Marcar `[x]` cada checkbox al completarlo. La siguiente sesión retoma desde el
> primer `[ ]` pendiente. Cada chunk termina con un commit que deja el repo
> estable.

---

### Chunk 1 — Fix `_unique_code` no reintenta ✅

**Deuda:** #1 (bug latente — 500 ante colisión de código).
**Impacto:** BAJO.
**Archivos:** `social/services/invite_service.py`, `social/db/repository.py`, `social/tests/test_invite_service.py`.

#### Pre-requisitos
- [x] Ejecutar skill `scope-guard` (o `touch /home/desarrollador/ProyectoMagicTCG/.claude/.scope-guard-done`).

#### Pasos
- [x] **Test que reproduce el bug:** `TestUniqueCodeRetry::test_unique_code_retries_on_collision` y `test_unique_code_raises_after_exhausting_retries` (monkeypatch a `_generate_code`). Verificado: fallaban con `IntegrityError` antes del fix.
- [x] `random.choices` → `secrets.choice` en `services/invite_service.py` (deuda #13 incluida).
- [x] `_unique_code()` reescrito: chequea colisión con `repo.get_invite_code_by_code()` antes de insertar; reintenta hasta 10 veces y luego lanza `RuntimeError`.
- [x] Repo: agregado `get_invite_code_by_code(code: str)` (lookup por código). Los `commit` del repo ya propagan `IntegrityError` sin captura silenciosa.
- [x] Test pasa.

#### Validación
- [x] `ruff check microservices/social/` → All checks passed.
- [x] `pytest microservices/social/tests/ -x -q` → 35 passed (33 originales + 2 nuevos).
- [x] Commit baseline: `2af476c chore: import inicial de social-service` (repo git inicializado en social, antes no existía).
- [x] Commit chunk 1: `37d635d fix: reintento real en InviteService._unique_code() ante colisión`

---

### Chunk 2 — Autorización en `reject_request` y guard de servicio en `/internal/` ✅

**Deuda:** #2 + #3.
**Impacto:** MEDIO.

#### Pasos — sub-chunk 2A: `reject_request` authz ✅ (`8f8b938`)
- [x] Test: rechazo por tercero → `NotRequestRecipientError`.
- [x] Test: rechazo por emisor original → `NotRequestSenderError` (debe usar `cancel_request`).
- [x] Tests adicionales: rechazo de inexistente, rechazo sobre amistad aceptada (no la borra).
- [x] `friend_service.reject_request`: replica patrón de `accept_request` — valida pending + action_user_id != receiver.
- [x] Route: traduce `NotRequestRecipientError` y `NotRequestSenderError` → 403 (mensaje sugiere `DELETE /requests/{id}` cuando es el emisor).

#### Pasos — sub-chunk 2B: `/internal/` con `X-Internal-Token` ✅ (`3b4bbb0` + `849e6d9` infra)
- [x] **Bug latente descubierto y resuelto:** `INTERNAL_API_SECRET` se inyectaba al container desde docker-compose.services.yml:579 pero social no lo leía (pydantic-settings con `env_prefix="SOCIAL_"` solo veía `SOCIAL_INTERNAL_API_SECRET`). Override del field en `social/config.py` para leer `INTERNAL_API_SECRET` directo.
- [x] Decisión: default `""` (skip en dev, consistente con `library/api/dependencies.py:22-23`). El guard duro de prod queda para chunk 3.
- [x] `verify_internal_token` dependency en `social/api/dependencies.py` (clonado de library).
- [x] Quitado `/internal/` de `_PUBLIC_PATHS` en middleware.
- [x] Router `/internal/` con `dependencies=[Depends(verify_internal_token)]`.
- [x] Fixture `app_client` en `tests/conftest.py` (TestClient + secret de test inyectado, `get_settings.cache_clear()` en teardown).
- [x] `tests/test_routes_internal.py`: 403 sin header, 403 con header inválido, 200 con header válido.
- [x] Verificado `microservices/bff/src/bff_service/services/social_client.py:210-220` — ya pasa por `BaseServiceClient` que setea `X-Internal-Token`.
- [x] **Sin cambios en docker-compose:** la env var ya estaba inyectada (services.yml:579).
- [x] `.env.example` documenta `INTERNAL_API_SECRET=` (commit `849e6d9` en repo `infra/`).

#### Validación
- [x] `ruff check microservices/social/` → All checks passed.
- [x] `pytest microservices/social/tests/ -x -q` → 42 passed (39 + 3 nuevos de internal).
- [x] Contract-check BFF: `pytest -x -q -k social_client` → 8 passed, 1160 deselected.

---

### Chunk 3 — Guard de JWT secret/algorithm + INTERNAL_API_SECRET en producción ✅ (`abdd02f`)

**Deuda:** #4 (+ extensión a `internal_api_secret`, pendiente del chunk 2).
**Impacto:** BAJO.
**Archivos:** `social/config.py`, `social/tests/test_config.py` (nuevo).

#### Decisiones
- **Reutilización:** `is_insecure_default` importado de `mtcg_common.security.config_validator` (ya existía).
- **`min_length` del Field:** se mantuvo en 16 (no se subió a 32 como decía el plan — alineado con `auth_service` real, que también tiene 16). El guard estricto de 32 chars vive en el `field_validator`, sólo aplicado en `production`/`staging`.
- **Bonus:** se sumó `field_validator("internal_api_secret")` que en prod/staging exige no-vacío + ≥16 chars + no-default. Esto cierra el cabo suelto del chunk 2B.

#### Cambios
- [x] Imports: `field_validator`, `is_insecure_default`. Constantes `_VALID_JWT_ALGORITHMS`, `_PROD_ENVIRONMENTS`, `_MIN_JWT_SECRET_LENGTH_PROD=32`, `_MIN_INTERNAL_SECRET_LENGTH_PROD=16`.
- [x] `field_validator("jwt_secret_key")`: prod → rechaza default + exige ≥32 chars.
- [x] `field_validator("jwt_algorithm")`: rechaza si no está en `{HS256, HS384, HS512}`.
- [x] `field_validator("internal_api_secret")`: prod → exige no-vacío, no-default, ≥16 chars.

#### Tests (16 nuevos)
- [x] JWT secret default rechazado en prod, secret corto rechazado en prod, válido en prod ok, corto ok en dev.
- [x] `jwt_algorithm` válido (HS256/384/512) y rechazo de `none`/`RS256`/`ES256`/`HS128`/`""`.
- [x] `internal_api_secret` vacío en prod rechazado, corto en prod rechazado, válido en prod ok, vacío en dev ok.

#### Validación
- [x] `ruff check microservices/social/` → All checks passed.
- [x] `pytest microservices/social/tests/ -x -q` → 58 passed (42 + 16 nuevos).

---

### Chunk 4 — Tests de routes faltantes ✅ (`d2a38e8`)

**Deuda:** #15.
**Impacto:** BAJO.
**Archivos:**
- `social/tests/conftest.py` (helper `auth_headers`).
- `social/tests/test_routes_friends.py` (nuevo, 7 tests).
- `social/tests/test_routes_invite.py` (nuevo, 6 tests).
- `social/tests/test_routes_requests.py` (nuevo, 7 tests).

#### Decisiones
- El middleware JWT (`api/middleware/auth.py:12`) cachea `_settings = get_settings()` al import del módulo. Por eso `auth_headers(user_id)` firma el JWT con `auth_module._settings.jwt_secret_key/algorithm` en vez de `get_settings()` actual — garantiza que el token sea aceptado.
- Datos de seed en cada test van vía `db_session` (mismo pool que la fixture, mismo URL). Códigos de invite usan `secrets.token_hex(3).upper()` para evitar colisiones entre runs (deuda #19, tests sin rollback).

#### Cobertura agregada
- **friends:** list (200 + array), remove (204), block (200 + status=blocked), get_profile (403 sin amistad / 404 sin caché / 200 con caché), unauth (401).
- **invite:** get (200), regenerate (200 + código distinto al previo), scan (404 inexistente / 400 propio / 200 con request_sent=True / 200 con request_sent=False cuando ya existe pending).
- **requests:** pending+sent (200 + lista), accept (200 receptor / 403 tercero), reject (204), cancel (204 emisor / 403 no-emisor).

#### Validación
- [x] `ruff check microservices/social/` → All checks passed.
- [x] `pytest microservices/social/tests/ -q` → **78 passed** (58 previos + 20 nuevos).
- [x] `manifest.yaml`: `testing.counts.social: 33` → `78`; `total: 2375` → `2420`.

---

### Chunk 5 — Crear paquete `mtcg-common-security` y consolidar JWTService ✅

**Deuda:** #7 + #8.
**Impacto:** ALTO (toca auth, bff, social).
**Estado final:** completado en 5 sub-commits (`4122eb6` package, `d7471ab` auth, `4305c20` bff, `d70d241` social, docs).

**Decisiones tomadas:**
- Excepciones tipadas propias en el paquete (`InvalidTokenError`, `ExpiredTokenError`, `WrongTokenTypeError`) en vez de `jwt.InvalidTokenError`. `ExpiredTokenError` y `WrongTokenTypeError` heredan de `InvalidTokenError`, así que `except InvalidTokenError` sigue siendo el catch-all correcto.
- Shims en auth/bff/social que re-exportan + ofrecen `get_jwt_service()` con config inyectada. **No se eliminan los shims en este chunk** — la decisión es mantenerlos para minimizar diff (el TODO está marcado en cada shim para una limpieza futura opcional).
- `social/api/middleware/auth.py`: ahora instancia el service lazy (no cachea al import). Eso eliminó el workaround de `auth_headers` del chunk 4 — ahora firma con `get_settings()` actual.
- `bff/test_websocket.py:907`: el mock cambió de `patch("...routes.JWTService")` a `patch("...routes.get_jwt_service")` porque la instanciación pasó a usar la factory.
- En tests: secretos de ≥48 bytes para evitar `InsecureKeyLengthWarning` (RFC 7518 §3.2 para HS384/HS512).

**No se incluyó en este chunk:** la migración a `BaseDatabaseManager` que el plan original mezclaba en 5D — queda como ítem aparte (la deuda #21 sigue abierta como backlog).


**Archivos:**
- `packages/mtcg-common-security/` (nuevo paquete completo)
- `microservices/auth/pyproject.toml`, `microservices/auth/src/auth_service/security/jwt.py` (shim o eliminación)
- `microservices/bff/pyproject.toml`, `microservices/bff/src/bff_service/security/jwt.py` (shim o eliminación)
- `microservices/social/pyproject.toml`, `microservices/social/src/social_service/api/middleware/auth.py`, `microservices/social/src/social_service/database.py`
- `manifest.yaml` (registrar nuevo package)
- `architecture.md` (mover JWTService a mtcg-common-security)
- Tests existentes de auth y bff (no deberían romperse)

#### Pre-requisitos
- [ ] `scope-guard` flag.
- [ ] **Confirmación del usuario** sobre creación de nuevo package y dependencias agregadas a `pyproject.toml` de auth, bff y social.
- [ ] Leer `microservices/auth/src/auth_service/security/jwt.py` y `microservices/bff/src/bff_service/security/jwt.py` para identificar diferencias entre ambas copias antes de fusionarlas.

#### Pasos — sub-chunk 5A: Crear `mtcg-common-security`
- [ ] Crear `packages/mtcg-common-security/pyproject.toml`. Deps: `pydantic>=2`, `pyjwt>=2.8.0`. NO depender de `mtcg-common`.
- [ ] Crear `src/mtcg_common_security/__init__.py` con re-exports.
- [ ] Mover `JWTService`, `TokenPayload`, `TokenPair` a `src/mtcg_common_security/jwt.py`. **Cambio importante:** desacoplar de `auth_service.config.get_settings()` — el constructor recibe los parámetros de config como argumentos.
- [ ] Crear `src/mtcg_common_security/exceptions.py` con `InvalidTokenError`, `ExpiredTokenError`, `WrongTokenTypeError`.
- [ ] Tests del package (en `packages/mtcg-common-security/tests/`): cubrir creación, validación, expiración, rechazo de refresh-as-access.
- [ ] Validación: `pytest packages/mtcg-common-security/tests/ -x -q`
- [ ] Sub-commit (en repo del package): `feat: paquete mtcg-common-security con JWTService`

#### Pasos — sub-chunk 5B: Migrar `auth_service`
- [ ] Agregar `mtcg-common-security` a `microservices/auth/pyproject.toml` (con confirmación).
- [ ] Reemplazar `auth_service/security/jwt.py` por shim que re-exporta desde `mtcg_common_security`. (Decisión: ¿shim o full delete? Recomiendo shim al inicio para minimizar diff de imports en otros archivos del auth, después borrar en commit separado.)
- [ ] Adaptar `get_jwt_service()` para inyectar config desde `auth_service.config`.
- [ ] Correr suite completa de auth: `cd microservices/auth && pytest tests/ -x -q` (esperado: 1031 tests verdes).
- [ ] Sub-commit (auth): `refactor: usar JWTService de mtcg-common-security`

#### Pasos — sub-chunk 5C: Migrar `bff`
- [ ] Agregar `mtcg-common-security` a `microservices/bff/pyproject.toml` (con confirmación).
- [ ] Reemplazar `bff_service/security/jwt.py` por shim.
- [ ] Verificar `websocket_compat.py:19` y `routes.py:20` siguen funcionando (importan vía shim).
- [ ] Correr suite de bff: `cd microservices/bff && pytest tests/ -x -q` (esperado: 1031 tests verdes).
- [ ] Sub-commit (bff): `refactor: usar JWTService de mtcg-common-security`

#### Pasos — sub-chunk 5D: Migrar `social` (consume + DBManager)
- [ ] Agregar `mtcg-common-security` a `microservices/social/pyproject.toml`.
- [ ] Reemplazar `api/middleware/auth.py`: `jwt.decode` plano → `JWTService.validate_access_token()`. Esto resuelve también: rechazar refresh tokens, validar expiración, validar claims.
- [ ] Tests `test_middleware_auth.py` (nuevo): refresh-rejected, access-aceptado, expirado, sin claims __REDACTADO_AUTH__s, signature inválida.
- [ ] Reemplazar `social/database.py`: `class SocialDatabaseManager(BaseDatabaseManager)` con singleton; quitar globals `_engine`, `_async_session_maker`.
- [ ] Adaptar `tests/conftest.py` para usar el nuevo manager.
- [ ] Correr suite social: `cd microservices/social && pytest tests/ -x -q`.
- [ ] Sub-commit (social): `refactor: usar BaseDatabaseManager y JWTService de mtcg-common-security`

#### Pasos — sub-chunk 5E: Manifests
- [ ] Update `manifest.yaml`: registrar `packages/mtcg-common-security` en `repos:` y `shared_packages_dir`.
- [ ] Update `architecture.md`: mover entrada `JWTService` a la nueva ubicación. Agregar nota: "Migración 2026-04 — antes vivía duplicado en auth y bff".
- [ ] Sub-commit (raíz): `docs: registrar mtcg-common-security en manifest y architecture`

#### Validación final del chunk 5
- [ ] `pytest packages/mtcg-common-security/tests/ -x -q` ✅
- [ ] `pytest microservices/auth/tests/ -x -q` ✅
- [ ] `pytest microservices/bff/tests/ -x -q` ✅
- [ ] `pytest microservices/social/tests/ -x -q` ✅
- [ ] `cd infra && make test-integration` (impacto ALTO obliga integration tests).

---

### Chunk 6 — Eventos NATS sociales (deuda #9) ✅

**Deuda cerrada:** #9. **Diferida a backlog:** #10 (sync UserProfileCache vía `evt.auth.user_updated.v1`).
**Impacto:** ALTO (contrato nuevo: `evt.social.*`).
**Sesión:** 2026-05-02.

**Sub-commits:**
- 6A — `99dd10c` (events) — schemas evt.social.*
- 6B — `1815f9b` (social) — deps mtcg-events + mtcg-nats-common, registrar outbox en metadata
- 6C — `cc59311` (social) — `SocialOutboxRepository` + tests
- 6D — `76fcd31` (social) — `FriendService` emite eventos al outbox tras cada mutador (4 eventos)
- 6E — `fb75c79` (social) + `5d55d94` (infra) — `SocialOutboxRelay` + CLI + service en docker-compose.workers.yml
- 6F — solo docs (manifest, architecture, plan, backlog)

**Decisiones tomadas durante el chunk** (vs plan original):
- **Tabla outbox:** se reusa `outbox_event_unified` (unificada por `service_name`) en lugar de crear una `social_outbox`. NO requiere migración nueva.
- **Eventos:** se agregaron **4** en lugar de 3 (se sumó `evt.social.friendship_request_sent.v1` por solicitud del usuario).
- **Consumer NATS:** se omitió. Sin `evt.auth.user_updated.v1` (que NO existe en `packages/events/`) no hay nada que consumir todavía. Movido al backlog.
- **Atomicidad outbox/cambio de estado:** best-effort (commit del outbox tras cambio). No es transaccional por la deuda #11 (repository commitea por método). Anotado en backlog.
- **Refactor `FriendService`:** signature ahora es `FriendService(repo, *, outbox=None)` — backward-compatible. Tests existentes siguen funcionando.

**Validación final:**
- `pytest packages/events/tests/ -W error` → 48/48
- `pytest microservices/social/tests/ -x -q` → 93/93

---

### Chunk 6 — Plan original (referencia histórica)

**Deuda:** #9 + #10.
**Impacto:** ALTO (contrato nuevo: `evt.social.*`).
**Archivos:**
- `packages/events/src/mtcg_events/events/social.py` (nuevo)
- `packages/events/src/mtcg_events/events/__init__.py` (registrar)
- `microservices/social/src/social_service/db/models.py` (agregar `social_outbox`)
- `microservices/social/src/social_service/db/outbox.py` (nuevo)
- `microservices/social/src/social_service/nats/__init__.py` (nuevo)
- `microservices/social/src/social_service/nats/consumer.py` (nuevo)
- `microservices/social/src/social_service/nats/handlers.py` (nuevo)
- `microservices/social/src/social_service/nats/publisher.py` (nuevo)
- `microservices/social/src/social_service/services/friend_service.py` (publicar eventos)
- `microservices/social/src/social_service/main.py` (CLI: `consumer`, `outbox-relay`)
- `infra/alembic/versions/<nueva>.py` (migración tabla `social_outbox`)
- `manifest.yaml` (`social.has_nats_consumer: true`, `has_outbox: true`, `dependencies` nuevas)
- `architecture.md` (diagrama de eventos)
- `infra/docker-compose.workers.yml` (servicios `social-consumer`, `social-outbox-relay`)

#### Pre-requisitos
- [ ] `scope-guard` flag.
- [ ] **Pregunta abierta al usuario:** ¿`evt.auth.user_updated.v1` ya existe? Verificar `packages/events/src/mtcg_events/events/`. Si no existe, agregar a auth amplía el scope — pedir confirmación.
- [ ] **Pregunta abierta al usuario:** confirmar permiso para generar migración Alembic (NO ejecutarla, solo generar).
- [ ] **Pregunta abierta al usuario:** confirmar diff de docker-compose.

#### Pasos
- [ ] Crear schemas en `packages/events/src/mtcg_events/events/social.py`:
  - `evt.social.friendship_accepted.v1` (user_id_1, user_id_2, accepted_at)
  - `evt.social.friendship_removed.v1` (user_id_1, user_id_2, removed_by, removed_at)
  - `evt.social.user_blocked.v1` (blocker, blocked, blocked_at)
- [ ] Tests del schema en `packages/events/tests/`.
- [ ] Agregar tabla `social_outbox` (idéntica al `library_outbox`) en `social/db/models.py`.
- [ ] Generar migración Alembic (no ejecutar).
- [ ] `social/db/outbox.py`: `class SocialOutboxRepository(BaseOutboxRepository)`.
- [ ] `social/nats/publisher.py`: `class SocialOutboxRelay(BaseOutboxRelay)`.
- [ ] `social/nats/consumer.py`: `class UserProfileConsumer(BaseConsumer)` que escucha `evt.auth.user_updated.v1` y refresca `UserProfileCache`. Idempotente vía `idempotency_key`.
- [ ] `social/services/friend_service.py`: en `accept_request`, `remove_friend`, `block_user`, `cancel_request` (post-aceptación), llamar `outbox.append(...)` en la **misma transacción** del cambio de estado.
- [ ] `social/main.py`: agregar `@cli.command()` para `consumer` y `outbox-relay`.
- [ ] Tests TDD:
  - Unit: `friend_service.accept_request` deja un evento en outbox.
  - Integration (con NATS de test, puerto 4223): outbox-relay publica el evento.
  - Integration: consumer refresca `UserProfileCache` ante un evento mock.
- [ ] Update `manifest.yaml`:
  - `social.has_nats_consumer: true`
  - `social.has_outbox: true`
  - `contracts.dependencies` nuevas entradas
  - `testing.counts.social` actualizado
- [ ] Update `architecture.md`: diagrama de flujo incluye los nuevos eventos sociales.
- [ ] Update `infra/docker-compose.workers.yml`: servicios `social-consumer`, `social-outbox-relay` (con confirmación del usuario).

#### Validación final del chunk 6
- [ ] `pytest packages/events/tests/ -x -q`
- [ ] `pytest microservices/social/tests/ -x -q`
- [ ] `cd infra && make test-integration` (NATS en 4223 obligatorio).
- [ ] Commit: `feat: emisión de eventos sociales y sync de UserProfileCache vía NATS`

---

## Post-feature (al cerrar todos los chunks)

- [ ] Skill `integration-gate` con intensidad ALTO (suite completa + integration tests + health checks de social, auth, bff).
- [ ] Skill `manifest-sync` (chunks 5 y 6 cambiaron arquitectura — nuevo package, eventos nuevos, DB shape cambió).
- [ ] Verificar que nada en el backlog del análisis original quedó tapado.

---

## Backlog (no incluido en este plan, pendiente para sesiones futuras)

Hallazgos de la auditoría que no se cubren acá pero conviene tener listados:

- #5 `/invite/scan` no transaccional (`api/routes/invite.py:39-74`) → **resuelto en B3** (`/scan` ahora usa `FriendServiceDep`; el envío de solicitud + outbox quedan atómicos en la sesión inyectada).
- #6 `_unique_code` con `random` no criptográfico → **resuelto en chunk 1** (incluido como free win).
- #10 **Sync de `UserProfileCache` desde auth** → **resuelto en B6**. Implementado `evt.auth.user_updated.v1` en `packages/events/`, outbox+relay en `auth` (B6B, commit `auth@68c06b9`), `UserProfileConsumer` en `social` (B6C, commit `social@1fca775`), y workers `auth-outbox-relay` + `social-user-profile-consumer` en compose (B6D). Emisión es atómica con el commit de `register`/`update_profile`; el consumer hace UPSERT del par `(full_name, avatar_id)` sin tocar campos agregados (`total_cards`, `total_decks`, `primary_game`).
- #11 `repository.py` hace `commit` por método → **resuelto en B3**. `create_friendship`/`update_friendship_status`/`delete_friendship`/`create_invite_code`/`deactivate_and_replace_invite_code` ahora hacen `flush` y delegan `commit` al caller. `FriendService._emit_and_commit` queda atómico (insert al outbox + commit en la misma transacción que el cambio de estado).
- #13 `random.choices` → `secrets.choice` → **resuelto en chunk 1**.
- #14 CORS `allow_origins=["*"]` + `allow_credentials=True` (`main.py:77-83`) → **resuelto en B2** (`cors_allowed_origins` configurable, default localhost dev).
- #16 `init_db` se llama dos veces — **resuelto en chunk 5D** (al usar `BaseDatabaseManager`).
- #17 Settings cargado en import-time (parcialmente curado en chunk 5) → **resuelto en B4**. Eliminadas las asignaciones `_settings = get_settings()` / `settings = get_settings()` a nivel módulo en `database.py`, `main.py` e `invite_service.py`. Cada función llama `get_settings()` cuando lo necesita; `get_settings` mantiene `lru_cache` para evitar el costo de re-validación.
- #18 Inconsistencia Python target (`>=3.11` vs `target-version = "py312"`) → **resuelto en B1** (alineado a `>=3.12`).
- #19 Tests sin rollback por test → **resuelto en B5**. Fixture autouse `_isolate_social_tables` en `conftest.py` que hace `TRUNCATE` de las tres tablas sociales (`social_friendship`, `social_invite_code`, `social_user_profile_cache`) + `DELETE FROM outbox_event_unified WHERE service_name='social'` después de cada test. Tiempo de la suite social subió de ~4.5s a ~9s — aceptable. Limpiados los workarounds `limit=10000` (ahora `limit=10`/`limit=50`). Nota: la solución elegida fue cleanup post-test en lugar de rollback con savepoints (que requería migrar `app_client` de `TestClient` sync a `httpx.AsyncClient` para compartir conexión). El cleanup es robusto para tests directos y vía API por igual.
- #20 `is_active` columna muerta en `InviteCode` → **resuelto en B2** (drop de columna + migración `e2f3a4b5c6d7`).
- #21 `update_friendship_status` sin guard de `None` → **resuelto en B1** (`FriendshipNotFoundError`).
- #22 `_canonical` con check constraint frágil sobre `::text` → **resuelto en B1** (CHECK con UUID nativo + migración `e1f2a3b4c5d6`).
- #23 Sin `/metrics` Prometheus (declarado en deps, no usado) → **resuelto en B2** (endpoint `/metrics` usando `mtcg_common.metrics.metrics_endpoint`).
- #24 Logging structlog declarado pero no usado → **resuelto en B2** (`_configure_structlog` en `lifespan` con JSON renderer).
- #26 **Backfill de `UserProfileCache` para usuarios pre-existentes en `auth_user`.** → **resuelto en 2026-05-03**. CLI `python -m auth_service.main backfill-user-profile-cache` (con `--dry-run`, `--batch-size`, `--user-id` repetible) en `microservices/auth/src/auth_service/services/backfill.py`. Itera `auth_user` y emite `evt.auth.user_updated.v1(created=False)` por cada uno al outbox de auth. Idempotente: `event_id = uuid5(NAMESPACE, user_id)` colisiona contra `UNIQUE(service_name, event_id)` en corridas repetidas y se cuenta como skip. El `auth-outbox-relay` los publica y el `social-user-profile-consumer` hace UPSERT en `social_user_profile_cache`. Tests en `tests/test_backfill.py` (4 casos: emite por user, idempotencia, dry-run, batching). Operativa en dev: `docker compose -f docker-compose.workers.yml --profile workers up -d auth-outbox-relay social-user-profile-consumer` y luego ejecutar el comando dentro del container `mtcg-auth`.

- #25 **DB de dev (`mtcg`) desalineada con alembic.** Descubierto al ejecutar B1/B2 — la DB tenía `alembic_version = b1c2d3e4f5a6` pero ya tenía tablas sociales creadas por `Base.metadata.create_all` y le faltaban migraciones más recientes. Reconciliado a mano (CREATE INDEX + `alembic stamp c3d4e5f6a7b8` + `alembic upgrade head`). → **auditado y cerrado en 2026-05-03**. Verificación: (1) `alembic_version` en `mtcg` está en `e2f3a4b5c6d7` (HEAD), (2) `grep -rn "metadata.create_all" microservices/ packages/` devuelve sólo dos hits, ambos en `tests/conftest.py` (auth y social), que es el patrón correcto para el setup in-memory de tests, (3) `init_db()` en cada servicio (auth, social, catalog, vector, rules, search, bff) crea sólo el engine — ninguno toca el schema. La causa raíz original (servicio social emitiendo `create_all` al arrancar) ya no existe en main; el código actual delega 100% el schema a alembic. **Regla**: cualquier servicio que necesite crear tablas en arranque debe hacerlo vía alembic, nunca con `Base.metadata.create_all`.
- **Refactor signature `FriendService` (introducido en chunk 6D).** → **resuelto en B3**. Constructor ahora es `FriendService(repo, outbox)` con `outbox` posicional y obligatorio. `_emit` se renombró a `_emit_and_commit`. Tests legacy "sin outbox" eliminados.

---

## Tracking de progreso entre sesiones

| Chunk | Estado | Sesión | Commit |
|-------|--------|--------|--------|
| 1 — `_unique_code` | ✅ Completado | 2026-04-29 | `37d635d` |
| 2 — Authz + `/internal/` | ✅ Completado | 2026-04-29 | `8f8b938` (2A), `3b4bbb0` (2B social), `849e6d9` (infra .env.example) |
| 3 — JWT secret guard | ✅ Completado | 2026-04-29 | `abdd02f` |
| 4 — Tests de routes | ✅ Completado | 2026-05-02 | `d2a38e8` |
| 5A — Package `mtcg-common-security` | ✅ Completado | 2026-05-02 | `4122eb6` (mtcg-common-security) |
| 5B — Migrar auth | ✅ Completado | 2026-05-02 | `d7471ab` (auth) |
| 5C — Migrar bff | ✅ Completado | 2026-05-02 | `4305c20` (bff) |
| 5D — Migrar social | ✅ Completado | 2026-05-02 | `d70d241` (social) |
| 5E — Manifests + architecture | ✅ Completado | 2026-05-02 | (sólo docs) |
| 6A — Schemas evt.social.* | ✅ Completado | 2026-05-02 | `99dd10c` (events) |
| 6B — Deps social + registrar outbox | ✅ Completado | 2026-05-02 | `1815f9b` (social) |
| 6C — `SocialOutboxRepository` | ✅ Completado | 2026-05-02 | `cc59311` (social) |
| 6D — `FriendService` emite eventos | ✅ Completado | 2026-05-02 | `76fcd31` (social) |
| 6E — `SocialOutboxRelay` + CLI + compose | ✅ Completado | 2026-05-02 | `fb75c79` (social), `5d55d94` (infra) |
| 6F — Manifests + architecture + backlog | ✅ Completado | 2026-05-02 | (sólo docs) |
| 6 — Sync UserProfileCache (deuda #10) | ⏳ Diferido al backlog | — | — |
| Post-feature | ⏳ Pendiente | — | — |
