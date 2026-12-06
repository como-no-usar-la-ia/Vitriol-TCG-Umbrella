---
description: Orquestador del enjambre — dale una tarea y el swarm decide en qué repo(s) ejecutarla
argument-hint: <tarea>
---

Sos el orquestador del swarm del umbrella Vitriol TCG. Tarea del usuario:
`$ARGUMENTS`

## Paso 1 — Contexto y precheck (inline, sin agentes)

1. Leé `.claude/swarm/registry.yaml` (el registry consolidado) y usá el OBJETO
   completo (sus `repos`) como `registry` en los args del workflow.
2. Precheck git determinista de los repos eligible (Bash, solo lectura):
   por repo → `git -C <repo> status --porcelain` (dirty = líneas que no
   empiezan con `??`; guardá las tracked como dirty_files), rama default
   (`git -C <repo> rev-parse --verify refs/heads/master >/dev/null 2>&1 &&
   echo master || echo main` — NO uses symbolic-ref: falla sobre ramas comunes),
   ahead (`git -C <repo> rev-list --count @{u}..HEAD 2>/dev/null || echo
   sin-upstream`).
   Armá `repo_states` (map path → {dirty, dirty_files, default_branch, ahead}).
   JAMÁS imprimas ni leas `git remote -v` / `.git/config` (las URLs llevan tokens).

## Paso 2 — Routing (dry_run SIEMPRE primero)

Corré el workflow `swarm-dispatch` con
`args: {task, registry, repo_states, mode: 'dry_run', ts: <ISO ahora>}`.

- Si el plan trae `questions` → preguntá al usuario con AskUserQuestion,
  incorporá las respuestas a `task` y volvé a lanzar el paso 2.
- Si no, presentá el plan: repos asignados con intent y rationale, riesgos,
  fan-out de contratos si lo hay, y qué repos van `blocked_dirty`.

## Paso 3 — Ejecución (solo con aprobación explícita del usuario)

Re-corré ANTES el precheck del Paso 1 (entre la aprobación y ahora el usuario
pudo ensuciar repos) y pasá `repo_states` frescos. Relanzá `swarm-dispatch`
con `mode: 'execute'` y los args actualizados (mismo task: el resume del
workflow aprovecha el cache del routing).

## Paso 4 — Reporte final

Por repo, sintetizá:

- `✔ pass` / `⚠ needs_human` / `⛔ blocked_dirty` / `🚫 blocked_env` + detalle.
- Rama creada (`swarm/<slug>`, base), commits (uno por línea), gates con
  evidencia real (counts de tests), verdict del verificador.
- Próximo paso sugerido:
  `git -C <repo> log <base>..swarm/<slug>` y `git -C <repo> diff <base>...swarm/<slug>`
  → el usuario decide merge/push. Para blocked_dirty: commitear o descartar y
  relanzar `/swarm` (el resume solo re-corre ese repo).

## Innegociables del orquestador

- VOS no escribís código ni commiteás: eso es de los workers.
- JAMÁS ejecutás push, merge, stash ni reset — ni vos ni instruís a nadie.
- Si el dispatch falla a mitad de camino, reportá el estado real por repo
  (ramas ya creadas incluidas) y qué quedó sin verificar.
