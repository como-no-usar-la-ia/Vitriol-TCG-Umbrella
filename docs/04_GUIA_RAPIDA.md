# Guía Rápida MTCG

## Prerequisitos

- Docker y Docker Compose
- Python 3.11+
- Git

## 1. Levantar Infraestructura

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# (Opcional) Configurar credenciales
cp .env.example .env

docker compose up -d
```

Verificar que todo esté corriendo:

```bash
docker compose ps
```

Deberías ver:
```
NAME            STATUS
mtcg-nats       Up (healthy)
mtcg-postgres   Up (healthy)
mtcg-redis      Up (healthy)
```

## 2. Instalar Paquete de Eventos

```bash
cd /home/desarrollador/ProyectoMagicTCG/packages/events

# Crear y activar entorno virtual
python3 -m venv .venv
source .venv/bin/activate

# Instalar
pip install -e ".[dev]"
```

## 3. Verificar Conexiones

### PostgreSQL

```bash
docker exec -it mtcg-postgres psql -U mtcg -d mtcg -c "SELECT * FROM game;"
```

Resultado esperado:
```
 code |         name
------+----------------------
 mtg  | Magic: The Gathering
```

### NATS

```bash
curl -s http://localhost:8222/jsz | python3 -m json.tool | head -20
```

Deberías ver información de JetStream con 4 streams.

## 4. Probar Eventos

```python
# test_evento.py
from datetime import datetime, UTC
from uuid import uuid4
from mtcg_events import IngestAcceptedEvent, IngestionSource

# Crear un evento
event = IngestAcceptedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="default",
    user_id="test-user",
    correlation_id=str(uuid4()),
    idempotency_key=str(uuid4()),
    batch_id=uuid4(),
    source=IngestionSource.PASTE,
    item_count=3
)

# Serializar a JSON (para enviar por NATS)
json_data = event.model_dump_json(indent=2)
print(json_data)
```

Ejecutar:
```bash
python test_evento.py
```

## 5. Publicar Evento en NATS

```bash
# Publicar un evento de prueba
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats pub "evt.test.hello.v1" \
  '{"message": "Hola desde MTCG!"}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222
```

## 6. Suscribirse a Eventos

En una terminal:
```bash
# Escuchar todos los eventos
docker run --rm -it --network proyectomagictcg_default natsio/nats-box \
  nats sub "evt.>" -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

En otra terminal, publicar:
```bash
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats pub "evt.library.item_added.v1" \
  '{"card": "Lightning Bolt", "quantity": 4}' \
  -s __REDACTADO_NATS_USER_PASS__//mtcg:__REDACTADO_NATS_PASSWORD__@mtcg-nats:4222
```

## Comandos Útiles

### Infraestructura

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Estado
docker compose ps

# Logs
docker compose logs -f

# Reiniciar
docker compose restart

# Detener
docker compose down

# Reset completo
docker compose down -v && docker compose up -d
```

### Base de Datos

```bash
# Conectar
docker exec -it mtcg-postgres psql -U mtcg -d mtcg

# Ver tablas
\dt

# Ver formatos MTG
SELECT * FROM game_format;

# Salir
\q
```

### NATS

```bash
# Ver streams
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats stream list -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222

# Info de un stream
docker run --rm --network proyectomagictcg_default natsio/nats-box \
  nats stream info S_EVT -s __REDACTADO_NATS_USER_PASS__//mtcg-nats:4222
```

### Tests

```bash
cd /home/desarrollador/ProyectoMagicTCG/packages/events
source .venv/bin/activate
pytest tests/ -v
```

## Estructura de Directorios

```
/home/desarrollador/ProyectoMagicTCG/
├── CLAUDE.md                 # Guía para Claude Code
├── docs/                     # Documentación técnica
├── infra/                    # Infraestructura Docker
│   ├── docker-compose.yml            # Base (NATS, Postgres, Redis)
│   ├── docker-compose.services.yml   # Microservicios
│   ├── docker-compose.workers.yml    # Consumers NATS
│   ├── docker-compose.observability.yml  # Prometheus, Grafana, etc.
│   ├── docker-compose.deploy.yml     # Producción (TLS)
│   ├── docker-compose.test.yml       # NATS aislado para tests
│   ├── alembic/              # Migraciones (17 versiones)
│   ├── nginx/                # Reverse proxy + TLS
│   └── postgres/             # Init scripts
├── packages/
│   ├── mtcg-common/          # Config, DB, métricas compartidas
│   ├── mtcg-events/          # Eventos y comandos Pydantic v2
│   ├── mtcg-nats-common/     # Consumer base, outbox relay
│   └── mtcg-common-tests/    # Fixtures para tests de integración
├── microservices/
│   ├── auth/                 # Auth Service (8008)
│   ├── bff/                  # BFF Gateway (8000)
│   ├── catalog/              # Catalog Service (8001)
│   ├── library/              # Library Service (8002)
│   ├── ingest/               # Ingest Service (8003)
│   ├── search/               # Search Service (8004)
│   ├── ocr/                  # OCR Service (8005)
│   ├── vector/               # Vector Service (8006)
│   └── rules/                # Rules Service (8007)
├── mobile/                   # App Flutter (Android, iOS, Web)
│   ├── lib/                  # Código Dart
│   ├── android/              # Android native
│   └── ios/                  # iOS native
├── frontend/                 # Web app (SvelteKit) — legado
└── ci-templates/             # Templates GitLab CI
```

## Próximos Pasos

1. **Social Service**: Gestión de amistades, QR, visibilidad de mazos (ver `docs/SOCIAL_SERVICE_SPEC.md`)
2. **Mejoras OCR**: Detección de condición y foil (ver `docs/OCR_MEJORAS_CONDICION_FOIL.md`)
3. **Diseño UI**: Implementar design tokens de Vitriol TCG (ver `docs/DESIGN_HANDOFF_VITRIOL_TCG.md`)

## 7. Catalog Service (Implementado)

El servicio de catálogo ya está implementado en `microservices/catalog/`.

### Instalación

```bash
cd /home/desarrollador/ProyectoMagicTCG/microservices/catalog

# Crear venv e instalar
python3 -m venv .venv
source .venv/bin/activate

# Instalar dependencias
pip install -e /home/desarrollador/ProyectoMagicTCG/packages/events
pip install -e ".[dev]"
```

### Importar Catálogo desde Scryfall

```bash
# Importar todas las cartas de MTG (~24k cartas)
catalog-service import-catalog
```

Tiempo estimado: 5-10 minutos

### Buscar Cartas

```bash
# Búsqueda __REDACTADO_PASSWORDS__
catalog-service search "Lightning Bolt"

# Con filtro de set
catalog-service search "Ancestral Recall" --set-code LEA
```

### Iniciar Servidor HTTP

```bash
catalog-service serve
# http://localhost:8001
```

### Probar API HTTP

```bash
# Health check
curl http://localhost:8001/health

# Buscar cartas
curl "http://localhost:8001/catalog/items?game_code=mtg&name=Lightning+Bolt"

# Resolver carta
curl -X POST http://localhost:8001/catalog/resolve \
  -H "Content-Type: application/json" \
  -d '{"raw_text": "Black Lotus"}'
```

### Verificación

```bash
# Ver cartas importadas en BD
docker exec -it mtcg-postgres psql -U mtcg -d mtcg -c \
  "SELECT COUNT(*) FROM catalog_item;"

# Buscar carta específica
docker exec -it mtcg-postgres psql -U mtcg -d mtcg -c \
  "SELECT canonical_name, set_code, collector_number, rarity \
   FROM catalog_item WHERE canonical_name LIKE '%Lightning Bolt%' LIMIT 5;"
```

### Documentación del Servicio

Ver `microservices/catalog/docs/`:
- `01_OVERVIEW.md` - Arquitectura del servicio
- `02_SCRYFALL_ADAPTER.md` - Integración Scryfall
- `03_DATABASE_LAYER.md` - Modelos y repositorios
- `04_HTTP_API.md` - Endpoints HTTP
- `05_CLI.md` - Comandos CLI
- `06_DEVELOPMENT.md` - Guía de desarrollo
