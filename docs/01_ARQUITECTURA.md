# Arquitectura MTCG

> **Actualizado:** 2026-04-10 | Los 9 microservicios están implementados y operativos.

## Visión General

El sistema MTCG (Multi-TCG Card Collection Management) es una plataforma para gestionar colecciones de cartas de trading card games (Magic: The Gathering, Lairen TCG, etc.).

## Arquitectura de Alto Nivel

```
┌─────────────────────────────────────────────────────────────────────┐
│                          CLIENTES                                    │
│                  (Mobile App Flutter, Web App)                      │
└─────────────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────────────┐
│                    Nginx (Reverse Proxy + TLS)                      │
│  /auth/*→Auth(8008) | /ocr/*→OCR(8005) | /api/*→BFF(8000)          │
└─────────────────────────────────────────────────────────────────────┘
      │                │                            │
      ▼                ▼                            ▼
┌───────────┐  ┌──────────────┐  ┌──────────────────────────────────┐
│Auth Service│  │ OCR Service  │  │       BFF API Gateway           │
│ (8008)     │  │  (8005)      │  │ (Routing, orquestación, proxy,  │
│ JWT, users │  │ RapidOCR,    │  │  WebSocket, streaming)          │
│ passwords  │  │ OpenCV       │  └──────────────────────────────────┘
└───────────┘  └──────────────┘            │
                              ┌─────────┬────────┬─────────┐
                              ▼         ▼        ▼         ▼
                        ┌─────────┐┌────────┐┌───────┐┌────────┐
                        │ Ingest  ││Library ││Search ││ Rules  │
                        │ (8003)  ││(8002)  ││(8004) ││ (8007) │
                        └─────────┘└────────┘└───────┘└────────┘
                            │        │                   │
                            └────────┼───────────────────┘
                                     ▼
                        ┌─────────────────────────────┐
                        │     NATS JetStream           │
                        │ (Event-Driven, Streams,      │
                        │  Consumers, Outbox Pattern)  │
                        └─────────────────────────────┘
                                     │
                       ┌─────────────┼─────────────┐
                       ▼             ▼             ▼
                ┌───────────┐ ┌───────────┐ ┌───────────┐
                │  Catalog  │ │  Vector   │ │  Workers  │
                │  (8001)   │ │  (8006)   │ │(consumers)│
                └───────────┘ └───────────┘ └───────────┘
                       │             │
                       └─────────────┘
                             │
              ┌──────────────┼──────────────┐
              ▼              ▼              ▼
    ┌──────────────┐ ┌──────────────┐ ┌──────────────┐
    │ PostgreSQL   │ │   Redis 7    │ │Observabilidad│
    │ 16 + pgvector│ │ (caché, rate │ │ (Prometheus, │
    │ (datos +     │ │  limiting)   │ │ Grafana,     │
    │  semántica)  │ │              │ │ Loki, Tempo) │
    └──────────────┘ └──────────────┘ └──────────────┘
```

## Componentes Actuales

### 1. Microservicios (`microservices/`)

| Servicio | Puerto | Tecnología | Propósito |
|----------|--------|------------|-----------|
| Auth Service | 8008 | FastAPI | JWT (HS256/384/512), registro, login, refresh, password reset, email verification |
| BFF Gateway | 8000 | FastAPI | Routing, header propagation, orquestación, proxy, WebSocket, SSE streaming |
| Catalog Service | 8001 | FastAPI | Resolución de nombres, adaptador Scryfall, CLI de importación |
| Library Service | 8002 | FastAPI | Colecciones, mazos (deckbuilder), ubicaciones, filtros avanzados |
| Ingest Service | 8003 | FastAPI | Validación y aceptación de batches de cartas |
| Search Service | 8004 | FastAPI | Búsqueda híbrida (vectorial + keyword), semántica |
| OCR Service | 8005 | FastAPI | RapidOCR + OpenCV, extracción multi-región, detección de idioma |
| Vector Service | 8006 | FastAPI | Embeddings (BGE-M3, GLM), indexación pgvector, dim=1024 |
| Rules Service | 8007 | FastAPI | Validación de formatos, ban lists, restricciones (MTG + Lairen TCG) |

### 2. Infraestructura (`infra/`)

| Componente | Tecnología | Puerto | Propósito |
|------------|------------|--------|-----------|
| Nginx | Nginx + TLS | 443, 80 | Reverse proxy, SSL/TLS, routing por path |
| Message Broker | NATS JetStream | 4222, 8222 | Comunicación event-driven, outbox pattern |
| Base de Datos | PostgreSQL 16 + pgvector | 5432 | Persistencia y búsqueda vectorial |
| Caché | Redis 7 Alpine | 6379 | Rate limiting, caché de sesiones |

### 3. Paquetes Compartidos (`packages/`)

| Paquete | Propósito |
|---------|-----------|
| `mtcg-common` | Config base (`BaseServiceSettings`), DB (`BaseDatabaseManager`), métricas, modelos compartidos |
| `mtcg-events` | Eventos y comandos Pydantic v2, envelopes (`EventEnvelope`, `BusinessEventEnvelope`) |
| `mtcg-nats-common` | Consumer base (`BaseConsumer`), outbox relay (`BaseOutboxRelay`), repository |
| `mtcg-common-tests` | Fixtures compartidas para tests de integración NATS |

### 4. Observabilidad

Stack completo via `docker-compose.observability.yml`: Prometheus, Grafana, Loki, Tempo, Alertmanager, Pyroscope, Uptime Kuma. Tracing (OpenTelemetry) configurado en los 9 servicios.

## Flujo de Datos Principal

```
1. Usuario escanea/importa cartas
         │
         ▼
2. BFF recibe petición → Publica cmd.ingest.submit.v1
         │
         ▼
3. Ingest Service valida → Publica evt.ingest.accepted.v1
         │
         ▼
4. Catalog Service resuelve cartas → Publica evt.catalog.resolved.v1
         │
         ▼
5. Library Service añade a colección → Publica evt.library.item_added.v1
         │
         ▼
6. Vector Service genera embeddings → Publica evt.vector.indexed.v1
         │
         ▼
7. Search Service actualiza índices → Listo para búsquedas
```

## Patrones Clave

### Event-Driven Architecture

Los servicios se comunican exclusivamente mediante eventos a través de NATS JetStream:
- **Comandos (`cmd.*`)**: Solicitudes de acción (ej: "ingesta estas cartas")
- **Eventos (`evt.*`)**: Hechos ocurridos (ej: "carta fue resuelta")
- **Sistema (`sys.*`)**: Eventos técnicos (ej: "health check")

### Multi-Tenancy

Todos los datos están segregados por `tenant_id`. Cada query filtra por tenant.

### Idempotencia

Todas las operaciones aceptan `idempotency_key` para garantizar que procesar el mismo mensaje múltiples veces produce el mismo resultado.

### Outbox Pattern

Las escrituras a base de datos y publicación de eventos ocurren en una sola transacción para garantizar consistencia.
