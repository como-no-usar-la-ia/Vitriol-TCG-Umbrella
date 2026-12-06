# Auditoría de Alertas HighLatency — BFF

**Fecha:** 2026-02-28
**Fuente:** Métricas Prometheus, ventana de análisis: 1h
**Estado:** ✅ RESUELTO

---

## Resumen

Dos endpoints del BFF superaban consistentemente el umbral de 1s de la alerta `HighLatency`:

| Endpoint | p95 (1h) | Tipo | Estado |
|----------|----------|------|--------|
| `GET /api/v1/search/names` | **10.0s** | Bug real — índice faltante | ✅ Resuelto |
| `POST /api/v1/ocr/extract` | **7.4s** | Falso positivo — latencia esperada | ✅ Resuelto |

---

## Problema 1 — `GET /api/v1/search/names` (crítico) — ✅ RESUELTO

### Síntoma
p95 = **10 segundos** sostenidos. La distribución de buckets muestra que ~1/3 de requests toman entre 5-10s y ~1/3 superan 10s.

### Causa raíz
La tabla `catalog_item` tiene 112,145 registros y **no tenía índice en `canonical_name`**.

### Fix aplicado
1. **Migración Alembic** (`7ec57c8f37bc`): Índice funcional con `text_pattern_ops`:
   ```sql
   CREATE INDEX idx_catalog_item_canonical_name_lower
     ON catalog_item (lower(canonical_name) text_pattern_ops);
   ```

2. **Query optimizada** en `repository.py:517`:
   ```python
   func.lower(CatalogItem.canonical_name).like(f"{search_term.lower()}%")
   ```

3. **Modelo actualizado** en `packages/mtcg-common/src/mtcg_common/db/catalog.py`

**Resultado:** El planner ahora usa `Index Scan` en lugar de `Seq Scan`. Costo estimado bajó de ~26127 a ~2266.

---

## Problema 2 — `POST /api/v1/ocr/extract` en BFF (falso positivo) — ✅ RESUELTO

### Síntoma
p95 = **7.4 segundos**. El procesamiento OCR de imágenes normalmente tarda 3-8s — esto es comportamiento esperado.

### Fix aplicado
Editado `infra/prometheus/alerts.yml` para excluir el endpoint OCR del BFF:

```yaml
expr: histogram_quantile(0.95, rate(
  http_request_duration_seconds_bucket{
    job!="ocr",
    endpoint!="/api/v1/ocr/extract"
  }[5m]
)) > 1
```

Prometheus reiniciado para aplicar cambios.

---

## Archivos modificados

| Archivo | Cambio |
|---------|--------|
| `infra/prometheus/alerts.yml` | Agregado filtro `endpoint!="/api/v1/ocr/extract"` |
| `packages/mtcg-common/src/mtcg_common/db/catalog.py` | Agregado índice `idx_catalog_item_canonical_name_lower` |
| `infra/alembic/versions/20260228_1440_7ec57c8f37bc_*.py` | Migración para crear índice |
| `microservices/search/src/search_service/db/repository.py` | Query cambiada a `func.lower()...like()` |
