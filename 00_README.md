# Biblioteca Vectorizado Magic (Multi-TCG) - Documentación

Fecha: 2025-12-27

Este paquete contiene la documentación inicial para un sistema multi-juego de gestión de biblioteca de cartas/coleccionables, con arquitectura event-driven, broker NATS JetStream y almacenamiento transaccional en PostgreSQL. El vector search se implementa con pgvector usando embeddings a nivel de catálogo (global), y la biblioteca del usuario se resuelve por join/intersección.

## Índice de archivos

- `01_Requerimientos.md` - Requerimientos funcionales y no funcionales.
- `02_Arquitectura_EventDriven.md` - Arquitectura, flujos, envelope de eventos, outbox, idempotencia.
- `03_NATS_JetStream.md` - Streams, subjects, políticas de retención, DLQ y claves de orden.
- `04_Modelo_Datos_Postgres.md` - Esquema lógico (tablas, claves e índices recomendados).
- `05_Vector_Search_pgvector.md` - Estrategia de vectorización global (catálogo) y consultas híbridas.
- `06_Etapas_Desarrollo.md` - Etapas del desarrollo y entregables.
- `services/` - Especificación funcional por microservicio (API + eventos + datos + errores).

## Alcance de esta versión
- Definición técnica y funcional para MVP y camino de escalado.
- No incluye decisiones de UI/UX ni diseño visual.
- No incluye IaC/CI-CD, pero se dejan requisitos operativos para observabilidad y resiliencia.

## Convenciones
- Todos los eventos usan un envelope común (ver `02_Arquitectura_EventDriven.md`).
- Comunicación entre microservicios: por eventos. HTTP se reserva para:
  - entrada desde el cliente (BFF)
  - queries (Search, Deckbuilder)
  - operaciones administrativas/observabilidad
