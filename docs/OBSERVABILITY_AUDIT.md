# Auditoría de Observabilidad
**Fecha:** 2026-02-18 | **Stack:** Prometheus · Grafana · Loki · Tempo · Alertmanager · Pyroscope · Uptime Kuma
**Actualizado:** 2026-04-10 — ✅ TODOS los items CRÍTICOS e IMPORTANTES corregidos, incluyendo tracing en todos los servicios

---

## ✅ Estado Post-Fix (2026-04-10)

Todos los items críticos e importantes fueron corregidos:

| # | Item | Estado | Cambio |
|---|------|--------|--------|
| 1 | Reglas de alerta no cargadas | ✅ FIXED | Descomentado `rule_files` en prometheus.yml |
| 2 | Alertmanager no conectado | ✅ FIXED | Descomentado `alerting` en prometheus.yml |
| 3 | Sin canales de notificación | ✅ FIXED | Configurado email receivers en alertmanager.yml |
| 4 | Postgres Exporter no scrapeado | ✅ FIXED | Agregado job `postgres` a prometheus.yml |
| 5 | OCR sin métricas | ✅ FIXED | Agregado PrometheusASGIMiddleware + /metrics endpoint |
| 6 | Vector sin métricas | ✅ FIXED | Agregado PrometheusASGIMiddleware + /metrics endpoint |
| 7 | setup_db_metrics() vacío | ✅ FIXED | Implementado SQLAlchemy event listeners completos (query duration, pool, transactions) |
| 8 | Tracing solo en BFF | ✅ FIXED | `TEMPO_ENDPOINT` configurado en los 9 servicios via docker-compose |

**Pendiente (Nice to have):**
- Pyroscope client integration
- Uptime Kuma rules
- Dashboards por servicio

---

## Resumen ejecutivo (Original)

La infraestructura de observabilidad está **bien construida** (11 componentes corriendo) pero **parcialmente desconectada**. El problema más grave es que el pipeline de alertas está roto en tres niveles simultáneamente y no dispara nada. La instrumentación en los servicios es desigual: BFF tiene todo, OCR y Vector no tienen nada.

| Área | Estado |
|---|---|
| Métricas Prometheus | ✅ Completo — 9/9 servicios + Postgres Exporter |
| Logs (Loki) | ✅ Funciona — todos los servicios en JSON estructurado |
| Trazas (Tempo) | ✅ Completo — 9/9 servicios con `TEMPO_ENDPOINT` configurado |
| Alertas | ✅ Corregido — pipeline completo conectado |
| Dashboards Grafana | ⚠️ Parcial — 2 dashboards genéricos, sin dashboards por servicio |
| Profiling (Pyroscope) | ❌ Inactivo — sin cliente en ningún servicio |
| Uptime Kuma | ❌ Inactivo — sin reglas configuradas |
| DB Metrics | ✅ Completo — `setup_db_metrics()` con SQLAlchemy event listeners |

---

## 🔴 CRÍTICO — Pipeline de alertas roto en tres niveles

Este es el hallazgo más importante. Hay 6 reglas de alerta bien escritas en `infra/prometheus/alerts.yml`, pero **nunca se evalúan ni se entregan** porque el pipeline está cortado en tres lugares distintos.

### Nivel 1 — Las reglas no se cargan en Prometheus

En `infra/prometheus/prometheus.yml`, la sección `rule_files` está comentada:

```yaml
# rule_files:        ← COMENTADO
#   - 'alerts.yml'  ← las reglas no se cargan
```

**Consecuencia:** Prometheus no sabe que `alerts.yml` existe. Las 6 reglas nunca se evalúan.

### Nivel 2 — Prometheus no conoce a Alertmanager

En el mismo archivo, la sección `alerting` también está comentada:

```yaml
# alerting:                     ← COMENTADO
#   alertmanagers:
#     - static_configs:
#         - targets: ['alertmanager:9093']
```

**Consecuencia:** Aunque las reglas se cargaran, Prometheus no sabría a dónde mandar las alertas disparadas.

### Nivel 3 — Alertmanager no tiene canales de notificación

En `infra/alertmanager/alertmanager.yml`, los tres receivers (`default`, `critical`, `warning`) tienen el cuerpo vacío o comentado:

```yaml
receivers:
  - name: 'default'
    # slack_configs:   ← TODO COMENTADO
    #   - api_url: 'YOUR_WEBHOOK_URL'

  - name: 'critical'
    # slack_configs:
    #   - api_url: 'YOUR_WEBHOOK_URL'

  - name: 'warning'
    # slack_configs:
    #   - api_url: 'YOUR_WEBHOOK_URL'
```

**Consecuencia:** Aunque las dos primeras capas funcionaran, las alertas llegarían a Alertmanager y se perderían sin notificar a nadie.

### Reglas definidas (que nunca se evalúan)

| Alerta | Condición | Severidad |
|---|---|---|
| `ServiceDown` | Servicio caído > 1 min | critical |
| `HighErrorRate` | Tasa de error 5xx > 5% en 5 min | warning |
| `HighLatency` | p95 latencia > 1s en 5 min | warning |
| `WorkerDown` | Worker NATS caído > 2 min | critical |
| `PostgresDown` | PostgreSQL caído > 1 min | critical |
| `PostgresTooManyConnections` | Más de 80 conexiones activas | warning |
| `PostgresSlowQueries` | Query ejecutando > 30s | warning |

**Nota adicional:** Las alertas `PostgresDown`, `PostgresTooManyConnections` y `PostgresSlowQueries` dependen de métricas del Postgres Exporter (`pg_stat_activity_count`, `pg_slow_queries_max_duration_seconds`), que tampoco está siendo scrapeado (ver siguiente sección). Es decir, incluso si se descomentara todo, estas tres alertas nunca dispararían.

---

## ⚠️ Gaps de scraping en Prometheus

`infra/prometheus/prometheus.yml` tiene 8 jobs configurados. Faltan:

| Servicio | Puerto | Motivo de ausencia |
|---|---|---|
| **OCR** | 8005 | No tiene endpoint `/metrics` |
| **Vector** | 8006 | No tiene endpoint `/metrics` |
| **Postgres Exporter** | 9187 | Corre y tiene 4 queries custom, pero no está en el scrape config |
| **Workers** (consumers, outbox relays) | — | No exponen métricas HTTP |
| **Alertmanager** | 9093 | No se auto-monitorea |

### Jobs actualmente scrapeados

| Job | Target | Métricas |
|---|---|---|
| `bff` | host.docker.internal:8000 | http_requests_total, latencia, in_progress |
| `catalog` | host.docker.internal:8001 | idem |
| `library` | host.docker.internal:8002 | idem |
| `ingest` | host.docker.internal:8003 | idem |
| `search` | host.docker.internal:8004 | idem |
| `cadvisor` | cadvisor:8080 | CPU, memoria, red por contenedor |
| `node` | node-exporter:9100 | CPU, RAM, disco, red del host |
| `prometheus` | localhost:9090 | Self-monitoring |

### El Postgres Exporter tiene queries custom valiosas que nadie lee

`infra/postgres-exporter/queries.yaml` define:
- Conteo de conexiones activas por estado (`pg_stat_activity_count`)
- Tamaño de las bases de datos
- Tamaño de las tablas principales
- Duración máxima de queries lentas (`pg_slow_queries_max_duration_seconds`)

Todo esto corre, pero como no está en el scrape config, Prometheus nunca lo ve.

---

## ⚠️ Instrumentación desigual entre servicios

### Tracing (OTEL → Tempo)

Solo BFF tiene `TEMPO_ENDPOINT: http://tempo:4317` configurado en `docker-compose.services.yml`. El resto de los servicios no tiene la variable, por lo que el `tracing.py` de `mtcg-common` (si existe) no se inicializa.

**Consecuencia:** No hay distributed tracing entre servicios. Una request que pasa por BFF → Library → DB no tiene un trace end-to-end.

| Servicio | OTEL Tracing |
|---|---|
| BFF | ✅ Instrumentado (FastAPIInstrumentor + HTTPXClientInstrumentor) |
| Catalog | ❌ Sin `TEMPO_ENDPOINT` |
| Library | ❌ Sin `TEMPO_ENDPOINT` |
| Ingest | ❌ Sin `TEMPO_ENDPOINT` |
| Search | ❌ Sin `TEMPO_ENDPOINT` |
| OCR | ❌ Sin `TEMPO_ENDPOINT` |
| Vector | ❌ Sin `TEMPO_ENDPOINT` |

### Métricas Prometheus por servicio

OCR y Vector no tienen `PrometheusASGIMiddleware` ni endpoint `/metrics`. No hay forma de saber cuántas requests procesan, cuánto tardan, ni cuántos errores tienen.

| Servicio | `/metrics` endpoint | Middleware |
|---|---|---|
| BFF, Catalog, Library, Ingest, Search | ✅ | PrometheusASGIMiddleware (mtcg-common) |
| OCR | ❌ | No implementado |
| Vector | ❌ | No implementado |

### Database Metrics — placeholder no implementado

`packages/mtcg-common/src/mtcg_common/db_metrics.py` define 7 métricas de Prometheus (histogramas, gauges, counters para queries, conexiones, transacciones), pero `setup_db_metrics()` es un `pass` vacío con un comentario `TODO`:

```python
def setup_db_metrics(engine: object, db_name: str = "mtcg") -> None:
    # TODO: Implement SQLAlchemy event listeners
    pass
```

Nadie llama a esta función. Las métricas están registradas en Prometheus client pero nunca se populan con datos reales.

### Profiling (Pyroscope) — deployed but dark

Pyroscope corre en `:4040` y está configurado como datasource en Grafana. Pero ningún servicio tiene `pyroscope-client` en sus dependencias ni código de inicialización. El contenedor está levantado sin recibir datos de ningún lado.

---

## ✅ Qué funciona correctamente

### Logs (Loki + Promtail) — pipeline completo

Todos los servicios usan `structlog` con salida JSON a stdout. Promtail recoge los logs de Docker y los manda a Loki. Grafana puede consultarlos.

Campos extraídos automáticamente de los logs JSON:
- `timestamp`, `level`, `service`, `message`
- `tenant_id`, `user_id`, `request_id`, `correlation_id`
- `context`, `error`, `exception`

### Grafana — datasources y dashboards base

4 datasources configurados y provisionados automáticamente:
- Prometheus (métricas)
- Loki (logs)
- Tempo (trazas)
- Pyroscope (profiling)

2 dashboards provisionados:
- `mtcg-overview.json` — RPS y latencia por servicio
- `logs-overview.json` — Agregación de logs por nivel y servicio

### Container y host metrics

cAdvisor y Node Exporter corren y son scrapeados. Desde Grafana se puede ver CPU, memoria y red por contenedor y del host.

### BFF — observabilidad completa

El único servicio completamente instrumentado:
- Métricas HTTP via `PrometheusASGIMiddleware`
- Trazas OTEL enviadas a Tempo
- Logs estructurados con contexto de request (tenant, user, correlation_id)
- 5 funciones de logging categorizadas: request, query, workflow, audit, websocket

---

## Resumen de gaps por prioridad

### 🔴 Crítico

| # | Gap | Archivo a modificar | Cambio |
|---|---|---|---|
| 1 | Reglas de alerta no cargadas | `prometheus/prometheus.yml:16-17` | Descomentar `rule_files` |
| 2 | Alertmanager no conectado a Prometheus | `prometheus/prometheus.yml:10-13` | Descomentar sección `alerting` |
| 3 | Sin canales de notificación | `alertmanager/alertmanager.yml` | Configurar Slack webhook o email |

Los tres se resuelven en minutos. Sin esto, el sistema puede caerse y nadie se entera.

### 🟡 Importante

| # | Gap | Acción |
|---|---|---|
| 4 | Postgres Exporter no scrapeado | Agregar job `postgres-exporter` a `prometheus.yml` |
| 5 | OCR sin métricas | Agregar `PrometheusASGIMiddleware` al OCR service |
| 6 | Vector sin métricas | Agregar `PrometheusASGIMiddleware` al Vector service |
| 7 | `setup_db_metrics()` vacío | Implementar SQLAlchemy event listeners en `db_metrics.py` |

### 🟢 Nice to have

| # | Gap | Acción |
|---|---|---|
| 8 | Tracing solo en BFF | Agregar `TEMPO_ENDPOINT` al resto de servicios en `docker-compose.services.yml` |
| 9 | Pyroscope inactivo | Agregar `pyroscope-client` al BFF al menos |
| 10 | Uptime Kuma sin reglas | Configurar checks para las URLs de los servicios |
| 11 | Sin dashboards por servicio | Crear dashboards específicos para Catalog, Library, Search |
| 12 | Workers sin métricas | Exponer contadores de mensajes procesados / errores |

---

## Flujo real de datos (estado actual)

```
Servicios (BFF, Catalog, Library, Ingest, Search)
    │
    ├─ /metrics ──────────────────────────────→ Prometheus (scraping cada 15s)
    │                                               │
    │                                               ├─ TSDB (30 días retención)
    │                                               └─ Grafana (mtcg-overview)
    │
    ├─ stdout (JSON) → Docker logs → Promtail ──→ Loki (90 días retención)
    │                                               └─ Grafana (logs-overview)
    │
    └─ OTEL spans (solo BFF) ─────────────────→ Tempo (48h retención)
                                                    └─ Grafana (traces)

Alertas: ❌ definidas pero nunca evaluadas ni entregadas

cAdvisor ──→ Prometheus → Grafana
Node Exporter → Prometheus → Grafana

Postgres Exporter ──→ ❌ nadie lo scrapea
Pyroscope ──→ ❌ nadie le manda datos
Uptime Kuma ──→ ❌ sin reglas configuradas
OCR / Vector ──→ ❌ sin endpoint /metrics
```
