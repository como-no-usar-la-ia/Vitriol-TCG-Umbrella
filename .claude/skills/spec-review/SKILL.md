---
name: spec-review
description: "Revisión adversarial post-implementación: ¿se construyó lo pedido? Usar al cerrar todos los chunks, ENTRE integration-gate y el commit. Compara el diff real contra el brief/plan/pedido original: over-scope, under-scope y criterios de aceptación. Eje 'spec' del code review (el eje 'standards' lo cubren pre-validate y /code-review)."
---

# spec-review — ¿Se construyó lo pedido?

La pregunta que nadie hace: el código puede estar impecable y ser **otra cosa**
que la pedida. Corre después de integration-gate, ANTES del commit
(commit-gate exige suite; esto exige fidelidad al pedido).

## Pasos

1. **Recuperar la spec** (en este orden): brief de la sesión
   (`.claude/task-briefs/<session-id>.md`) → plan comunicado por scope-guard →
   último mensaje del usuario que pidió la tarea.
2. **Diff real**: `git diff` + commits de la sesión en los módulos/repos
   tocados (según el manifest).
3. **Veredicto por criterio de la spec**:
   - ✅ cumplido — con evidencia del diff (archivo/línea)
   - ➕ OVER-SCOPE — construido pero NO pedido. Cada ➕ es candidato a revertir
     o a justificar explícitamente ante el usuario.
   - ➖ UNDER-SCOPE — pedido pero no construido. Declararlo; NO completarlo en
     silencio (el usuario decide si cierra así).
4. **Criterios implícitos**: el diff no viola reglas críticas del CLAUDE.md
   (DB, dependencias, warnings) ni boundaries del manifest.
5. **Salida**: tabla criterio → veredicto + listas over/under. Si hay ➖
   material → frenar el commit hasta resolver con el usuario.

## Anti-patrón de esta skill

Auto-evaluarse generoso. El over-scope típico de agente: refactors de
oportunidad, helpers "útiles" no pedidos, cambios de formato. Si el diff toca
líneas que la spec no justifica → ➕ y punto.
