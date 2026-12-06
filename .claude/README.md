# Kit agencial del umbrella — README (K6, VIT-36 · actualizado a v5 2026-11-24)

Estado: per-repo desde 2026-09-29 (decisión D9 de `docs/PAPERCLIP_SETUP.md`).
Qué vive AQUÍ (raíz `.claude/`, compartido por symlink desde cada repo):
`hooks/` y `skills/`. Además: la capa de orquestación multi-repo del swarm
(`agents/`, `workflows/`, `commands/`, `swarm/`, desde 2026-11-23) y los
artefactos v5 (`markers/`, `checks.yaml`, `glossary.md`, `task-briefs/`,
`decisions/`, `review-log.md`, desde 2026-11-24).

## Fusión v5 (2026-11-24)

El kit se actualizó con las versiones evaluadas en el benchmark
(`agential-benchmark`, it1-it5): 7 hooks / 6 eventos. Adiciones:

- **commit-gate** (PreToolUse Bash): no se commitea sin suite citada
  (`markers/agential-<SID>-suite-ok`); escribe `review-log.md` (frame de
  sampling).
- **sandbox-guard** (subproceso de commit-gate): escritura DB, `psql -f`,
  pipes `| psql`, `rm -rf` por TARGET fuera del umbrella, publish, force-push.
- **deps-gate** (en pre-write): manifests de dependencias requieren marcador
  de aprobación explícita.
- **Trinquete** (`checks.yaml`): checks retro-driven — cada entrada nació de
  un error verificado (skills/retro).
- **Anti-compactación**: inyección per-prompt (manifest+architecture+glossary
  del repo resuelto por cwd-walk) + `task-briefs/<SID>.md` re-inyectado +
  PreCompact con instrucciones para el resumidor.
- **Autoverificación** (session-start): "[KIT DEGRADADO]" si algún hook
  cableado no es ejecutable.
- **Marcadores** en `.claude/markers/` del árbol del proyecto (no /tmp —
  hallazgo it4) y POR SESIÓN.
- Resolución multi-repo propia: pre-write/post-write resuelven el repo por
  **FILE_PATH-walk** (el marcador vive en el repo del archivo escrito — cierra
  el gap del flag compartido del swarm); commit-gate/reset/pre-compact por
  cwd-walk; sandbox-guard sobre la raíz del umbrella.

Skills: 11 (+retro, spec-review, security-check; actualizadas scope-guard,
pre-validate, test-sample, manifest-sync, discover-project, grill-me).

## Regla base (K0.1): el mapa es per-repo

Cada repo git del umbrella lleva SU `.claude/manifest.yaml` y SU
`.claude/architecture.md`. NO hay manifest raíz: el manifest+architecture
del umbrella están DEPRECADOS desde K6 (respaldo en `.claude/deprecated/`,
solo lectura histórica; no lo cites como referencia vigente). La raíz NO
es fuente de contratos ni de estructura.

- Hooks (`reset-scope-guard` en cada UserPromptSubmit): resuelven el repo
  de la sesión por cwd-walk (primer ancestro con `.claude/` o `.git/`
  desde el `cwd` del stdin) e inyectan el manifest+architecture DE ESE
  repo. Un directorio que no resuelve a ningún repo cae al umbrella SIN
  inyección de mapa (solo el recordatorio del scope-guard): post-K6 el
  umbrella no tiene manifest, así que ese fallback queda sin mapa por
  diseño, no por error.
- Manifest/architecture de un repo: edición directa de su dueño (regla
  manifest-sync vigente). El deploy (`infra/scripts/sync-agential-kit.py`)
  NUNCA los pisa: solo scaffoldea placeholders si faltan.

## Contratos (K0.2)

Los contracts viven en el manifest del repo PRODUCTOR: `packages/events`
declara los eventos que produce; cada consumer los referencia en su
sección `references`. La raíz no indexa nada. Un evento consumido sin
schema en el productor es un bug del productor.

## Flujos

- **Generación**: skill `discover-project` (semántica per-repo; guard
  contra el manifest ajeno, contracts solo propios). En un repo ya
  cubierto por K3a el manifest existe: la regla es EDITAR, no regenerar.
  Generación en frío PROHIBIDA (pierde mock_policy, boundaries, test
  counts; ver D9).
- **Deploy del kit**: `infra/scripts/sync-agential-kit.py` — materializa
  settings.json por repo + symlink de skills; scaffoldea
  manifest/architecture si faltan (placeholders con seed). No toca el
  `.claude/` de la raíz: el manifest raíz no resucita en un re-deploy.
- **Onboarding de un repo nuevo al kit**: correr el deploy, completar el
  placeholder con seeding del conocimiento humano (ver D9), verificar
  contra código. El seeding de los 19 repos existentes ya está hecho
  (K3a, VIT-26..29).

## Swarm (orquestación multi-repo, 2026-11-23)

Enjambre de agentes nativo de Claude Code para ejecutar tareas en los repos
del umbrella desde la sesión raíz. Tres capas:

1. **Comandos** (`commands/swarm*.md`): `/swarm <tarea>` (orquestador en el
   main loop: registry → precheck git → dispatch con dry_run → aprobación →
   execute → reporte), `/swarm-review [quick|full]` (read-only),
   `/swarm-status` (monitoreo).
2. **Workflows** (`workflows/swarm-*.js`): `swarm-dispatch` (Route → Execute →
   Verify → Repair; pipeline paralelo ENTRE repos, serializado DENTRO de cada
   repo; fan-out automático de contratos K0.2 vía `references`), `swarm-review`,
   `swarm-status`.
3. **Subagentes** (`agents/swarm-*.md`): `swarm-router` (tarea → repo(s) por
   evidencia del registry), `swarm-worker` (rama `swarm/<slug>` desde la rama
   default + kit completo + commits locales), `swarm-verifier` (adversarial:
   re-ejecuta gates y revisa el diff), `swarm-reviewer` (read-only).

Innegociables del swarm: JAMÁS push/merge/master, commit local únicamente;
repo con tracked dirty → `blocked_dirty` sin auto-stash; gates con infra caída
→ `blocked_env` documentado, nunca simulado; jamás imprimir URLs de remotes.

**Registry** (`swarm/registry.yaml` → symlink a
`infra/config/agential/registry.yaml`, versionado en el repo infra): cards
consolidadas desde los manifest per-repo. Se regenera con
`python3 infra/scripts/sync-agential-kit.py` (idempotente).

## Territorio

- `hooks/` + `skills/` de la raíz: compartidos, fuente única (D8).
  Cambios al kit mismo: issue propio, no edición en pass-by.
- `agents/swarm-*`, `workflows/`, `commands/`, `swarm/` de la raíz: capa de
  orquestación del swarm (misma regla que el kit: cambios con issue propio).
- `.claude/deprecated/`: solo lectura histórica.
- `agents/`, `mcp/`: territorio residual del CEO (VIT-29), sin manifest
  propio.

## Referencias

- Decisión completa: `docs/PAPERCLIP_SETUP.md`, decisión D9.
- Cadena de ejecución: issues VIT-24..VIT-36 (Ola 3 / K1..K6).
- Auditoría post-migración: VIT-35 (19/19 OK; D1-D6 de VIT-7 resueltas
  o documentadas).
- Smoke del kit per-repo: VIT-34 (inyección, bloqueo, touch+write,
  aislamiento de flags).
