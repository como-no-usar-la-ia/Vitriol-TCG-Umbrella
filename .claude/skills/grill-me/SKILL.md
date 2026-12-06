---
name: grill-me
description: Interview the user relentlessly about a plan or design until reaching shared understanding, resolving each branch of the decision tree. Use when user wants to stress-test a plan, get grilled on their design, or mentions "grill me". Minta términos de dominio en .claude/glossary.md durante la entrevista.
---

# grill-me — Entrevista de diseño hasta entendimiento compartido

Entrevistame sin piedad sobre este plan/diseño hasta llegar a entendimiento
compartido. Recorré cada rama del árbol de decisiones, resolviendo las
dependencias de a una. Por cada pregunta, dar TU respuesta recomendada.

## Reglas

- Una pregunta por vez.
- Si una pregunta se puede responder explorando el codebase, explorá en vez
  de preguntar (subagente si son >3 archivos o patrones — mismo criterio
  de delegación que scope-guard).
- Antes de la primera pregunta: leer manifest.yaml, architecture.md y
  `.claude/glossary.md` si existe — las preguntas no deben re-preguntar lo
  que el dominio ya definió.

## Minteo del glosario (memoria de dominio)

Cada respuesta del usuario que introduzca o disambigüe un término de dominio
→ agregar la entrada a `.claude/glossary.md` EN EL MOMENTO:
`término | definición 1 línea | sinónimos descartados | ref`.
El glosario se minta durante el grilling — no se escribe de antemano ni de
memoria al final. Si el término ya existe con otra definición → actualizarla
y anotar el drift (código/DB/frontend diciendo cosas distintas).

## Al cerrar el grilling

- Términos nuevos reutilizables fuera de esta tarea → proponer espejo en la
  wiki/bóveda compartida del equipo (si existe — ver CLAUDE.md del proyecto).
- Decisión difícil de revertir → proponer ADR en `.claude/decisions/`.
- Resumen final: decisiones resueltas + términos minteados.
