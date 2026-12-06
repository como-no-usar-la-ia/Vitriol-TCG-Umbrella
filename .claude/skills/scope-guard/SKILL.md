---
name: scope-guard
description: "Análisis de impacto obligatorio antes de escribir código. Usar SIEMPRE antes de cualquier tarea de desarrollo: analiza qué módulos se ven afectados, identifica abstracciones reutilizables del architecture.md, revisa tests existentes, y comunica un plan de chunks al usuario. También cuando el agente necesita re-planificar porque el impacto creció."
---

# scope-guard — Análisis de Impacto Pre-Código

## Propósito

Antes de escribir cualquier código, analizar impacto, verificar qué
abstracciones existentes reutilizar, y comunicar el plan.

## Instrucciones

### 0. Clasificar el tipo de tarea

Bug, feature, refactor, migración o docs — el proceso varía por tipo:
bug → repro primero; refactor → tests como invariante (correr ANTES como
baseline); migración → plan de ida y vuelta; docs → sin ciclo de tests.

### 1. Leer contexto

- Leer `.claude/manifest.yaml` (estructura, contratos, boundaries).
- Leer `.claude/architecture.md` (abstracciones reutilizables, anti-patrones).
- Leer `.claude/glossary.md` si existe (términos canónicos del dominio:
  usarlos verbatim en planes y briefs, nunca los sinónimos descartados).
- Si el proyecto tiene docs relevantes al área del cambio, leerlos.

### 2. Analizar impacto

- ¿Qué módulos/archivos se van a tocar?
- ¿Se toca código compartido (`shared_packages_dir`)? → Impacto amplificado.
- ¿Se tocan contratos inter-servicio (`contracts.dependencies`)? → Impacto ALTO.

Niveles:
- **BAJO:** Un solo módulo, no toca shared ni contratos.
- **MEDIO:** Múltiples módulos O shared packages.
- **ALTO:** Contratos o interfaz pública de un servicio.

**Esfuerzo recomendado** (calibración): default MEDIO. ALTO solo para la
verificación del propio trabajo, debugging profundo y research — más esfuerzo
NO mejora la exploración, solo quema tokens.

**Fast-path BAJO:** dentro de un plan YA comunicado, una edición single-module
que no toca shared ni contratos sigue el ciclo reducido (pre-validate →
test-sample) SIN re-planificar ni re-comunicar.

### 3. Identificar abstracciones reutilizables

Revisar `architecture.md` y buscar:
- ¿Ya existe un patrón base para lo que voy a crear?
- ¿Ya existe una clase/función que hace algo similar?
- ¿Estoy a punto de duplicar algo que ya está en shared packages?

Si no estoy seguro, **buscar en el codebase** antes de crear algo nuevo.
Un `grep -r "class Base" packages/` toma 2 segundos y puede ahorrar
una refactorización.

**Delegar la exploración a un subagente** cuando haya que barrer más de ~3
archivos o patrones (o grep sobre archivos con encoding legacy, que devuelve
ruido): el subagente explora con SU contexto y vuelve solo con conclusiones
(abstracción reutilizable, cobertura de tests, paths exactos). El ruido de
exploración no debe llenar la ventana principal — en background si hay
conversación activa con el usuario.

### 3b. Ambigüedades → grill-me

Si el pedido tiene decisiones abiertas que ni manifest ni architecture
responden (alcance, comportamiento esperado, criterios de aceptación), NO
planificar sobre supuestos: derivar a grill-me y resolverlas con el usuario
antes del paso 5.

### 4. Revisar tests existentes y declarar postura TDD

- ¿Hay tests que cubran el área del cambio? → Son la spec. Citarlos en el plan.
- ¿Cobertura parcial? → El chunk que agrega código también agrega los tests faltantes.
- ¿Sin tests? → **El primer chunk escribe tests primero. Sin excepción.**

Por qué importa: el agente produce código mucho más rápido de lo que se puede
verificar manualmente. Sin tests que definan el comportamiento esperado antes de
escribir código, no hay forma de distinguir código correcto de código plausible.
Los tests son el mecanismo de sampling. Saltearlos es under-sampling.

Flujo TDD cuando no hay cobertura:
1. Escribir tests que definan el comportamiento esperado
2. Verificar que los tests FALLAN (sin el código nuevo) — si pasan, los tests están mal
3. Escribir el código
4. Verificar que los tests PASAN

El campo `Tests:` en el plan (paso 5) es obligatorio y debe declarar
explícitamente el estado de cobertura y la estrategia.

### 5. Comunicar el plan

Presentar al usuario antes de escribir código:

```
Impacto: MEDIO
Módulos: [catalog, bff]
Reutilizar: ImportPipeline (catalog/src/pipeline.py), ProxyEndpoint (bff/src/proxy.py)
Tests: catalog ✅ | bff ❌ sin cobertura → TDD: chunk 1 escribe tests primero
Seam de test: la interfaz pública que los tests ejercitan (p.ej. ImportPipeline — no su interior)
Ancho: slice (≥2 capas) en los chunks nuevos

Chunks:
  1. bff/tests/  — Tests del nuevo endpoint (TDD — deben FALLAR sin el código)
  2. catalog/    — Extender ImportPipeline para el nuevo caso
  3. bff/        — Nuevo proxy endpoint usando ProxyEndpoint base

Post-feature: make test + make test-integration

Por cada chunk seguir: pre-validate → test-sample → (contract-check si aplica)
Ver .claude/skills/ para detalle de cada paso.
```

El campo `Tests:` es obligatorio en todo plan. Valores posibles:
- `✅ cobertura existente en X` — los tests existentes son la spec
- `⚠️ parcial — se agregan tests en chunk N` — cobertura incompleta
- `❌ sin cobertura → TDD: chunk 1 escribe tests primero` — obligatorio arrancar con tests

El plan debe mencionar explícitamente qué abstracciones se reutilizan.
Si no menciona ninguna, preguntarse por qué. Y preguntarse también:
**¿este cambio deja el codebase MÁS fácil de cambiar y probar, o solo
resuelve el caso actual?**

Campos del template:
- `Seam de test:` el entry point público por donde los tests ejercitan lo
  tocado. Si el plan solo puede testear el interior de una implementación,
  el diseño del módulo está mal.
- `Ancho:` unit o slice. Los agentes escriben tests chiquitos por default;
  declarar el ancho obliga a la decisión consciente (ver test-sample).

### 6. Recordar el flujo post-chunk

Cada chunk sigue este ciclo (ver skills en `.claude/skills/` para detalle):
1. **Escribir código** — reutilizando las abstracciones identificadas
2. **pre-validate** — typecheck + lint + boundaries + cobertura (< 10s)
3. **test-sample** — tests del módulo afectado (3 estados: ✅/❌/⚠️)
4. **contract-check** — solo si toca contratos o interfaces compartidas

Al terminar todos los chunks:
5. **integration-gate** — suite completa, proporcional al impacto
6. **commits** — según reglas del manifest (commit-gate exige suite citada)
7. **manifest-sync** — si la arquitectura cambió, proponer update

### 7. Marcar scope-guard como completado

```bash
touch .claude/markers/agential-$CLAUDE_CODE_SESSION_ID-scope-guard-done
```

(El marcador vive en el árbol del proyecto, no en /tmp: en entornos
sandboxeados un touch vía Bash en /tmp queda invisible al proceso del hook.)

### 8. Escape hatch

Si durante la ejecución el impacto crece más allá del plan:
**PARAR**, re-analizar, comunicar el nuevo plan al usuario.
