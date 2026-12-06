# Variables de Entorno - Documentación Completa

## Tabla de Contenidos

1. [Configuración Rápida](#configuración-rápida)
2. [Variables por Categoría](#variables-por-categoría)
3. [Variables por Servicio](#variables-por-servicio)
4. [Seguridad](#seguridad)
5. [Ejemplos de Configuración](#ejemplos-de-configuración)

---

## Configuración Rápida

### Paso 1: Copiar el archivo de ejemplo

```bash
cp .env.example .env
```

### Paso 2: Configurar las variables requeridas para producción

| Variable | Descripción | Valor por defecto |
|----------|-------------|-------------------|
| `DATABASE_URL` | URL de conexión PostgreSQL | `postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg` |
| `NATS_URL` | URL de conexión NATS | `__REDACTADO_NATS_USER_PASS__//localhost:4222` |
| `REDIS_PASSWORD` | Contraseña de Redis | `__REDACTADO_REDIS_PASSWORD__` |
| `NATS_USER` / `NATS_PASSWORD` | Credenciales NATS | `mtcg` / `__REDACTADO_NATS_PASSWORD__` |
| `BFF_JWT_SECRET_KEY` | **CRITICO**: Clave secreta JWT | `__REDACTADO_BFF_JWT_SECRET_KEY_PREFIJO__...` ⚠️ |
| `BFF_CORS_ORIGINS` | Origenes CORS permitidos | `["http://localhost:3000",...]` |
| `ENVIRONMENT` | Entorno de ejecución | `development` |

### Paso 3: Generar clave JWT segura

```bash
python -c 'import secrets; print(secrets.token_urlsafe(32))'
```

---

## Variables por Categoría

### 🔐 Seguridad

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `AUTH_JWT_SECRET_KEY` | Auth | ✅ Production | `change-this-secret-key-in-production` | Clave para firmar tokens JWT (mínimo 32 caracteres en producción). Compartida con BFF |
| `AUTH_JWT_ALGORITHM` | Auth | No | `HS256` | Algoritmo de firma JWT (HS256/HS384/HS512) |
| `AUTH_JWT_ACCESS_TOKEN_EXPIRE_MINUTES` | Auth | No | `60` | Expiración del token de acceso (minutos) |
| `AUTH_JWT_REFRESH_TOKEN_EXPIRE_DAYS` | Auth | No | `30` | Expiración del token de refresh (días) |
| `BFF_JWT_SECRET_KEY` | BFF | ✅ Production | Mismo valor que `AUTH_JWT_SECRET_KEY` | Clave JWT compartida (BFF valida localmente sin llamar al Auth Service) |
| `BFF_AUTH_SERVICE_URL` | BFF | No | `http://auth:8008` | URL del Auth Service (para comunicación futura) |

### 🗄️ Base de Datos

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `DATABASE_URL` | Todos | No | `postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg` | URL de PostgreSQL (driver síncrono) |
| `AUTH_DATABASE_URL` | Auth | No | (hereda de `DATABASE_URL`) | URL con driver asyncpg |
| `BFF_DATABASE_URL` | BFF | No | (hereda de `DATABASE_URL`) | URL con driver asyncpg |
| `LIBRARY_DATABASE_URL` | Library | No | (hereda de `DATABASE_URL`) | URL con driver asyncpg |
| `INGEST_DATABASE_URL` | Ingest | No | (hereda de `DATABASE_URL`) | URL con driver asyncpg |
| `SEARCH_DATABASE_URL` | Search | No | (hereda de `DATABASE_URL`) | URL con driver asyncpg |

### 📨 NATS Message Broker

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `NATS_URL` | Todos | No | `__REDACTADO_NATS_USER_PASS__//localhost:4222` | URL de conexión a NATS |
| `NATS_CLIENT_ID` | Todos | No | (auto-generado) | ID del cliente NATS |

### 🌐 API y Puertos

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `API_HOST` | Todos | No | `0.0.0.0` | Host donde escucha la API |
| `API_PORT` | Todos | No | `8000` | Puerto base de la API |
| `CATALOG_API_PORT` | Catalog | No | `8001` | Puerto específico del servicio |
| `LIBRARY_API_PORT` | Library | No | `8002` | Puerto específico del servicio |
| `INGEST_API_PORT` | Ingest | No | `8003` | Puerto específico del servicio |
| `SEARCH_API_PORT` | Search | No | `8004` | Puerto específico del servicio |
| `BFF_API_PORT` | BFF | No | `8000` | Puerto específico del servicio |

### 🔗 URLs de Servicios (BFF)

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `BFF_CATALOG_SERVICE_URL` | BFF | No | `http://localhost:8001` | URL del servicio Catalog |
| `BFF_LIBRARY_SERVICE_URL` | BFF | No | `http://localhost:8002` | URL del servicio Library |
| `BFF_SEARCH_SERVICE_URL` | BFF | No | `http://localhost:8004` | URL del servicio Search |
| `BFF_INGEST_SERVICE_URL` | BFF | No | `http://localhost:8003` | URL del servicio Ingest |
| `BFF_SERVICE_TIMEOUT_SECONDS` | BFF | No | `30.0` | Timeout para llamadas a servicios |

### 🚦 Rate Limiting

**Auth Service (en memoria):**

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `AUTH_RATE_LIMIT_MAX_PER_IP` | Auth | No | `10` | Máximos intentos fallidos por IP en la ventana |
| `AUTH_RATE_LIMIT_MAX_PER_EMAIL` | Auth | No | `5` | Máximos intentos fallidos por email en la ventana |
| `AUTH_RATE_LIMIT_WINDOW_SECONDS` | Auth | No | `900` | Ventana de rate limiting (segundos, default 15 min) |
| `AUTH_RATE_LIMIT_LOCKOUT_SECONDS` | Auth | No | `3600` | Duración del lockout tras exceder límite (segundos, default 1h) |

**BFF (Redis):**

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `BFF_RATE_LIMIT_ENABLED` | BFF | No | `false` en dev | Habilitar rate limiting |
| `BFF_RATE_LIMIT_REDIS_URL` | BFF | No | `redis://localhost:6379/0` | URL de Redis para rate limiting |
| `BFF_RATE_LIMIT_PER_TENANT` | BFF | No | `1000` | Requests por tenant por hora |
| `BFF_RATE_LIMIT_PER_USER` | BFF | No | `100` | Requests por usuario por minuto |
| `BFF_RATE_LIMIT_PER_IP` | BFF | No | `10` | Requests por IP por segundo |

### 📧 Email (Auth Service)

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `AUTH_EMAIL_PROVIDER` | Auth | No | `smtp` | Proveedor de email: `smtp` o `resend` |
| `AUTH_EMAIL_SMTP_HOST` | Auth | No | `localhost` | Host del servidor SMTP |
| `AUTH_EMAIL_SMTP_PORT` | Auth | No | `1025` | Puerto SMTP (Mailpit usa 1025) |
| `AUTH_EMAIL_SMTP_USER` | Auth | No | (vacío) | Usuario SMTP (si requiere auth) |
| `AUTH_EMAIL_SMTP_PASSWORD` | Auth | No | (vacío) | Contraseña SMTP |
| `AUTH_EMAIL_FROM_ADDRESS` | Auth | No | `correo-redactado@example.invalid` | Email remitente |
| `AUTH_EMAIL_FROM_NAME` | Auth | No | `Vitriol TCG` | Nombre del remitente |
| `AUTH_RESEND_API_KEY` | Auth | No | (vacío) | API key de Resend (solo si provider=resend) |
| `AUTH_FRONTEND_BASE_URL` | Auth | No | `http://localhost:3000` | URL del frontend para links en emails (password reset, verificación) |

### 🌍 CORS

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `BFF_CORS_ORIGINS` | BFF | No | `http://localhost:3000,http://localhost:8080` | Orígenes permitidos (separados por coma) |

### 📦 Batch y Streaming (BFF)

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `BFF_BATCH_MAX_OPERATIONS` | BFF | No | `100` | Máximo de operaciones por batch |
| `BFF_BATCH_DEFAULT_TIMEOUT_SECONDS` | BFF | No | `30.0` | Timeout por defecto para batches |
| `BFF_STREAMING_ENABLED` | BFF | No | `true` | Habilitar streaming de respuestas |
| `BFF_STREAMING_PAGE_SIZE` | BFF | No | `100` | Items por página en streaming |
| `BFF_MAX_BODY_SIZE` | BFF | No | `10485760` (10MB) | Tamaño máximo del body (bytes) |

### 📊 Logging

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `LOG_LEVEL` | Todos | No | `INFO` | Nivel de logging |
| `BFF_LOG_FORMAT` | BFF | No | `json` | Formato de log (json/text) |
| `LIBRARY_LOG_FORMAT` | Library | No | `json` | Formato de log (json/text) |
| `INGEST_LOG_FORMAT` | Ingest | No | `json` | Formato de log (json/text) |
| `CATALOG_LOG_FORMAT` | Catalog | No | `json` | Formato de log (json/text) |
| `SEARCH_LOG_FORMAT` | Search | No | `json` | Formato de log (json/text) |

### 🏢 Multi-tenancy

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `LIBRARY_DEFAULT_TENANT_ID` | Library | No | `default` | Tenant ID por defecto |
| `INGEST_DEFAULT_TENANT_ID` | Ingest | No | `default` | Tenant ID por defecto |
| `SEARCH_DEFAULT_TENANT_ID` | Search | No | `default` | Tenant ID por defecto (derivado a UUID via uuid5) |
| `CATALOG_DEFAULT_TENANT_ID` | Catalog | No | `default` | Tenant ID por defecto |

### 🎴 Catalog Service

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `CATALOG_SCRYFALL_BASE_URL` | Catalog | No | `https://api.scryfall.com` | URL base de API Scryfall |
| `CATALOG_IMPORT_BATCH_SIZE` | Catalog | No | `1000` | Tamaño del batch de importación |
| `CATALOG_IMPORT_REQUEST_TIMEOUT_MS` | Catalog | No | `30000` | Timeout de requests (ms) |
| `CATALOG_NATS_MAX_DELIVER` | Catalog | No | `10` | Máximos intentos de entrega |
| `CATALOG_NATS_BACKOFF_PERIOD` | Catalog | No | `1.0` | Período de backoff (segundos) |
| `CATALOG_NATS_ACK_WAIT_SECONDS` | Catalog | No | `30` | Timeout de ack NATS (segundos) |
| `CATALOG_OUTBOX_RELAY_INTERVAL_SECONDS` | Catalog | No | `5.0` | Intervalo del outbox relay |
| `CATALOG_OUTBOX_RELAY_BATCH_SIZE` | Catalog | No | `50` | Tamaño del batch del outbox |
| `CATALOG_OUTBOX_RELAY_MAX_RETRIES` | Catalog | No | `3` | Máximos reintentos del outbox |
| `CATALOG_OUTBOX_MAX_RETRY_COUNT` | Catalog | No | `5` | Máximo reintentos antes de poison |
| `CATALOG_CONSUMER_FETCH_SIZE` | Catalog | No | `10` | Mensajes por fetch |
| `CATALOG_CONSUMER_TIMEOUT_MS` | Catalog | No | `5000` | Timeout del consumer (ms) |
| `CATALOG_DLQ_CONSUMER_FETCH_SIZE` | Catalog | No | `10` | Mensajes DLQ por fetch |
| `CATALOG_DLQ_ACK_WAIT_SECONDS` | Catalog | No | `30` | Timeout ack DLQ (segundos) |
| `CATALOG_DLQ_MONITOR_INTERVAL_SECONDS` | Catalog | No | `60.0` | Intervalo de monitoreo DLQ |
| `CATALOG_DLQ_POISON_MESSAGE_LIMIT` | Catalog | No | `100` | Límite de mensajes poison |
| `CATALOG_LOG_FORMAT` | Catalog | No | `json` | Formato de log (json/text) |
| `CATALOG_API_MAX_PAGE_SIZE` | Catalog | No | `100` | Máximo resultados por página |

### 📚 Library Service

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `LIBRARY_NATS_MAX_DELIVER` | Library | No | `10` | Máximos intentos de entrega |
| `LIBRARY_NATS_BACKOFF_PERIOD` | Library | No | `1.0` | Período de backoff (segundos) |
| `LIBRARY_OUTBOX_RELAY_INTERVAL_SECONDS` | Library | No | `5.0` | Intervalo del outbox relay |
| `LIBRARY_OUTBOX_RELAY_BATCH_SIZE` | Library | No | `50` | Tamaño del batch del outbox |
| `LIBRARY_OUTBOX_RELAY_MAX_RETRIES` | Library | No | `3` | Máximos reintentos del outbox |
| `LIBRARY_CONSUMER_FETCH_SIZE` | Library | No | `10` | Mensajes por fetch |
| `LIBRARY_CONSUMER_TIMEOUT_MS` | Library | No | `5000` | Timeout del consumer (ms) |
| `LIBRARY_DLQ_CONSUMER_FETCH_SIZE` | Library | No | `10` | Mensajes DLQ por fetch |
| `LIBRARY_DLQ_MONITOR_INTERVAL_SECONDS` | Library | No | `60.0` | Intervalo de monitoreo DLQ |
| `LIBRARY_DLQ_POISON_MESSAGE_LIMIT` | Library | No | `100` | Límite de mensajes poison |
| `LIBRARY_RATE_LIMIT_PER_TENANT` | Library | No | `60` | Rate limit por tenant |
| `LIBRARY_RATE_LIMIT_BURST_ALLOWANCE` | Library | No | `10` | Burst allowance |

### 📥 Ingest Service

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `INGEST_NATS_MAX_DELIVER` | Ingest | No | `10` | Máximos intentos de entrega |
| `INGEST_NATS_BACKOFF_PERIOD` | Ingest | No | `1.0` | Período de backoff (segundos) |
| `INGEST_OUTBOX_RELAY_INTERVAL_SECONDS` | Ingest | No | `5.0` | Intervalo del outbox relay |
| `INGEST_OUTBOX_RELAY_BATCH_SIZE` | Ingest | No | `50` | Tamaño del batch del outbox |
| `INGEST_OUTBOX_RELAY_MAX_RETRIES` | Ingest | No | `3` | Máximos reintentos del outbox |
| `INGEST_CONSUMER_FETCH_SIZE` | Ingest | No | `10` | Mensajes por fetch |
| `INGEST_CONSUMER_TIMEOUT_MS` | Ingest | No | `5000` | Timeout del consumer (ms) |
| `INGEST_DLQ_CONSUMER_FETCH_SIZE` | Ingest | No | `10` | Mensajes DLQ por fetch |
| `INGEST_DLQ_MONITOR_INTERVAL_SECONDS` | Ingest | No | `60.0` | Intervalo de monitoreo DLQ |
| `INGEST_DLQ_POISON_MESSAGE_LIMIT` | Ingest | No | `100` | Límite de mensajes poison |
| `INGEST_MAX_ITEMS_PER_BATCH` | Ingest | No | `500` | Máximo items por batch |
| `INGEST_MAX_FILE_SIZE_MB` | Ingest | No | `10` | Tamaño máximo de archivo (MB) |
| `INGEST_ALLOWED_IMAGE_TYPES` | Ingest | No | `image/jpeg,image/png,image/webp` | Tipos de imagen permitidos |

### 🔍 Search Service

| Variable | Servicio | __REDACTADO_AUTH__ | Default | Descripción |
|----------|----------|-----------|---------|-------------|
| `SEARCH_MAX_RESULTS_PER_PAGE` | Search | No | `100` | Máximo resultados por página |
| `SEARCH_DEFAULT_RESULTS_PER_PAGE` | Search | No | `50` | Resultados por página por defecto |
| `SEARCH_MAX_SEARCH_LENGTH` | Search | No | `200` | Longitud máxima de búsqueda |

---

## Variables por Servicio

### Auth Service

```
AUTH_DATABASE_URL=postgresql+asyncpg://...
AUTH_JWT_SECRET_KEY=<same-as-bff>
AUTH_API_PORT=8008
AUTH_RATE_LIMIT_MAX_PER_IP=10
AUTH_RATE_LIMIT_MAX_PER_EMAIL=5
AUTH_RATE_LIMIT_WINDOW_SECONDS=900
AUTH_RATE_LIMIT_LOCKOUT_SECONDS=3600
AUTH_EMAIL_PROVIDER=smtp
AUTH_EMAIL_SMTP_HOST=localhost
AUTH_EMAIL_SMTP_PORT=1025
AUTH_FRONTEND_BASE_URL=http://localhost:3000
```

### BFF API Gateway

```
BFF_DATABASE_URL=postgresql+asyncpg://...
BFF_API_PORT=8000
BFF_JWT_SECRET_KEY=<your-secret-key>
BFF_CORS_ORIGINS=http://localhost:3000,http://localhost:8080
BFF_CATALOG_SERVICE_URL=http://localhost:8001
BFF_LIBRARY_SERVICE_URL=http://localhost:8002
BFF_SEARCH_SERVICE_URL=http://localhost:8004
BFF_INGEST_SERVICE_URL=http://localhost:8003
BFF_RATE_LIMIT_ENABLED=false
BFF_RATE_LIMIT_REDIS_URL=redis://localhost:6379/0
```

### Catalog Service

```
DATABASE_URL=postgresql://...
CATALOG_API_PORT=8001
CATALOG_SCRYFALL_BASE_URL=https://api.scryfall.com
CATALOG_IMPORT_BATCH_SIZE=1000
```

### Library Service

```
DATABASE_URL=postgresql+asyncpg://...
LIBRARY_API_PORT=8002
LIBRARY_DEFAULT_TENANT_ID=default
LIBRARY_OUTBOX_RELAY_BATCH_SIZE=50
```

### Ingest Service

```
DATABASE_URL=postgresql+asyncpg://...
INGEST_API_PORT=8003
INGEST_DEFAULT_TENANT_ID=default
INGEST_MAX_ITEMS_PER_BATCH=500
```

### Search Service

```
DATABASE_URL=postgresql+asyncpg://...
SEARCH_API_PORT=8004
SEARCH_DEFAULT_TENANT_ID=default
SEARCH_LOG_FORMAT=json
```

---

## Seguridad

### Variables Críticas en Producción

| Variable | Por qué es crítica | Qué hacer |
|----------|-------------------|-----------|
| `AUTH_JWT_SECRET_KEY` | Protege la integridad de los tokens JWT (Auth + BFF) | Generar con `secrets.token_urlsafe(32)` |
| `BFF_JWT_SECRET_KEY` | Debe ser idéntico a `AUTH_JWT_SECRET_KEY` | Mismo valor que Auth Service |
| `DATABASE_URL` | Contiene credenciales de base de datos | Usar secrets manager, no commitear |
| `POSTGRES_PASSWORD` | Contraseña de PostgreSQL | Usar contraseña fuerte única |
| `REDIS_PASSWORD` | Contraseña de Redis | Cambiar valor por defecto `__REDACTADO_REDIS_PASSWORD__` |
| `NATS_USER` / `NATS_PASSWORD` | Credenciales de NATS | Cambiar valores por defecto |
| `BFF_CORS_ORIGINS` | Orígenes CORS permitidos | Configurar dominios de producción |

### Validación en Producción

El módulo `mtcg_common.security.config_validator` detecta valores inseguros conocidos:

- `__REDACTADO_CLAVE_EN_DATABASE_URL__`, `__REDACTADO_REDIS_PASSWORD__`, `__REDACTADO_NATS_PASSWORD__` (credenciales de dev)
- `change-me`, `secret`, `password`, `admin`, etc.

El servicio BFF tiene validación automática que rechaza el inicio si:

1. `ENVIRONMENT=production` o `staging`
2. `BFF_JWT_SECRET_KEY` usa el valor por defecto
3. `BFF_JWT_SECRET_KEY` tiene menos de 32 caracteres

---

## Ejemplos de Configuración

### Development (.env)

```bash
ENVIRONMENT=development
DATABASE_URL=postgresql://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg
NATS_URL=__REDACTADO_NATS_USER_PASS__//localhost:4222
BFF_JWT_SECRET_KEY=dev-secret-key-ok-for-local-only
LOG_LEVEL=DEBUG
```

### Production (.env.production)

```bash
ENVIRONMENT=production
DATABASE_URL=postgresql://mtcg:${POSTGRES_PASSWORD}@${POSTGRES_HOST}:5432/mtcg
NATS_URL=__REDACTADO_NATS_USER_PASS__//${NATS_USER}:${NATS_PASSWORD}@${NATS_HOST}:4222
BFF_JWT_SECRET_KEY=<generated-secrets-token-urlsafe-32>
BFF_CORS_ORIGINS=["https://app.example.com"]
BFF_RATE_LIMIT_ENABLED=true
BFF_RATE_LIMIT_REDIS_URL=redis://:${REDIS_PASSWORD}@${REDIS_HOST}:6379/0
LOG_LEVEL=INFO
```

### Docker Compose (.env)

```bash
POSTGRES_USER=mtcg
POSTGRES_PASSWORD=<strong-password>
POSTGRES_DB=mtcg
REDIS_PASSWORD=<strong-password>
NATS_USER=mtcg
NATS_PASSWORD=<strong-password>
BFF_JWT_SECRET_KEY=<generated-secrets-token-urlsafe-32>
BFF_CORS_ORIGINS=["https://app.example.com"]
GF_SECURITY_ADMIN_USER=admin
GF_SECURITY_ADMIN_PASSWORD=<strong-password>
```

---

## Referencias

- [Archivo de ejemplo](../.env.example)
- [CLAUDE.md](../CLAUDE.md)
- [Etapas de Desarrollo](../06_Etapas_Desarrollo.md)
