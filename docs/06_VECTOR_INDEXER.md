# Vector Indexer - Documentación Técnica

> **Actualizado:** 2026-04-10 | El servicio está implementado con providers BGE-M3 (local) y GLM (cloud API), dimensión 1024.

## Overview

El **Vector Service** es un microservice que genera **embeddings** (representaciones vectoriales) de las cartas del catálogo para permitir **búsqueda semántica** en lenguaje natural.

**Ubicación:** `/home/desarrollador/ProyectoMagicTCG/microservices/vector/`

---

## ¿Qué es la Búsqueda Semántica?

### Búsqueda Tradicional vs. Semántica

| Búsqueda Tradicional | Búsqueda Semántica |
|---------------------|-------------------|
| "Lightning Bolt" | "cartas que hacen daño rápido" |
| Búsqueda exacta por nombre | Entiende el contexto y significado |
| Coincidencia de texto | Similitud semántica |
| ILIKE, full-text | Vector similarity (cosine) |

### Ejemplos de Búsqueda

```python
# Búsquedas que el Vector Indexer permite:
"cartas que destruyen artefactos"
"hechizos que aceleran el juego"
"criaturas voladoras baratas"
"cartas rojas de coste bajo"
"removal para commander"
"sinergia con counters"
```

---

## Estrategia: Vectorización Global del Catálogo

### Decisión de Arquitectura

**NO se vectoriza la librería de cada usuario.** Se vectoriza el **catálogo global** una sola vez.

```
┌─────────────────────────────────────────────────────────────────┐
│  ¿Por qué catálogo global y no por usuario?                    │
├─────────────────────────────────────────────────────────────────┤
│  • Catálogo: ~24k cartas (MTG) - estático y manejable         │
│  • Librerías: millones de items - dinámico y duplicado        │
│  • Para "buscar en mi colección":                              │
│      1) Vector search en catálogo → candidatos                │
│      2) JOIN con library_item del usuario                     │
└─────────────────────────────────────────────────────────────────┘
```

### Flujo de Búsqueda "Solo Mis Cartas"

```
Usuario: "cartas rojas que hacen daño rápido"
     │
     ▼
┌─────────────────────────────────────────────────────────────────┐
│  1. Vector Indexer                                              │
│     - Convierte query → embedding vector                       │
│     - ANN search en catalog_embedding                          │
│     - Retorna: catalog_item_id + similarity score              │
└────────────────────┬────────────────────────────────────────────┘
                     │
                     ▼ candidatos: [id1, id2, id3, ...]
                     │
                     ▼
┌─────────────────────────────────────────────────────────────────┐
│  2. Search Service / Library Service                            │
│     SELECT * FROM library_item li                              │
│     WHERE li.user_id = ? AND li.catalog_item_id IN (candidatos)│
│                                                                  │
│     Aplica filtros adicionales (color=R, price<5, etc.)       │
└─────────────────────────────────────────────────────────────────┘
```

---

## Documento Vectorizable

Para cada carta, se construye un **texto canónico** rico en semántica:

### Componentes del Documento

```python
doc_text = f"""
{canonical_name}
{type_line}
{oracle_text}
Keywords: {extract_keywords(oracle_text)}
Mana Cost: {mana_cost}
Converted Mana Cost: {cmc}
Rarity: {rarity}
Set: {set_name}
Colors: {colors}
"""
```

### Ejemplo: Lightning Bolt

```
Lightning Bolt
Instant - Red
Deal 3 damage to any target.
Keywords: damage, burn, target, spell, instant
Mana Cost: {R}
Converted Mana Cost: 1.0
Rarity: common
Set: Masters 25
Colors: ["R"]
```

**Regla:** Evitar ruido; priorizar señales semánticas útiles para sinergia y contexto.

---

## Tabla: catalog_embedding

### Esquema SQL

```sql
CREATE TABLE catalog_embedding (
    id                  UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    catalog_item_id     UUID NOT NULL REFERENCES catalog_item(id) ON DELETE CASCADE UNIQUE,

    -- Vector embedding (dimensiones dependen del modelo)
    embedding           vector(1024),  -- BGE-M3: 1024, GLM: 1024

    -- Metadata del embedding
    embedding_model     VARCHAR(100) NOT NULL,   -- "BAAI/bge-m3" / "glm-embedding-3"
    embedding_version   INTEGER DEFAULT 1,

    -- Filtros pre-computados para búsqueda híbrida
    filters             JSONB DEFAULT '{}',      -- {colors: ["R"], types: ["Instant"], cmc: 1.0}

    -- Debug/audit
    doc_text            TEXT,                    -- Texto original usado para embedding

    -- Timestamps
    created_at          TIMESTAMPTZ DEFAULT NOW(),
    updated_at          TIMESTAMPTZ DEFAULT NOW()
);

-- Índice HNSW para búsqueda rápida (ANN)
CREATE INDEX idx_catalog_embedding_vector
    ON catalog_embedding
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64);

-- Índice GIN para filtros JSONB
CREATE INDEX idx_catalog_embedding_filters
    ON catalog_embedding USING gin(filters);
```

---

## Modelos de Embeddings

### Providers Implementados

| Modelo | Dimensiones | Costo | Calidad | Velocidad | Proveedor |
|--------|-------------|-------|---------|-----------|-----------|
| `BAAI/bge-m3` | 1024 | Gratis | Multilingual SOTA | 🟡 Medio | BAAI (local, default) |
| `glm-embedding-3` | 1024 | API cloud | ⭐⭐⭐⭐⭐ | 🟢 Rápido | Zhipu/GLM (cloud API) |

> **Nota histórica:** La spec original contemplaba OpenAI y sentence-transformers (mpnet, MiniLM). La implementación final eligió BGE-M3 por su calidad multilingual (esencial para cartas en español) y GLM como alternativa cloud.

### Providers descartados en implementación

| Modelo | Dim | Por qué se descartó |
|--------|-----|---------------------|
| `text-embedding-3-small` (OpenAI) | 1536 | Costo recurrente, dependencia de API externa |
| `all-mpnet-base-v2` | 768 | Menor calidad multilingual que BGE-M3 |
| `all-MiniLM-L6-v2` | 384 | Demasiado bajo para distinguir cartas similares |

---

## Requerimientos de Hardware

### CPU-only (sin GPU)

**Viable para MVP** - Procesamiento one-time o batch nocturno:

| Modelo | Tiempo (24k cartas) | CPU recomendado |
|--------|---------------------|-----------------|
| `all-MiniLM-L6-v2` | ~15-20 min | i5/i7 moderno |
| `all-mpnet-base-v2` | ~30-40 min | i5/i7 moderno |

### GPU Recomendada

#### Mínimo
| GPU | VRAM | Consumo | Precio aprox |
|-----|------|---------|--------------|
| GTX 1050 Ti | 4 GB | 75W | ~$80-100 usado |
| GTX 1650 | 4 GB | 75W | ~$120-150 |

#### Recomendado
| GPU | VRAM | Consumo | Precio aprox |
|-----|------|---------|--------------|
| RTX 3050 | 8 GB | 130W | ~$250-300 |
| RTX 3060 | 12 GB | 170W | ~$300-350 |

#### Overkill (excelente pero no necesario)
| GPU | VRAM | Consumo | Precio aprox |
|-----|------|---------|--------------|
| RTX 3080 | 10 GB | 320W | ~$600-700 |
| RTX 4070 | 12 GB | 200W | ~$600-700 |

### Rendimiento con RTX 3080 10GB

| Modelo | Dimensiones | Tiempo (24k cartas) | VRAM usado |
|--------|-------------|---------------------|------------|
| `all-MiniLM-L6-v2` | 384 | ~20-30 seg | <500 MB |
| `all-mpnet-base-v2` | 768 | ~30-45 seg | ~1 GB |
| `e5-large-v2` | 1024 | ~45-60 seg | ~1.5 GB |
| `bge-m3` | 1024 | ~1 min | ~2 GB |

**Con RTX 3080:**
- ✅ 10-20x más rápido que CPU
- ✅ 24k cartas en ~30-60 segundos
- ✅ 8-9 GB de VRAM de sobra
- ✅ Puede correr cualquier modelo de embeddings

---

## Análisis de Costo (MTG - 24k cartas)

```
Texto promedio por carta: ~100 tokens
Total tokens: 24,000 × 100 = 2.4M tokens

OpenAI text-embedding-3-small:
- Index inicial: 2.4M × $0.02 / 1M = ~$0.05
- Re-indexación mensual: ~$0.05
- Anual: ~$0.60

sentence-transformers:
- Costo: $0
- Costo compute (GPU/CPU): depende de infraestructura
```

---

## Arquitectura del Servicio

```
vector/
├── src/vector_service/
│   ├── __init__.py
│   ├── config.py              # VectorSettings (provider, model, dimension)
│   ├── main.py                # FastAPI app + lifespan
│   ├── db/
│   │   ├── __init__.py
│   │   ├── models.py          # CatalogEmbedding, EMBEDDING_DIM=1024
│   │   ├── repository.py      # Embeddings CRUD + pgvector queries
│   │   └── database.py        # Engine + sessions (BaseDatabaseManager)
│   ├── embeddings/
│   │   ├── __init__.py
│   │   ├── base.py            # Interfaz abstracta BaseEmbeddingProvider
│   │   ├── bge_m3.py          # BGEM3Provider (BAAI/bge-m3, local, default)
│   │   ├── glm.py             # GLMProvider (Zhipu cloud API)
│   │   └── factory.py         # create_embedding_provider()
│   ├── document.py            # Construir doc_text canónico
│   ├── consumer.py            # NATS consumer (evt.catalog.*)
│   ├── indexer.py             # Lógica de indexación batch
│   └── api/
│       ├── __init__.py
│       └── routes.py          # Endpoints (reindex, status, search)
├── tests/
│   ├── conftest.py
│   ├── test_indexer.py        # 87 tests
│   ├── test_security.py       # 38 tests
│   ├── test_routes.py         # 15 tests
│   ├── test_providers.py      # 13 tests
│   ├── test_consumer.py       # 7 tests
│   ├── test_embeddings.py     # 6 tests
│   ├── test_repository_unit.py # 4 tests
│   ├── test_repository.py     # 2 tests
│   └── integration/           # Pendiente (requiere DB real)
├── pyproject.toml
└── README.md
```

---

## Eventos NATS

### Consume

| Evento | Cuando |
|--------|--------|
| `evt.catalog.imported.v1` | Catálogo importado desde Scryfall |
| `evt.catalog.card_updated.v1` | Carta actualizada |

### Produce

| Evento | Cuando |
|--------|--------|
| `evt.vector.indexed.v1` | Embedding generado exitosamente |
| `evt.vector.failed.v1` | Error en la generación |

### Eventos - Ejemplos

```python
from mtcg_events import VectorIndexedEvent, VectorFailedEvent

# Embedding generado
event = VectorIndexedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    catalog_card_id="scryfall-abc123",
    card_name="Lightning Bolt",
    embedding_model="all-mpnet-base-v2",
    embedding_dimensions=768
)

# Error
event = VectorFailedEvent.create(
    event_id=uuid4(),
    occurred_at=datetime.now(UTC),
    tenant_id="tenant-123",
    correlation_id="corr-789",
    idempotency_key="idem-001",
    catalog_card_id="scryfall-abc123",
    error_code="embedding_generation_failed",
    error_message="API timeout"
)
```

---

## CLI

```bash
# Crear embeddings para todo el catálogo
vector-service index-all

# Crear embeddings para un set específico
vector-service index-set --set-code "neo"

# Crear embeddings para una carta específica
vector-service index-card --card-id "scryfall-abc123"

# Verificar estado de indexación
vector-service status

# Reindexar con nuevo modelo
vector-service reindex --model "all-mpnet-base-v2"

# Health check
vector-service health

# Start NATS consumer
vector-service consumer

# Start HTTP API (opcional)
vector-service serve
```

---

## Configuración

### Environment Variables

```bash
# Service
VECTOR_API_PORT=8006
VECTOR_API_HOST=0.0.0.0

# Embedding Configuration
VECTOR_EMBEDDING_PROVIDER=bge-m3  # bge-m3 | glm
VECTOR_EMBEDDING_MODEL_NAME=BAAi/bge-m3
VECTOR_EMBEDDING_DIMENSIONS=1024
VECTOR_BATCH_SIZE=32

# GLM (si provider=glm)
GLM_API_KEY=...

# sentence-transformers (si provider=bge-m3)
SENTENCE_TRANSFORMERS_DEVICE=cpu  # cuda | cpu
SENTENCE_TRANSFORMERS_CACHE_DIR=/tmp/models

# Indexing
VECTOR_INDEX_CONCURRENCY=4
VECTOR_INDEX_CHANGES_ONLY=false  # true para solo cambios, false para reindex completo

# Database (compartido)
DATABASE_URL=postgresql+asyncpg://__REDACTADO_URL_CON_CREDENCIAL_DE_MICROSERVICES_SEAR__@localhost:5432/mtcg

# NATS
NATS_URL=__REDACTADO_NATS_USER_PASS__//localhost:4222
NATS_JS_DOMAIN=mtcg
VECTOR_NATS_CONSUMER_NAME=vector-service

# Logging
LOG_LEVEL=INFO
```

---

## Búsqueda Híbrida

### A) Búsqueda Semántica Global (Catálogo)

```python
# Input: "cartas que destruyen artefactos"
# 1. Convierte query → embedding
query_vector = embedding_service.encode("cartas que destruyen artefactos")

# 2. ANN search en catalog_embedding
SELECT
    ci.id,
    ci.name,
    ci.oracle_text,
    ce.embedding <=> :query_vector AS distance
FROM catalog_embedding ce
JOIN catalog_item ci ON ci.id = ce.catalog_item_id
ORDER BY distance
LIMIT 20;

# 3. Aplicar filtros estructurados (color, CMC, precio)
WHERE ci.attributes->>'colors' @> '["R"]'
  AND ci.cmc <= 3.0;
```

### B) Búsqueda "Solo Mis Cartas"

```python
# 1. Obtener top-K catalog_item_id por vector
candidatos = vector_search(
    query="cartas rojas de coste bajo",
    top_k=100,
    filters={"colors": ["R"], "cmc_max": 3.0}
)

# 2. Intersectar con library del usuario
SELECT
    li.id,
    li.quantity,
    li.condition,
    ci.name,
    ci.set_code
FROM library_item li
JOIN catalog_item ci ON ci.id = li.catalog_item_id
WHERE li.user_id = :user_id
  AND ci.id IN (:candidatos)
ORDER BY ci.name;
```

---

## Estrategia de Actualización

El embedding se recalcula cuando:

1. **Cambio en el texto canónico** - La carta actualiza su oracle_text
2. **Cambio de modelo** - Nueva versión de embeddings
3. **Reindexación masiva** - Fuera de horas pico si el catálogo crece

```python
# Reindexación selectiva (solo cambios)
vector_service reindex --changes-only

# Reindexación completa (nuevo modelo)
vector_service reindex --model "bge-m3" --full
```

---

## Recomendación de Implementación

### Fase 1: MVP
- **Provider**: BGE-M3 (local, default)
- **Model**: `BAAI/bge-m3`
- **Hardware**: CPU del servidor existente
- **Costo**: $0

### Fase 2: Producción
Alternativa GLM (cloud API) si:
- Se necesita menor latencia en indexación masiva
- Se quiere descargar compute del servidor local
- El costo de API es aceptable

### Factory Pattern (implementado)

```python
# embeddings/factory.py — provider selection via config
def create_embedding_provider(settings: VectorSettings) -> BaseEmbeddingProvider:
    if settings.embedding_provider == "bge-m3":
        return BGEM3Provider(settings)
    elif settings.embedding_provider == "glm":
        return GLMProvider(settings)
    raise ValueError(f"Unknown provider: {settings.embedding_provider}")
```

---

## Métricas y Monitoreo

### Métricas Clave

| Métrica | Descripción |
|---------|-------------|
| `vector_index_total` | Total de cartas indexadas |
| `vector_index_pending` | Cartas pendientes de indexación |
| `vector_index_failed` | Cartas que fallaron en indexación |
| `vector_avg_index_time` | Tiempo promedio de indexación por carta |
| `vector_last_index_time` | Timestamp de última indexación |

### Health Check

```json
{
  "status": "healthy",
  "service": "vector-indexer",
  "version": "0.1.0",
  "timestamp": "2026-02-04T12:00:00Z",
  "embedding": {
    "provider": "sentence-transformers",
    "model": "all-mpnet-base-v2",
    "dimensions": 768,
    "device": "cuda"
  },
  "index": {
    "total": 24000,
    "pending": 0,
    "failed": 0,
    "last_index": "2026-02-04T11:30:00Z"
  }
}
```

---

## Testing

```bash
cd microservices/vector

# Crear venv
python3 -m venv .venv
source .venv/bin/activate

# Instalar
pip install -e ".[dev]"

# Tests
pytest tests/ -v

# Tests con coverage
pytest tests/ --cov=vector_service --cov-report=html

# Tests específicos
pytest tests/test_embedding_local.py -v
pytest tests/test_repository.py -v
```

---

## Troubleshooting

### Error: CUDA out of memory

```bash
# Reducir batch size
VECTOR_BATCH_SIZE=16

# O forzar CPU
SENTENCE_TRANSFORMERS_DEVICE=cpu
```

### Error: Model download failed

```bash
# Especificar cache directory
SENTENCE_TRANSFORMERS_CACHE_DIR=/tmp/st_models
```

### Embeddings lentos en CPU

```python
# Usar modelo más pequeño
model = SentenceTransformer('all-MiniLM-L6-v2')

# O reducir batch size
model.encode(texts, batch_size=8)
```

---

## Referencias

- [sentence-transformers](https://www.sbert.net/)
- [OpenAI Embeddings](https://platform.openai.com/docs/guides/embeddings)
- [pgvector](https://github.com/pgvector/pgvector)
- [HNSW Algorithm](https://arxiv.org/abs/1603.09320)
