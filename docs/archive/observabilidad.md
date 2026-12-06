# Observabilidad - MTCG Microservices

**Fecha de implementación:** 2026-02-06
**Versión:** 1.0

## Overview

Sistema de observabilidad completo para todos los microservicios MTCG, incluyendo:

- **Prometheus**: Recolección y almacenamiento de métricas
- **Loki**: Centralización de logs
- **Grafana**: Dashboards y visualización
- **cAdvisor**: Métricas de contenedores Docker
- **Node Exporter**: Métricas de hardware del host

## Arquitectura

```
┌─────────────────────────────────────────────────────────────────┐
│                         Grafana (3000)                          │
│                   Dashboards & Alertas                         │
└─────────────────────────────────────────────────────────────────┘
                              │
                ┌─────────────┴─────────────┐
                │                           │
                ▼                           ▼
┌───────────────────────┐       ┌───────────────────────┐
│     Prometheus        │       │         Loki          │
│   (port 9090)         │       │   (port 3100)         │
│                       │       │                       │
│  • Métricas apps      │       │  • Logs centralizados │
│  • Métricas containers│       │  • Búsqueda de logs   │
│  • Métricas hardware  │       │  • Labels & filtros   │
└───────────────────────┘       └───────────────────────┘
                │                           ▲
                │                           │
        ┌───────┴────────┐                  │
        │                │                  │
        ▼                ▼                  │
┌──────────────┐  ┌──────────────┐         │
│  cAdvisor    │  │Node Exporter │         │
│  (port 8080) │  │ (port 9100) │         │
└──────────────┘  └──────────────┘         │
                                           │
                              ┌────────────┴─────────┐
                              │      Promtail        │
                              │  (lee logs Docker)   │
                              └─────────────────────┘
```

## Servicios y Puertos

| Servicio | Puerto | Propósito | URL |
|----------|--------|-----------|-----|
| Prometheus | 9090 | Scraping métricas | http://localhost:9090 |
| Loki | 3100 | Almacenamiento logs | http://localhost:3100 |
| Grafana | 3000 | Visualización | http://localhost:3000 |
| cAdvisor | 8080 | Métricas contenedores | http://localhost:8080 |
| Node Exporter | 9100 | Métricas hardware | http://localhost:9100/metrics |

## Inicio

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
docker compose up -d prometheus loki promtail grafana cadvisor node-exporter
```

## Métricas Estándar por Servicio

### Métricas HTTP (automáticas)

Todas las métricas son expuestas en `/metrics` en formato Prometheus:

```prometheus
# Contador de requests totales
http_requests_total{method="GET",endpoint="/health",status="200"}

# Histograma de latencia
http_request_duration_seconds_bucket{method="GET",endpoint="/health",le="0.005"}
http_request_duration_seconds_sum{method="GET",endpoint="/health"}
http_request_duration_seconds_count{method="GET",endpoint="/health"}

# Requests en progreso
http_requests_in_progress{method="GET",endpoint="/health"}

# Info del servicio
service_info{name="library-service",version="0.1.0",environment="development"}
```

### Métricas Python (prometheus_client)

```prometheus
python_gc_objects_collected_total
python_info
process_cpu_seconds_total
process_resident_memory_bytes
process_open_fds
```

## Uso por Servicio

### 1. Library Service

```python
from mtcg_common.metrics import (
    PrometheusASGIMiddleware,
    init_metrics,
    metrics_endpoint,
)

from mtcg_common.logging import configure_logging, get_logger

# Configurar logging
configure_logging(
    service_name="library-service",
    environment="development",
    log_level="INFO",
    json_format=True,
)

logger = get_logger(__name__)

# Configurar middleware de métricas
app.add_middleware(PrometheusASGIMiddleware, app_name="library-service")

# Inicializar métricas en lifespan
init_metrics(
    service_name="library-service",
    service_version="0.1.0",
    environment="development",
)

# Endpoint de métricas
@app.get("/metrics")
async def metrics():
    return await metrics_endpoint()
```

### 2. NATS Consumer Metrics (específico Library)

El Library Service tiene métricas adicionales para consumers NATS:

```python
from library_service.api.metrics import ConsumerMetrics

metrics = ConsumerMetrics(
    stream_name="S_EVT",
    consumer_name="catalog-resolved-consumer",
    subject="evt.catalog.resolved.v1",
    messages_processed=1234,
    messages_failed=2,
    is_running=True,
)
```

## Métricas de Base de Datos (PENDIENTE - Futuro)

### Placeholder para métricas DB

Espacio reservado para agregar métricas específicas de base de datos:

```python
# TODO: Agregar métricas de base de datos
# Ubicación: packages/mtcg-common/src/mtcg_common/db_metrics.py

from prometheus_client import Histogram, Gauge

# Métricas pendientes de implementar:

# db_query_duration_seconds - Tiempo de ejecución de queries
# db_connections_active - Conexiones activas
# db_connections_idle - Conexiones inactivas
# db_transactions_total - Transacciones totales
# db_transactions_failed - Transacciones fallidas
# db_rows_affected_total - Filas afectadas por operaciones

# Ejemplo de implementación futura:
"""
from sqlalchemy import event
from sqlalchemy.engine import Engine
import time

@event.listens_for(Engine, "before_cursor_execute")
def before_cursor_execute(conn, cursor, statement, parameters, context, executemany):
    context._query_start_time = time.time()

@event.listens_for(Engine, "after_cursor_execute")
def after_cursor_execute(conn, cursor, statement, parameters, context, executemany):
    total = time.time() - context._query_start_time
    db_query_duration_seconds.labels(
        db=conn.engine.name,
        statement_type=statement.split()[0].upper()
    ).observe(total)
"""
```

### Métricas DB recomendadas

| Métrica | Tipo | Labels | Descripción |
|---------|------|--------|-------------|
| `db_query_duration_seconds` | Histogram | db, statement_type | Duración queries |
| `db_connections_active` | Gauge | db | Conexiones activas |
| `db_connections_idle` | Gauge | db | Conexiones inactivas |
| `db_pool_size` | Gauge | db | Tamaño del pool |
| `db_transactions_total` | Counter | db, status | Contador transacciones |
| `db_rows_affected_total` | Counter | db, operation | Filas afectadas |

## Logging Estructurado

### Formato de logs

```json
{
  "timestamp": "2026-02-06T10:30:00.123Z",
  "level": "info",
  "service": "library-service",
  "environment": "development",
  "tenant_id": "tenant_123",
  "user_id": "user_456",
  "request_id": "abc-123-def",
  "correlation_id": "correlation-xyz",
  "message": "Processing card addition",
  "context": {
    "card_id": "card_789",
    "action": "add_to_library"
  }
}
```

### Configuración

```python
from mtcg_common.logging import configure_logging, get_logger

configure_logging(
    service_name="my-service",
    environment="development",
    log_level="INFO",
    json_format=True,  # False para desarrollo humano-readable
)

logger = get_logger(__name__)
logger.info("Event occurred", extra_context="value")
```

## Dashboards Grafana

### Dashboard: MTCG Overview

Dashboard pre-configurado con:
- Requests por segundo (por servicio)
- Latencia P50, P95, P99
- Tasa de errores 5xx
- Health status de servicios
- CPU por contenedor
- Memoria por contenedor
- Hardware del host

### Acceso

1. Abrir http://localhost:3000
2. Credenciales: admin/admin
3. Navegar a Dashboards → MTCG → MTCG - Overview

## Configuración de Prometheus

### Archivo: `infra/prometheus/prometheus.yml`

- **Scrape interval**: 15 segundos
- **Retención**: 30 días
- **Targets**: 5 microservicios + infraestructura

### Agregar nuevo servicio

```yaml
scrape_configs:
  - job_name: 'new-service'
    static_configs:
      - targets: ['host.docker.internal:PORT']
        labels:
          service: 'new-service'
          component: 'component-name'
```

## Alertas (Futuro)

Archivo: `infra/prometheus/alerts.yml`

Alertas pre-configuradas (no activas):
- ServiceDown
- HighErrorRate
- HighLatency
- HighCPUUsage
- HighMemoryUsage
- LowDiskSpace

Para activar alertas, agregar Alertmanager en docker-compose.yml.

## Comandos Útiles

### Verificar targets en Prometheus

```bash
curl http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health: .health}'
```

### Query métricas en Prometheus

```bash
# Requests por servicio
curl 'http://localhost:9090/api/v1/query?query=sum(rate(http_requests_total[5m])) by (job)'

# Latencia P95
curl 'http://localhost:9090/api/v1/query?query=histogram_quantile(0.95, rate(http_request_duration_seconds_bucket[5m]))'

# Error rate
curl 'http://localhost:9090/api/v1/query?query=sum(rate(http_requests_total{status=~"5.."}[5m])) / sum(rate(http_requests_total[5m]))'
```

### Ver logs en Loki

```bash
# Búsqueda __REDACTADO_PASSWORDS__
curl -G 'http://localhost:3100/loki/api/v1/query' \
  --data-urlencode 'query={service="library-service"}' \
  --data-urlencode 'limit=100'

# Con filtros
curl -G 'http://localhost:3100/loki/api/v1/query' \
  --data-urlencode 'query={service="library-service"} |= "error"' \
  --data-urlencode 'start=2026-02-06T00:00:00Z' \
  --data-urlencode 'end=2026-02-06T23:59:59Z'
```

## Mantenimiento

### Limpieza de datos

- **Prometheus**: Retención automática 30 días
- **Loki**: Retención automática 90 días

Para cambiar retención, modificar en `docker-compose.yml`:
```yaml
prometheus:
  command:
    - '--storage.tsdb.retention.time=60d'  # Cambiar aquí
```

## Troubleshooting

### Servicio no aparece en Prometheus

1. Verificar que el servicio está corriendo:
   ```bash
   curl http://localhost:PORT/health
   ```

2. Verificar endpoint de métricas:
   ```bash
   curl http://localhost:PORT/metrics
   ```

3. Verificar targets en Prometheus UI:
   http://localhost:9090/targets

### Logs no aparecen en Loki

1. Verificar Promtail está corriendo:
   ```bash
   docker logs mtcg-promtail
   ```

2. Verificar configuración de labels en Promtail

3. Revisar logs de contenedor:
   ```bash
   docker logs mtcg-loki
   ```

## Próximos Pasos

1. **Alertas**: Implementar Alertmanager para notificaciones
2. **Métricas DB**: Agregar métricas específicas de PostgreSQL
3. **Métricas NATS**: Exponer métricas de JetStream
4. **Tracing**: Integrar Jaeger para distributed tracing
5. **Dashboards**: Crear dashboards específicos por servicio
