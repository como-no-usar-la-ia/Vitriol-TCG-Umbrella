---
description: Review masivo read-only de repos del umbrella (gates + findings verificados)
argument-hint: [quick|full] [repo...]
---

Intensidad y alcance: `$ARGUMENTS` (sin argumentos → `quick` sobre todos los
repos eligible; si se nombran repos, solo esos; la primer palabra puede ser
`quick` o `full`).

Procedimiento:

1. Leé `.claude/swarm/registry.yaml` y armá la lista de repos a revisar con su
   card completa (`{path, card}` por repo).
2. Corré el workflow `swarm-review` con `args: {repos: [...], intensity}`.
3. Reporte final:
   - Por repo: qué gates corrieron con resultado real (counts de tests), y los
     findings CONFIRMADOS (severity, path:line, claim, reason del verificador).
   - Findings baja: lista compacta sin desarrollo.
   - Cerrá con "Top 3": los hallazgos confirmados más importantes de toda la
     corrida, listos para convertirse en tareas `/swarm`.

Regla de oro: no modifiques nada — ni git ni archivos. Si un gate está
`blocked_env` (infra caída), reportalo tal cual.
