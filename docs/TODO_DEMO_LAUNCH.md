# TODO Demo Launch
**Proyecto:** ProyectoMagicTCG | **Fecha:** 2026-02-26 | **Servicios:** 8/8 funcionando | **Tests:** 1323/1323 (100%)**

> **Nota sobre tests:**
> - Total: **1323 tests** (todos pasando)
> - Integration tests requieren `make test-infra` (NATS aislado en puerto 4223)

---

## ✅ RESUELTOS

- ~~**Exact match en scan → formulario directo**~~ ✅ Hecho (2026-02-18)
- ~~**Permisos de cámara en Android**~~ ✅ Hecho (2026-02-18)
- ~~**BFF `/readiness` real**~~ ✅ Hecho (2026-02-20) - Verifica Redis + servicios downstream
- ~~**Tests de integración flaky**~~ ✅ Hecho (2026-02-20) - NATS aislado en puerto 4223
- ~~**Health gate en nats-setup**~~ ✅ Hecho (2026-02-20) - Verifica streams antes de iniciar workers

---

## ~~🔴 CRÍTICO — Búsqueda semántica: resultados irrelevantes de relleno~~ ✅ RESUELTO (2026-02-26)

### Implementado

- `min_similarity` agregado con default 0.5 en:
  - `vector/repository.py` — filtro en queries SQL
  - `vector/routes.py` — parámetro en request bodies
  - `bff/services/vector_client.py` — propagación del parámetro
  - `bff/search.py` — query param expuesto en endpoints

### Diagnóstico original (resuelto)

El pipeline funciona correctamente en infraestructura:
- Modelo en producción: `intfloat/multilingual-e5-large` (configurado en `infra/docker-compose.services.yml:375`)
- E5 prefixes correctamente aplicados: `"passage: "` al indexar (`bge_m3.py:45`), `"query: "` al buscar (`bge_m3.py:59`)
- HNSW index poblado (37k embeddings MTG + 920 Lairen)

**El problema era:** En `repository.py:148`, la query era:
```python
stmt = stmt.order_by("distance").limit(limit)   # limit = 20 siempre
```

No había filtro de distancia mínima. La función retornaba **siempre exactamente 20 resultados** sin importar qué tan bajos fueran los scores de similitud.

---

## ~~🟡 IMPORTANTE — Set codes Lairen: matching fuzzy por nombre~~ ✅ RESUELTO (2026-02-26)

### Implementado

Fuzzy match para set codes de Lairen en `ocr/processor.py`:
- Lista de set codes conocidos: `ancestros`, `cataclismo`, `fundamentos`, `hermandad`, `hermandad en berin`, `imperio`, `pacto secreto`, `profundidades`, `trono compartido`
- Primero busca substring exacto
- Si no encuentra, hace fuzzy match con `difflib.get_close_matches()` (cutoff 0.6)
- También intenta con pares y tríos de palabras consecutivas para nombres compuestos

### Contexto original (resuelto)

Los set codes de Lairen en la DB son palabras completas en español:

| set_code           | cartas |
|--------------------|--------|
| ancestros          | 122    |
| cataclismo         | 120    |
| fundamentos        | 49     |
| hermandad          | 1      |
| hermandad en berin | 125    |
| imperio            | 124    |
| pacto secreto      | 126    |
| profundidades      | 124    |
| trono compartido   | 130    |

El OCR buscaba patrones alfanuméricos de 2-5 chars (`ONE`, `SS2`, `M21`) y nunca matcheaba "trono compartido".

---

## 🟠 CONFIGURACIÓN PREVIA A DEMO

### Checklist 30 min antes

```bash
# Verificar que todos los servicios están corriendo y sanos
cd /home/desarrollador/ProyectoMagicTCG/infra && make health

# Si alguno no está corriendo:
make full   # infra + servicios + workers + observability

# Verificar ngrok activo
./ngrok.sh status
# Si no está:
./ngrok.sh start
# URL esperada: https://demo.example.invalid
```

**Credenciales de demo:**
- Email: `demo2@example.com`
- Password: `__REDACTADO_MCP_BFF_PASSWORD__`

**Credenciales de desarrollo:**
- Email: `test@example.com`
- Password: `__REDACTADO_PASSWORD__`

### Issues conocidos (Flutter)

| Issue | Descripción | Workaround |
|-------|-------------|------------|
| Preview vs captura OCR | Puede haber discrepancia menor entre lo que muestra el preview de cámara y la imagen capturada para OCR | Verificar que la carta esté bien encuadrada antes de capturar |
| Enfoque de cámara | El auto-focus puede no ser óptimo en todos los dispositivos | Usar botón de refocus manual |

---

## 🟢 NICE-TO-HAVE (post-demo)

| Item | Archivo | Notas |
|---|---|---|
| ~~Feedback de progreso detallado en scan~~ | `mobile/lib/features/scan/scan_screen.dart` | ✅ HECHO Flutter (2026-02-26) |
| ~~Batch mode para escaneo~~ | `mobile/lib/providers/scan_provider.dart` | ✅ HECHO Flutter (2026-02-26) |
| ~~Fix editar carta (PATCH→PUT)~~ | `mobile/lib/services/library_service.dart` | ✅ HECHO Flutter (2026-02-26) |
| ~~Camera lifecycle fix~~ | `mobile/lib/features/scan/scan_screen.dart` | ✅ HECHO Flutter (2026-02-26) - Reinit al volver de background |
| ~~Camera preview distortion fix~~ | `mobile/lib/features/scan/scan_screen.dart` | ✅ HECHO Flutter (2026-02-26) - OverflowBox + aspect ratio correcto |
| ~~OCR fuzzy matching (ñ, acentos)~~ | `microservices/search/src/search_service/db/repository.py` | ✅ HECHO (2026-02-27) - Variantes n→ñ, a→á, etc. |
| ~~Label fallback manual OCR~~ | `frontend/src/routes/(app)/scan/+page.svelte` | ✅ Ya implementado |
| ~~Botón "Escanear otra" post-add~~ | No aplica | Con batch mode no es necesario |
| NATS consumer wired en Vector CLI | `microservices/vector/src/vector_service/main.py` | Consumer implementado pero sin CLI handler; auto-indexing de cartas nuevas |
| ~~BFF `/readiness` real~~ | ~~`microservices/bff/src/bff_service/api/routes/health.py`~~ | ✅ Completado 2026-02-20 |

---

## Funcionalidades listas para la demo

| Feature | Estado |
|---|---|
| Auth (login / register / token refresh) | ✅ |
| Dashboard con stats | ✅ |
| CRUD completo de colección (cantidad, condición, foil) | ✅ |
| Infinite scroll + filtros | ✅ |
| Swipe-to-delete con confirmación | ✅ |
| Locations / Containers CRUD | ✅ |
| Imágenes de cartas en colección | ✅ |
| Búsqueda full-text con filtros (game, rarity, color, CMC) | ✅ |
| Búsqueda semántica con threshold | ✅ |
| OCR + escaneo con cámara | ✅ |
| Exact match por set_code + collector_number | ✅ |
| Matching por nombre de carta | ✅ |
| Batch mode para escaneo múltiple | ✅ |
| Toast / haptics / error handling / skeletons | ✅ |
| ngrok configurado para demo remota | ✅ |
| 112k MTG cards + 921 Lairen cards en DB | ✅ |
| Flujo E2E Ingest → Catalog → Library verificado | ✅ |
| **BFF health checks reales** | ✅ |
| **Tests 1323/1323 (100%)** | ✅ |
| **NATS aislado para tests de integración** | ✅ |

---

## Resumen de prioridades

| Prioridad | Item | Estado |
|---|---|---|
| ~~🔴 Crítico~~ | Threshold en búsqueda semántica | ✅ HECHO (2026-02-26) |
| ~~🟡 Importante~~ | Fuzzy match Lairen set codes | ✅ HECHO (2026-02-26) |
| ~~🟡 Flutter polish~~ | Batch mode + feedback + camera fixes | ✅ HECHO (2026-02-26) |
| ~~🟡 OCR~~ | Fuzzy matching para ñ y acentos | ✅ HECHO (2026-02-27) |
| 🟠 Config | Servicios + ngrok antes de demo | 5 min antes |
| 🟢 Post-demo | NATS consumer vector CLI | indefinido |

**Estado demo:** ✅ LISTA para el 4 de marzo
