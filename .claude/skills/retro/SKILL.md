---
name: retro
description: "Trinquete de prevención al cerrar una tarea con hallazgos. Usar al cerrar cualquier tarea donde hubo errores corregidos, gates fallidos o hallazgos de code review. Por cada hallazgo decide cómo prevenirlo determinísticamente la próxima vez (check > regla > anti-patrón) y agrega la prevención al trinquete. La meta: nunca repetir un error ya cometido."
---

# retro — Trinquete Determinista al Cierre

Al cerrar una tarea con hallazgos (mismo momento que manifest-sync). La meta
del trinquete: **cada error cometido queda previsto mecánicamente para la
próxima** — el agente no necesita "acordarse".

## Fuentes de hallazgos

1. Correcciones hechas en la sesión (bugs que el propio agente introdujo y arregló)
2. Gates fallidos: bloqueos de pre-write / commit-gate / sandbox-guard, ❌ de pre-validate o test-sample
3. Hallazgos del /code-review de la sesión (si corrió)

## Escalera de prevención (por cada hallazgo, de arriba hacia abajo)

1. **Check determinista** → entrada en `.claude/checks.yaml` (formato ahí).
   Aplica si el error es detectable por patrón grep sobre el código escrito.
   Lo enforcement pre-write.sh (bloquea el Write/Edit) y pre-validate.
2. **Regla en el hook** → endurecer pre-write.sh / commit-gate.sh /
   sandbox-guard.sh. Aplica si es grave, repetido y estructural (no expresable
   como patrón de texto: p.ej. un gate que falta, no un string prohibido).
3. **Anti-patrón en architecture.md** → ÚLTIMO recurso (prosa = confiar en la
   memoria del agente, justo lo que el trinquete evita). Si un hallazgo cae acá,
   DECLARAR explícitamente en el cierre: "no se pudo automatizar: <por qué>".

## Reglas

- Entradas nuevas SOLO por error verificado en carne propia — jamás
  especulativas ("por si acaso"): cada check cuesta en cada prompt/validación.
- Remover una entrada: solo con confirmación del usuario (falso positivo demostrado).
- Cerrar reportando las prevenciones agregadas (o explícitamente: "cero hallazgos nuevos").
- Hallazgo reutilizable fuera del proyecto → además wiki/bóveda del equipo
  (si el proyecto define una — ver CLAUDE.md).
