# Tenant Governance — Uso de tenant_id en Vitriol TCG

**Estado:** ✅ Completo | **Fecha:** 2026-04-03 | **Última actualización:** 2026-04-06 | **Prioridad:** Pre-requisito para Social Service

## 1. Resumen

Documento de referencia sobre cómo se usa `tenant_id` en cada servicio, qué gaps existen, y qué debe cambiar para soportar el sistema de amigos correctamente.

## 2. Modelo Actual

### Cada usuario = 1 tenant

En el sistema actual, cada `AuthUser` genera su propio `tenant_id` (UUID aleatorio en `default=uuid4`). No hay tenant compartido entre usuarios.

```
AuthUser:
  id: UUID          # Identificador del registro de auth
  tenant_id: UUID   # "Organización" del usuario (siempre único por usuario)
  user_id: UUID     # Identificador del usuario dentro del tenant
```

### Propagación

```
Flutter → BFF (JWT con tenant_id + user_id)
       → BFF middleware extrae del JWT
       → BFF agrega headers X-Tenant-ID, X-User-ID
       → Services downstream leen headers
```

## 3. Uso por Servicio

### Auth Service (futuro, hoy en BFF)

| Aspecto | Estado |
|---|---|
| Crea `tenant_id` | ✅ En registro (`uuid4()`) |
| Crea `user_id` | ✅ En registro (`uuid4()`) |
| Incluye en JWT | ✅ `tenant_id` y `user_id` en el payload |
| Tabla `tenant` | ✅ Se crea registro al registrar usuario |
| **Uso real** | **Identidad pura. No filtra datos.** |

### BFF Gateway

| Aspecto | Estado |
|---|---|
| Extrae `tenant_id`/`user_id` del JWT | ✅ `JWTAuthMiddlewareASGI` → `scope["state"]` |
| Inyecta `X-Tenant-ID`, `X-User-ID` | ✅ `BaseServiceClient._build_headers()` |
| Inyecta `X-Internal-Token` | ✅ Shared secret para autenticación inter-servicio (2026-04-06) |
| Skip paths JWT middleware | ✅ Exact match, solo rutas propias del BFF (2026-04-06) |
| **Uso real** | **Gateway. Genera y propaga headers de identidad.** |

### Library Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ✅ Obligatorio, 422 si falta |
| Lee `X-User-ID` | ✅ Obligatorio, 401 si falta (2026-04-06) |
| Valida `X-Internal-Token` | ✅ `validate_internal_token()` (2026-04-06) |
| Columna `tenant_id` | ✅ En `UserLibrary`, `Deck` |
| Índices por tenant | ✅ `idx_user_library_tenant`, `idx_deck_tenant` |
| Filtra queries por tenant | ✅ Todas las operaciones CRUD |
| Auto-provisiona tenant | ⚠️ `_ensure_tenant_exists()` — log warning si auto-provisiona (2026-04-06) |
| Rate limiting por tenant | ✅ `RateLimitMiddleware` |
| **Uso real** | **Activo. Único servicio con aislamiento real.** |

### Catalog Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ✅ Obligatorio en prod |
| Valida `X-Internal-Token` | ✅ `validate_internal_token()` (2026-04-06) |
| Columna `tenant_id` | ⚠️ Solo en `OutboxEvent` (metadata) |
| Filtra datos por tenant | ❌ No — el catálogo es global |
| **Uso real** | **Trazabilidad en eventos. Datos compartidos.** |

**Justificación:** El catálogo de cartas (MTG, Lairen) es global. No tiene sentido aislar por tenant. El `tenant_id` en el outbox es para correlación de eventos.

### Search Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ✅ Con fallback a `default_tenant_id` |
| Valida `X-Internal-Token` | ✅ `validate_internal_token()` (2026-04-06) |
| Filtra Meilisearch por tenant | ❌ No |
| Usa tenant para algo | ⚠️ Solo logging (`"tenant_id": str(tenant_id)`) |
| **Uso real** | **Infraestructura. No filtra datos.** |

**Gap:** Si en el futuro se quiere aislar búsquedas por usuario (ej: "buscar solo en mi colección"), se necesitará filtrar por `X-User-ID` en Meilisearch. Hoy la búsqueda es sobre el catálogo global.

### Rules Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ❌ No |
| Necesita tenant | ❌ No — las reglas son globales por juego |
| **Uso real** | **No aplica.** |

### Ingest Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ✅ Obligatorio, 422 si falta |
| Lee `X-User-ID` | ✅ Obligatorio, 401 si falta |
| Valida `X-Internal-Token` | ✅ `validate_internal_token()` (2026-04-06) |
| **Uso real** | **Batch ingestion. Filtra por tenant en outbox.** |

### OCR Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ❌ No |
| Necesita tenant | ❌ No — OCR es stateless |
| **Uso real** | **No aplica.** |

### Vector Service

| Aspecto | Estado |
|---|---|
| Lee `X-Tenant-ID` | ❌ No (vía consumer NATS, no HTTP) |
| Filtra embeddings por tenant | ❌ No — embeddings son del catálogo global |
| **Uso real** | **No aplica para catálogo. Podría aplicar para embeddings de colección.** |

## 3b. Infraestructura de Seguridad (2026-04-06)

### Nginx — Aislamiento de rutas internas

Las rutas directas a servicios downstream (`/library/`, `/catalog/`, `/search/`, `/ingest/`, `/rules/`) **ya no están expuestas** en el server block HTTPS público (puerto 443). Solo son accesibles mediante:

1. **Server block interno (puerto 8080):** Solo accesible desde la red Docker (`allow 192.0.2.8/12; 192.0.2.11/16; deny all`). Sin mapeo al host.
2. **Red interna Docker:** El BFF se comunica directamente con los downstream vía URLs internas (`http://library:8002`, etc.), sin pasar por nginx.

### Shared Secret Inter-Servicio

El BFF inyecta un header `X-Internal-Token` con un shared secret (`INTERNAL_API_SECRET`). Los servicios downstream lo validan en su dependency `validate_internal_token()`:

- **Modo dev** (env var vacía): validación salteada, funciona como antes.
- **Modo prod** (env var seteada): requests sin token válido reciben 403.

**Env var:** `INTERNAL_API_SECRET` — configurada en docker-compose para BFF + library + catalog + search + ingest.

**Servicios que validan:** Library, Catalog, Search, Ingest.
**Servicios que NO validan:** Rules (no lee X-Tenant-ID), OCR (stateless), Auth (usa JWT propio), Vector (solo NATS).

## 4. Diagrama de Flujo tenant_id

```
                    ┌──────────────┐
                    │ Auth Service │
                    │              │
                    │ Crea tenant  │
                    │ Crea user    │
                    │ Emite JWT    │
                    └──────┬───────┘
                           │ JWT {tenant_id, user_id}
                           ▼
                    ┌──────────────┐
                    │  BFF Gateway │
                    │              │
                    │ Middleware:  │
                    │ extrae JWT   │
                    │ agrega       │
                    │ X-Tenant-ID  │
                    │ X-User-ID    │
                    │ X-Internal-  │
                    │ Token        │
                    └──────┬───────┘
                           │ Headers: X-Tenant-ID, X-User-ID, X-Internal-Token
              ┌────────────┼────────────┬────────────┐
              ▼            ▼            ▼            ▼
       ┌────────────┐ ┌─────────┐ ┌─────────┐ ┌──────────┐
       │  Library   │ │ Catalog │ │ Search  │ │  Social  │
       │            │ │         │ │         │ │ (futuro) │
       │ ✅ Filtra  │ │ ⚠️ Log  │ │ ⚠️ Log  │ │ ✅ Filtra│
       │ por tenant │ │         │ │         │ │ por user │
       │ ✅ Token   │ │ ✅ Token│ │ ✅ Token│ │ ✅ Token │
       └────────────┘ └─────────┘ └─────────┘ └──────────┘
```

## 5. Problema: tenant_id vs user_id para Social

### El caso

Cuando el usuario A quiere ver los mazos del usuario B:
1. A pide `GET /api/v1/social/friends/{B_id}/decks`
2. BFF verifica si A es amigo de B (via Social Service)
3. BFF llama a Library: `GET /library/decks?owner=B&visibility=true`
4. Library filtra por `tenant_id` de B + `visibility=true`

### Problema

Library filtra por `tenant_id`, pero hoy **cada usuario tiene un tenant único**. Esto funciona, pero la semántica es confusa:
- `tenant_id` = organización (multi-tenancy)
- `user_id` = usuario dentro de la organización

En la práctica, hoy `tenant_id` se usa como identificador de usuario porque `tenant_id == user_id` en términos de unicidad.

### Decisión: Mantener el modelo actual

No refactorizar `tenant_id` ahora. La relación 1:1 usuario-tenant funciona y Library ya filtra correctamente. Para el Social Service:

- **Amistad se basa en `user_id`** (no `tenant_id`)
- **BFF resuelve**: `user_id` → `tenant_id` via Auth Service → pasa `X-Tenant-ID` correcto a Library
- **Library no cambia**: sigue filtrando por `tenant_id` como hoy

Si en el futuro se agregan organizaciones reales (ej: una tienda de TCG con múltiples empleados), se revisitará este modelo.

## 6. Qué cambia con el Social Service

### Social Service — Uso de tenant_id

| Aspecto | Decisión |
|---|---|
| Lee `X-Tenant-ID` | ✅ Para identificar al usuario que hace la request |
| Lee `X-User-ID` | ✅ Para identificar al usuario que hace la request |
| Valida `X-Internal-Token` | ✅ `validate_internal_token()` (2026-04-06) |
| Tabla `friendship` | Basada en `user_id` (no `tenant_id`) |
| Tabla `invite_code` | Vinculada a `user_id` |
| Filtra por tenant | ❌ No — las amistades son cross-tenant por definición |

**Importante:** La amistad es una relación entre `user_id`s, no entre `tenant_id`s. Un usuario A (tenant X) puede ser amigo del usuario B (tenant Y). Social Service no necesita `tenant_id` para operar, solo `user_id`.

### Library — Cambios menores

Se agregan dos campos nuevos:

| Tabla | Campo | Tipo | Default |
|---|---|---|---|
| `deck` | `is_visible` | `Boolean` | `false` |
| `library_item` | `is_for_sale` | `Boolean` | `false` |

Estos campos son por-item, no por-tenant. El filtrado lo hace el BFF cuando orquesta:

```
BFF recibe: GET /api/v1/social/friends/{friend_id}/decks
BFF verifica: A es amigo de B? (Social Service)
BFF llama Library: GET /library/decks?tenant_id={B.tenant_id}&user_id={B.user_id}&is_visible=true
BFF filtra: solo devolver mazos donde is_visible=true
```

## 7. Checklist por Servicio (post-refactor)

### Todo servicio downstream debe:
- [x] Leer `X-Tenant-ID` y `X-User-ID` desde headers (dependency)
- [x] Usar `tenant_id` para aislar datos cuando corresponda (Library: sí, Catalog: no)
- [x] Tener fallback a `default_tenant_id` para desarrollo/testing
- [x] **Validar `X-Internal-Token`** — Shared secret para verificar origen BFF (2026-04-06)
- [x] **Rutas internas aisladas** — Nginx no expone `/library/`, `/catalog/` etc. al público (2026-04-06)

### ~~Gap de seguridad~~ — Resuelto (2026-04-06)

~~Los servicios downstream confían ciegamente en los headers. Si alguien accede directamente a `/library/`, `/catalog/` via nginx, puede enviar headers arbitrarios.~~

**Resolución:**
1. Las rutas internas ya no se exponen en el server block HTTPS público de nginx. Solo un server block interno (puerto 8080) sin mapeo al host.
2. El BFF inyecta `X-Internal-Token` con shared secret. Los downstream validan el token antes de procesar cualquier request.
3. En modo dev (sin `INTERNAL_API_SECRET`), la validación se saltea para no romper el flujo de desarrollo.
4. Library: `X-User-ID` es obligatorio (401 si falta). Eliminado fallback `"default-user"`.
5. Library: `_ensure_tenant_exists()` loguea `warning` al auto-provisionar (monitoreo).
6. BFF JWT middleware: skip paths usa exact match (no `startswith`). Solo rutas propias del BFF.

## 8. Orden de Desarrollo

1. **Antes de tocar nada:** Leer este documento completo
2. **Refactor BFF:** Seguir `docs/REFACTOR_BFF_AUTH_SERVICE.md`
3. **Verificar tenant propagation:** Confirmar que Library sigue funcionando con el Auth Service extraído
4. **Crear Social Service:** Seguir `docs/SOCIAL_SERVICE_SPEC.md`
5. **Agregar campos a Library:** `is_visible` en Deck, `is_for_sale` en LibraryItem

## 9. Dependencias

- **Bloqueado por:** Ninguno (es documentación)
- **Bloquea:** Social Service (necesita entender el modelo de tenant)
- **Orden:** `REFACTOR_BFF_AUTH_SERVICE.md` → **este documento** → `SOCIAL_SERVICE_SPEC.md`
