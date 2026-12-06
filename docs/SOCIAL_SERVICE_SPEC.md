# Social Service — Especificación Técnica

> **COMPLETADO** — Todos los chunks implementados.

**Estado:** ✅ Completado | **Fecha inicio:** 2026-04-28 | **Fecha fin:** 2026-04-29 | **Prioridad:** Activa

| Chunk | Descripción | Estado |
|-------|-------------|--------|
| 1 | Tests TDD (test_invite_service, test_friend_service) | ✅ Completado |
| 2 | Skeleton: config, database, main, db/models | ✅ Completado |
| 3 | Lógica: repository, invite_service, friend_service | ✅ Completado |
| 4 | Routes: invite, requests, friends, internal | ✅ Completado |
| 5 | Migración Alembic — tablas social | ✅ Completado |
| 6 | Migración Alembic — campos library | ✅ Completado |
| 7 | Library Service: is_visible + is_for_sale | ✅ Completado |
| 8 | BFF: config, social_client, routes/social | ✅ Completado |
| 9 | Infra: docker-compose.services.yml | ✅ Completado |

## 1. Resumen

Microservicio para gestión de relaciones sociales entre usuarios: amistades, solicitudes, códigos de invitación, y visibilidad de contenido (mazos públicos, cartas en venta).

**Dependencias previas:**
- Auth Service creado (ver `docs/REFACTOR_BFF_AUTH_SERVICE.md`)
- Tenant governance revisado (ver `docs/TENANT_GOVERNANCE.md`)

## 2. Decisiones de Diseño

| Decisión | Elección | Justificación |
|---|---|---|
| Tipo de relación | Mutual (ambos aceptan) | Consistente con privacidad de datos |
| Discovery | QR con código corto | No expone email, cómodo en persona |
| Uso del QR | Ilimitado, regenerable | Es un contacto permanente |
| Flujo | Aprobación requerida | Evita sorpresas, base para bloqueo |
| Eliminar + bloquear | Sí | El bloqueo previene solicitudes repetidas |
| Modelo de amistad | 1 fila por relación (`user_id_1 < user_id_2`) | Grafo canónico, permite "amigos en común" |
| Notificaciones | WebSocket (reutilizar infra de import) | Ya existe, sin setup nuevo |
| Visibilidad | `is_visible` en Deck, `is_for_sale` en LibraryItem | Granularidad por item |
| Límite de amigos | Sin límite | Contexto TCG local, crecimiento natural |
| Perfil de amigo | Nombre + avatar + stats agregados | Inofensivo, da vida al perfil |
| Dónde vive el dato | Social Service (DB propia) | Separación de Auth, puede crecer |
| Library check | BFF orquesta + header a Library | Library no conoce amistades |

## 3. Arquitectura

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              Nginx                                          │
│  /api/v1/auth/*   → Auth Service   (8008)                                   │
│  /api/v1/social/* → BFF Gateway    (8000) → Social Service (8009)           │
│  /api/v1/library/* → BFF Gateway   (8000) → Library Service (8002)          │
└─────────────────────────────────────────────────────────────────────────────┘

┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│ Auth Service │     │ BFF Gateway  │     │   Flutter    │
│              │     │              │     │              │
│ /auth/*      │     │ Middleware:  │◀────│ QR scanner   │
│ Users, JWT   │     │ JWT → user   │     │ Friend list  │
│              │     │              │     │ WS channel   │
└──────┬───────┘     │ Orquesta:    │     └──────┬───────┘
       │             │ 1. Auth      │            │
       │             │ 2. Social    │            │ WebSocket
       │             │ 3. Library   │            │
       │             └──┬───────┬───┘            │
       │                │       │                │
       │                ▼       ▼                ▼
       │         ┌──────────┐ ┌──────────────────────┐
       │         │  Social  │ │      Library         │
       │         │ Service  │ │                      │
       │         │ (8009)   │ │ deck.is_visible      │
       │         │          │ │ item.is_for_sale     │
       │         │ Friends  │ │                      │
       │         │ Requests │ │ X-Viewer-Is-Friend   │
       │         │ Invites  │ │ (header del BFF)     │
       │         └──────────┘ └──────────────────────┘
       │
       │ GET /internal/users/{id} → profile público
       └─────────────────────────────────────────────────►
```

### Flujo: Ver mazos de un amigo

```
Flutter                    BFF                   Social              Library
  │                         │                       │                   │
  │ GET /friends/B/decks    │                       │                   │
  │────────────────────────▶│                       │                   │
  │                         │ GET /internal/        │                   │
  │                         │ friends/check?        │                   │
  │                         │  user_a=A&user_b=B    │                   │
  │                         │──────────────────────▶│                   │
  │                         │   { are_friends:true }│                   │
  │                         │◀──────────────────────│                   │
  │                         │                       │                   │
  │                         │ GET /library/decks?   │                   │
  │                         │  tenant_id=B_tenant   │                   │
  │                         │  &user_id=B           │                   │
  │                         │  &is_visible=true     │                   │
  │                         │──────────────────────────────────────▶   │
  │                         │   [decks visibles de B]                  │
  │                         │◀──────────────────────────────────────   │
  │  [response]             │                       │                   │
  │◀────────────────────────│                       │                   │
```

## 4. Modelo de Datos

### 4.1 Tabla: friendship

```sql
CREATE TABLE friendship (
    user_id_1 UUID NOT NULL,          -- Siempre el menor (orden lexicográfico)
    user_id_2 UUID NOT NULL,          -- Siempre el mayor
    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    -- pending: solicitud enviada (user_id_1 → user_id_2)
    -- accepted: amistad mutua
    -- blocked: user_id_1 bloqueó a user_id_2 (o viceversa)
    action_user_id UUID NOT NULL,     -- Quién realizó la última acción
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (user_id_1, user_id_2),
    CHECK (user_id_1 < user_id_2),    -- Invariante: evitar duplicados
    CHECK (status IN ('pending', 'accepted', 'blocked'))
);

CREATE INDEX idx_friendship_user1 ON friendship (user_id_1, status);
CREATE INDEX idx_friendship_user2 ON friendship (user_id_2, status);
CREATE INDEX idx_friendship_status ON friendship (status);
```

**Consultas comunes:**
```sql
-- Amigos de un usuario (cualquier lado)
SELECT user_id_2 AS friend_id FROM friendship
WHERE user_id_1 = ? AND status = 'accepted'
UNION
SELECT user_id_1 AS friend_id FROM friendship
WHERE user_id_2 = ? AND status = 'accepted';

-- ¿Son amigos?
SELECT 1 FROM friendship
WHERE user_id_1 = LEAST(?, ?) AND user_id_2 = GREATEST(?, ?) AND status = 'accepted';

-- Solicitudes pendientes para un usuario
SELECT * FROM friendship
WHERE user_id_2 = ? AND status = 'pending';
```

### 4.2 Tabla: invite_code

```sql
CREATE TABLE invite_code (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL UNIQUE,     -- Un código activo por usuario
    code VARCHAR(20) NOT NULL UNIQUE, -- Ej: "VIT-ABC123"
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    FOREIGN KEY (user_id) REFERENCES auth_user(id) ON DELETE CASCADE
);

CREATE INDEX idx_invite_code_code ON invite_code (code) WHERE is_active = TRUE;
```

**Generación del código:** Prefijo `VIT-` + 6 caracteres alfanuméricos (base36, case-insensitive). Ej: `VIT-K7X2M9`.

**Regeneración:** `POST /social/invite/regenerate` → desactiva el anterior, crea uno nuevo.

### 4.3 Tabla: user_profile_cache (denormalizada)

```sql
CREATE TABLE user_profile_cache (
    user_id UUID PRIMARY KEY,
    full_name VARCHAR(255),
    avatar_id VARCHAR(50) DEFAULT 'mercury',
    total_cards INTEGER DEFAULT 0,
    total_decks INTEGER DEFAULT 0,
    primary_game VARCHAR(20),         -- Juego más jugado
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

**Propósito:** Social Service cachea el perfil público de cada usuario para no llamar al Auth/Library en cada request. Se actualiza via eventos NATS o polling periódico.

## 5. API Endpoints

### 5.1 Invitaciones y QR

| Método | Path | Auth | Descripción |
|---|---|---|---|
| GET | `/api/v1/social/invite` | Sí | Obtener mi código de invitación |
| POST | `/api/v1/social/invite/regenerate` | Sí | Regenerar código (invalida el anterior) |
| POST | `/api/v1/social/invite/scan` | Sí | Escanear código → ver perfil + enviar solicitud |

### 5.2 Solicitudes de amistad

| Método | Path | Auth | Descripción |
|---|---|---|---|
| GET | `/api/v1/social/requests/pending` | Sí | Solicitudes pendientes recibidas |
| GET | `/api/v1/social/requests/sent` | Sí | Solicitudes pendientes enviadas |
| POST | `/api/v1/social/requests/{request_id}/accept` | Sí | Aceptar solicitud |
| POST | `/api/v1/social/requests/{request_id}/reject` | Sí | Rechazar solicitud |
| DELETE | `/api/v1/social/requests/{request_id}` | Sí | Cancelar solicitud enviada |

### 5.3 Amigos

| Método | Path | Auth | Descripción |
|---|---|---|---|
| GET | `/api/v1/social/friends` | Sí | Lista de amigos |
| DELETE | `/api/v1/social/friends/{friend_id}` | Sí | Eliminar amigo |
| POST | `/api/v1/social/friends/{friend_id}/block` | Sí | Bloquear usuario |
| DELETE | `/api/v1/social/friends/{friend_id}/block` | Sí | Desbloquear usuario |
| GET | `/api/v1/social/blocked` | Sí | Lista de bloqueados |

### 5.4 Perfil de amigo

| Método | Path | Auth | Descripción |
|---|---|---|---|
| GET | `/api/v1/social/friends/{friend_id}/profile` | Sí | Perfil público (nombre, avatar, stats) |
| GET | `/api/v1/social/friends/{friend_id}/decks` | Sí | Mazos visibles del amigo |
| GET | `/api/v1/social/friends/{friend_id}/for-sale` | Sí | Items marcados como en venta |

### 5.5 Interno (no expuesto via nginx)

| Método | Path | Auth | Descripción |
|---|---|---|---|
| GET | `/internal/friends/check?user_a=X&user_b=Y` | Header | ¿Son amigos? (para BFF) |

## 6. Cambios en Library Service

### 6.1 Nuevos campos

```sql
-- Deck: visibilidad para amigos
ALTER TABLE deck ADD COLUMN is_visible BOOLEAN NOT NULL DEFAULT FALSE;

-- LibraryItem: carta disponible para venta/intercambio
ALTER TABLE library_item ADD COLUMN is_for_sale BOOLEAN NOT NULL DEFAULT FALSE;
```

### 6.2 Endpoints modificados

| Endpoint | Cambio |
|---|---|
| `GET /library/decks` | Aceptar parámetro `is_visible` para filtrar |
| `GET /library/items` | Aceptar parámetro `is_for_sale` para filtrar |
| `PUT /library/decks/{id}` | Aceptar campo `is_visible` en el body |
| `PUT /library/items/{id}` | Aceptar campo `is_for_sale` en el body |

### 6.3 Migración Alembic

```
infra/alembic/versions/20260403_add_social_visibility_fields.py
```

## 7. Cambios en BFF

### 7.1 Nuevo proxy route: social.py

```python
# microservices/bff/src/bff_service/api/routes/social.py
# Proxy de /api/v1/social/* → Social Service (8009)
```

### 7.2 Endpoints compuestos (orquestación)

Estos endpoints no son proxy puro — el BFF orquesta:

```python
GET /api/v1/social/friends/{friend_id}/decks
  → BFF verifica amistad (Social)
  → BFF llama Library con is_visible=true
  → BFF filtra y devuelve

GET /api/v1/social/friends/{friend_id}/for-sale
  → BFF verifica amistad (Social)
  → BFF llama Library con is_for_sale=true
  → BFF filtra y devuelve
```

### 7.3 WebSocket

Reutilizar el canal WS existente para notificaciones de solicitudes de amistad:

```json
// Mensaje entrante al cliente
{
  "type": "friend_request",
  "from_user_id": "uuid",
  "from_name": "Juan",
  "request_id": "uuid"
}
```

## 8. Cambios en Flutter

### 8.1 Nuevos modelos

- `friendship.dart` — `Friend`, `FriendRequest`, `FriendshipStatus`
- `invite_code.dart` — `InviteCode`

### 8.2 Nuevos providers

- `social_provider.dart` — Estado de amigos, solicitudes, bloqueados

### 8.3 Nuevas pantallas

- **Perfil propio** — QR code generado, botón "Compartir"
- **Lista de amigos** — Amigos, solicitudes pendientes, bloqueados
- **Perfil de amigo** — Stats + mazos visibles + cartas en venta
- **Scan QR** — Reutilizar cámara, escanear código de invitación

### 8.4 Cambios en pantallas existentes

- **Deck detail** — Toggle `is_visible`
- **Item detail** — Toggle `is_for_sale`
- **Drawer** — Entrada "Amigos"

## 9. Estructura del Servicio

```
microservices/social/
├── src/social_service/
│   ├── __init__.py
│   ├── main.py                    # FastAPI app + lifespan
│   ├── config.py                  # SocialSettings
│   ├── db/
│   │   ├── models.py              # Friendship, InviteCode, UserProfileCache
│   │   ├── repository.py          # Queries
│   │   └── database.py            # Engine + sessions
│   ├── api/
│   │   ├── routes/
│   │   │   ├── invite.py          # QR / invite codes
│   │   │   ├── friends.py         # CRUD amigos
│   │   │   ├── requests.py        # Solicitudes
│   │   │   └── internal.py        # /internal/* (para BFF)
│   │   └── dependencies.py        # get_user_id, etc.
│   └── services/
│       ├── friend_service.py      # Lógica de amistad
│       ├── invite_service.py      # Generación/validación de códigos
│       └── profile_cache.py       # Cache de perfiles
├── tests/
│   ├── test_friend_service.py
│   ├── test_invite_service.py
│   ├── test_routes.py
│   └── conftest.py
├── pyproject.toml
└── .env.example
```

**Puerto:** 8009
**DB:** PostgreSQL propia
**NATS:** Sin consumer (no necesita eventos por ahora)
**Outbox:** Sin outbox (no publica eventos)

## 10. Configuración

### Environment variables

```env
# Social Service
SOCIAL_DATABASE_URL=postgresql+asyncpg://vitriol:vitriol@postgres:5432/vitriol_social
SOCIAL_PORT=8009
SOCIAL_INVITE_CODE_PREFIX=VIT-
SOCIAL_INVITE_CODE_LENGTH=6

# BFF (nuevas)
BFF_SOCIAL_SERVICE_URL=http://social:8009
```

### Docker Compose

```yaml
social:
  build: ../microservices/social
  ports: ["8009:8009"]
  environment:
    SOCIAL_DATABASE_URL: postgresql+asyncpg://...
  depends_on: [postgres]
```

### Nginx

```nginx
# Social endpoints van al BFF (que proxy al Social Service)
# No hay routing directo — todo pasa por el BFF
location /api/v1/social/ {
    proxy_pass http://bff:8000;
}
```

## 11. Orden de Desarrollo

### Pre-requisito: Auth Service extraído

Ver `docs/REFACTOR_BFF_AUTH_SERVICE.md`. El Social Service necesita que el Auth Service exista para obtener profiles de usuario.

### Fase 1: Skeleton del Social Service

1. Crear `microservices/social/` con estructura FastAPI
2. Implementar `config.py` con `SocialSettings`
3. Implementar `db/models.py` (Friendship, InviteCode, UserProfileCache)
4. Implementar `db/database.py` + `db/repository.py` base
5. Crear migración Alembic

### Fase 2: Invite Codes

6. Implementar `services/invite_service.py` — generación de códigos
7. Implementar `api/routes/invite.py` — GET mi código, POST regenerar
8. Tests unitarios de invite service

### Fase 3: Friendships

9. Implementar `services/friend_service.py` — CRUD completo
10. Implementar `api/routes/requests.py` — enviar, aceptar, rechazar, cancelar
11. Implementar `api/routes/friends.py` — listar, eliminar, bloquear, desbloquear
12. Implementar `api/routes/internal.py` — check de amistad para BFF
13. Tests unitarios de friend service

### Fase 4: Integración BFF

14. Crear `bff_service/services/social_client.py`
15. Crear `bff_service/api/routes/social.py` — proxy
16. Implementar endpoints compuestos (profile, decks, for-sale)
17. Actualizar `bff_service/main.py` — incluir router social

### Fase 5: Cambios en Library

18. Agregar campo `is_visible` a Deck (migración + modelo + routes)
19. Agregar campo `is_for_sale` a LibraryItem (migración + modelo + routes)
20. Tests de Library

### Fase 6: WebSocket

21. Agregar tipo `friend_request` al canal WS existente
22. Enviar notificación cuando se recibe una solicitud
23. Tests de WS

### Fase 7: Flutter

24. Crear modelos (friendship, invite_code)
25. Crear `social_provider.dart`
26. Pantalla de perfil propio con QR
27. Pantalla de scan QR
28. Pantalla de lista de amigos + solicitudes
29. Pantalla de perfil de amigo (mazos + cartas en venta)
30. Toggle `is_visible` en deck detail
31. Toggle `is_for_sale` en item detail
32. Entrada "Amigos" en drawer

### Fase 8: Infra + docs

33. Agregar servicio `social` a `docker-compose.services.yml`
34. Actualizar `nginx.conf`
35. Actualizar `.claude/manifest.yaml`
36. Actualizar `docs/01_ARQUITECTURA.md`
37. Actualizar `docs/05_ESQUEMA_BD.md`
38. Correr suite completa de tests

## 12. Tests

### Unit tests (Social Service)

- Generación de código: formato correcto, unicidad
- Envío de solicitud: no a sí mismo, no duplicada, no bloqueado
- Aceptación: cambia status, ambas partes son amigos
- Rechazo: elimina registro
- Eliminación: elimina amistad
- Bloqueo: no permite nuevas solicitudes
- Desbloqueo: permite solicitudes nuevamente
- Cancelación: solo el emisor puede cancelar

### Integration tests (BFF + Social)

- BFF verifica amistad correctamente antes de llamar Library
- BFF devuelve 403 si no son amigos
- BFF devuelve mazos visibles si son amigos
- BFF devuelve items en venta si son amigos
- WS notification al recibir solicitud

### Library tests

- Filtrado por `is_visible`
- Filtrado por `is_for_sale`
- Actualización de campos

## 13. Dependencias

- **Bloqueado por:** `REFACTOR_BFF_AUTH_SERVICE.md` (Auth Service debe existir primero)
- **Bloqueado por:** `TENANT_GOVERNANCE.md` (entender modelo de tenant)
- **Bloquea:** Ninguno (es la feature final)
- **Orden:** `REFACTOR_BFF_AUTH_SERVICE.md` → `TENANT_GOVERNANCE.md` → **este documento**
