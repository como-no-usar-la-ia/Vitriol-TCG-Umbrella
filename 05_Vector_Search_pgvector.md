# 5. Vector Search con pgvector (estrategia global de catálogo)

## 5.1 Decisión
- Vectorización por `catalog_item` (global).
- La biblioteca del usuario no se replica como vectores.
- Para “buscar en mi colección” se hace:
  1) vector search en catálogo -> candidatos (`catalog_item_id`)
  2) join/intersección con `library_item` del usuario

## 5.2 Documento vectorizable (por juego)
El Vector Indexer construye un texto canónico por item de catálogo:
- Nombre canónico
- Tipo / categorías
- Texto de reglas (oracle_text o equivalente)
- Palabras clave (si existen y se derivan)
- Atributos relevantes serializados de forma estable (ej.: colores, costos, subtipos)

Regla: evitar ruido; priorizar señales semánticas útiles para sinergia y contexto.

## 5.3 Consultas híbridas (patrón recomendado)

### A) Búsqueda semántica global (catálogo)
- Input: query natural language + filtros
- Proceso:
  - embedding(query)
  - ANN search en `catalog_embedding`
  - aplicar filtros estructurados (por SQL o por prefiltrado)
- Output: lista de `catalog_item_id` + score

### B) Búsqueda “solo mis cartas”
- Input: query + user_id + filtros
- Proceso:
  - obtener top-K `catalog_item_id` por vector
  - `SELECT ... FROM library_item li JOIN catalog_item ci ... WHERE li.user_id=? AND ci.id IN (candidatos)`
- Output: resultados con `quantity`, `condition`, `tags`, etc.

## 5.4 Estrategia de actualización
- `catalog_embedding` se recalcula cuando:
  - cambia el texto canónico
  - cambia el modelo/version de embeddings
- Se recomienda reindexar por lotes fuera de horas pico si el catálogo crece.

## 5.5 Recomendación de índice inicial
- Para catálogo (30k MTG): HNSW suele ser una elección práctica para baja latencia y buen recall.
- Si el catálogo crece y el build/memoria se vuelve un problema: evaluar IVFFlat con tuning (lists/probes).
