# Guía de Mantenimiento de Documentación

> Cómo mantener actualizada la documentación del proyecto MTCG

**Última actualización:** 2026-04-10

---

## Propósito

Esta guía explica **qué documentación actualizar** y **cuándo hacerlo** cuando se completen los microservicios pendientes o se agreguen nuevas funciones al frontend.

---

## Estado Actual del Proyecto

**Última actualización:** 2026-04-10

### Microservicios Backend

| Servicio | Estado | Puerto | Tests (aprox.) |
|----------|--------|--------|-------|
| **Auth** | ✅ Completo | 8008 | ~80+ |
| **BFF** | ✅ Completo | 8000 | ~995 |
| **Catalog** | ✅ Completo | 8001 | 162 |
| **Library** | ✅ Completo | 8002 | ~184 |
| **Ingest** | ✅ Completo | 8003 | ~74 |
| **Search** | ✅ Completo | 8004 | ~115 |
| **OCR** | ✅ Completo | 8005 | ~132 |
| **Vector** | ✅ Completo | 8006 | 172 |
| **Rules** | ✅ Completo | 8007 | ~210 |

> **Nota:** Los conteos de tests son aproximados y cambian frecuentemente. Para conteos exactos, correr `pytest --co -q` en cada servicio.

**Total Backend:** ~2100+ tests

### App Móvil Flutter

| Fase | Descripción | Estado |
|------|-------------|--------|
| Fase 0 | Setup + Arquitectura | ✅ Completo |
| Fase 1 | Auth + CRUD Colección | ✅ Completo |
| Fase 2 | Escaneo OCR | ✅ Completo |
| Fase 3 | Locations, Decks, Search | ✅ Completo |
| Fase 4 | HarmonyOS | ⏳ Pendiente |
| Fase 5 | Publicación en stores | ⏳ Pendiente |

---

## Checklist por Servicio Nuevo

### Cuando completes Vector Service

#### 1. Actualizar `CLAUDE.md`
```markdown
## Services

### Vector Service (`microservices/vector/`)
- Genera embeddings para cartas del catálogo (BGE-M3 / GLM)
- Búsqueda semántica con pgvector (dim=1024)
- **XX/XX tests passing**
- Puerto: 8006
```

#### 2. Actualizar `06_Etapas_Desarrollo.md`
```markdown
## Etapa 2 - Vectorización y búsqueda semántica ✅ COMPLETADO

**Estado:** ✅ COMPLETADO (2026-XX-XX)
- Vector Indexer implementado
- Búsqueda semántica funcional
- pgvector optimizado
```

#### 3. Actualizar `docs/PITCH_ARCHITECTURE.md`
- Cambiar estado del servicio de "TODO" a "✅"
- Agregar diagrama de flujo si aplica
- Actualizar métricas de código

#### 4. Actualizar `docs/PITCH_SCALABILITY.md`
- Agregar sección de escalabilidad del servicio
- Configuración recomendada de recursos

#### 5. Actualizar `docs/PITCH_COSTS_ESTIMATION.md`
- Agregar costo del servicio en cada escenario
- Incluir costo de API de embeddings si aplica

#### 6. Actualizar `docs/PITCH_EXECUTIVE_SUMMARY.md`
- Cambiar porcentaje de completado
- Mover feature de "Pendiente" a "Operativo"

---

### Cuando completes Deckbuilder (módulo en Library)

#### 1. Actualizar `CLAUDE.md`
```markdown
### Deckbuilder (módulo en Library: `microservices/library/src/library_service/deckbuilder/`)
- Construcción de mazos con validación de formatos
- Análisis de mana curve, sugerencias
- Export a texto formato Moxfield/Archidekt
- **XX/XX tests passing**
```

#### 2. Actualizar `06_Etapas_Desarrollo.md`
```markdown
## Etapa 3 - Deckbuilder v1 ✅ COMPLETADO

**Estado:** ✅ COMPLETADO (2026-XX-XX)
- Deckbuilder implementado
- Sugerencias de IA funcionales
- Export de mazos
```

#### 3-6. Igual que Vector Indexer

---

## Checklist por Feature de Frontend

### Cuando completes Fase 6 (Escaneo)

#### 1. Actualizar `CLAUDE.md`
```markdown
**Fase 6 - Escaneo ✅ COMPLETADO (2026-XX-XX):**
- ✅ UI de escaneo completa
- ✅ Captura desde cámara funciona
- ✅ OCR con RapidOCR backend
- ✅ Búsqueda de cartas y QuickAddForm
- ✅ E2E testing en dispositivo
```

#### 2. Actualizar `docs/PLAN_FRONTEND_MOBILE.md`
- Marcar Fase 6 como completada
- Agregar fecha de finalización
- Documentar cualquier cambio de diseño

#### 3. Actualizar `docs/pitches/PITCH_EXECUTIVE_SUMMARY.md`
- Mover "Escaneo de cartas" a "Operativo"
- Actualizar porcentaje de frontend

> **Nota:** La Fase 6 de frontend web fue completada. La app Flutter también tiene escaneo implementado (Fases 0-3 completadas).

---

### Cuando agregues Multi-TCG (Pokémon, Yu-Gi-Oh!)

#### 1. Crear nuevo documento
```
docs/MULTI_TCG_INTEGRATION.md
```

Contenido:
- Lista de juegos soportados
- Adaptadores por juego
- Fuentes de datos
- Diferencias de schema

#### 2. Actualizar `CLAUDE.md`
```markdown
### Catalog Service
- **Multi-TCG support:** MTG (112k cards), Pokémon (XXX), Yu-Gi-Oh! (XXX)
```

#### 3. Actualizar `docs/pitches/PITCH_EXECUTIVE_SUMMARY.md`
- Agregar juegos a la tabla de diferenciadores
- Actualizar métricas de catálogo

---

## Archivos a Mantener Actualizados

### Alta Prioridad (Actualizar SIEMPRE)

| Archivo | Cuándo actualizar |
|---------|-------------------|
| `CLAUDE.md` | Cada cambio significativo |
| `docs/pitches/PITCH_EXECUTIVE_SUMMARY.md` | Cada feature completada |
| `docs/pitches/PITCH_ARCHITECTURE.md` | Cada nuevo servicio |
| `06_Etapas_Desarrollo.md` | Cada etapa completada |

### Prioridad Media (Actualizar ocasionalmente)

| Archivo | Cuándo actualizar |
|---------|-------------------|
| `docs/pitches/PITCH_SCALABILITY.md` | Cambios de infraestructura |
| `docs/pitches/PITCH_COSTS_ESTIMATION.md` | Cambios de costos cloud |
| `docs/PLAN_FRONTEND_MOBILE.md` | Cada fase de frontend |
| `README.md` (raíz) | Cambios mayores |

### Baja Prioridad (Referencia histórica)

| Archivo | Notas |
|---------|-------|
| `docs/00_CHANGELOG.md` | Log de cambios |
| `docs/*_FIXES.md` | Documentar problemas resueltos |
| `docs/FASE_*_WIP.md` | Work-in-progress, eliminar al completar |

---

## Plantilla para Nuevo Microservicio

Al completar un nuevo microservicio, crear:

```markdown
# docs/[SERVICE_NAME]_SERVICE.md

## Overview
- Propósito del servicio
- Puerto asignado
- Dependencias

## API Endpoints
| Método | Ruta | Descripción |
|--------|------|-------------|
| GET | /items | Lista items |
| POST | /items | Crea item |

## Events
- Consume: `evt.example.input.v1`
- Produce: `evt.example.output.v1`

## Configuration
| Variable | Default | Descripción |
|----------|---------|-------------|
| PORT | 800X | Puerto HTTP |

## CLI Commands
```bash
[service-name] serve      # Iniciar servidor
[service-name] consumer   # Iniciar consumer NATS
```

## Tests
- Unit: XX/XX passing
- Integration: XX/XX passing
- Coverage: XX%

## Dependencies
- mtcg-common
- mtcg-events
- mtcg-nats-common
```

---

## Plantilla para Nueva Fase de Frontend

Al completar una fase de frontend:

```markdown
# docs/FASE_X_[NOMBRE]_COMPLETADO.md

## Resumen
- Fecha completado: 2026-XX-XX
- Duración: X semanas

## Features Implementadas
- [ ] Feature 1
- [ ] Feature 2

## Componentes Creados
- `ComponentName.svelte` - Descripción

## Páginas Nuevas
- `/ruta` - Descripción

## Dependencias Agregadas
- paquete-nuevo@X.X.X

## Problemas Resueltos
- Issue #X: Descripción

## Lecciones Aprendidas
- Lo que funcionó bien
- Lo que mejoraríamos

## Próximos Pasos
- Fase X+1: Descripción
```

---

## Comandos Útiles

### Actualizar conteo de tests
```bash
# Contar tests por servicio
cd microservices/catalog && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
cd microservices/library && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
cd microservices/ingest && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
cd microservices/search && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
cd microservices/bff && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
cd microservices/ocr && pytest tests/ -v --tb=no -q 2>/dev/null | tail -1
```

### Actualizar conteo de líneas de código
```bash
# Backend
find microservices -name "*.py" -not -path "*/tests/*" -not -path "*/.venv/*" | xargs wc -l

# Frontend
find frontend/src -name "*.svelte" -o -name "*.ts" | xargs wc -l
```

### Actualizar conteo de cartas en catálogo
```bash
psql -U mtcg -d mtcg -c "SELECT game, COUNT(*) FROM catalog_items GROUP BY game;"
```

---

## Checklist Final de Release

Antes de considerar el proyecto "listo para venta":

### Documentación Técnica
- [ ] Todos los servicios documentados
- [ ] API endpoints actualizados
- [ ] Tests counts actualizados
- [ ] Diagramas de arquitectura actuales

### Documentación de Negocio
- [ ] Resumen ejecutivo actualizado
- [ ] Costos cloud verificados
- [ ] Roadmap actualizado
- [ ] Métricas de código correctas

### Documentación de Uso
- [ ] Quick start funciona
- [ ] Credenciales de test válidas
- [ ] Docker compose levanta sin errores

---

## Contacto para Preguntas

Si tienes dudas sobre qué documentar o cómo:

1. Revisar este documento
2. Ver ejemplos en `docs/` de servicios completados
3. Usar las plantillas provistas
4. Priorizar `CLAUDE.md` y `PITCH_*` si hay poco tiempo

---

## Historial de Actualizaciones

| Fecha | Cambio |
|-------|--------|
| 2026-02-13 | Documento creado |
| 2026-02-27 | Actualizado estado del proyecto (8/8 servicios, Flutter Fases 0-3) |

---

## Ver También

- [CLAUDE.md](../CLAUDE.md) - Guía principal del proyecto
- [06_Etapas_Desarrollo.md](../06_Etapas_Desarrollo.md) - Etapas del desarrollo
- [PLAN_FRONTEND_MOBILE.md](./PLAN_FRONTEND_MOBILE.md) - Plan del frontend
