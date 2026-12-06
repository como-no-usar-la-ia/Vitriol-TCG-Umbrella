export const meta = {
  name: 'swarm-dispatch',
  description: 'Orquestador del enjambre: tarea → routing → workers por repo (rama swarm/*) → verificación adversarial → repair',
  whenToUse: 'El usuario da una tarea y el swarm decide en qué repo(s) ejecutarla con el kit agencial completo',
  phases: [
    { title: 'Route', detail: 'swarm-router decide repo(s) + intent por evidencia del registry' },
    { title: 'Execute', detail: 'un swarm-worker por repo: rama swarm/<slug> + flujo del kit' },
    { title: 'Verify', detail: 'swarm-verifier adversarial re-ejecuta gates y revisa el diff' },
    { title: 'Repair', detail: '__REDACTADO_PASS__ → worker de nuevo en la misma rama (máx 2 rondas)' },
  ],
}

// args: {
//   task: string,
//   registry: { repos: [{path, kind, role, lang, name, port, manifest, remote,
//               commands: {test, lint, typecheck}, produces, references,
//               http_clients_to, swarm: {eligible}}] },
//   repo_states: { '<path>': {dirty: bool, default_branch: string, ahead: string} },
//   mode: 'dry_run' | 'execute',
//   ts: string
// }

const ASSIGNMENTS_SCHEMA = {
  type: 'object',
  properties: {
    assignments: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          repo: { type: 'string' },
          intent: { type: 'string', enum: ['implement', 'investigate', 'maintain', 'docs'] },
          rationale: { type: 'string' },
          touches_contracts: { type: 'boolean' },
          events: { type: 'array', items: { type: 'string' } },
        },
        required: ['repo', 'intent', 'rationale'],
      },
    },
    questions: { type: 'array', items: { type: 'string' } },
    risks: { type: 'array', items: { type: 'string' } },
    slug: { type: 'string' },
  },
  required: ['assignments', 'questions', 'slug'],
}

const WORKER_RESULT_SCHEMA = {
  type: 'object',
  properties: {
    repo: { type: 'string' },
    status: { type: 'string', enum: ['ok', 'blocked_dirty', 'blocked_env', 'failed'] },
    branch: { type: 'string' },
    commits: { type: 'array', items: { type: 'string' } },
    scope_declared: { type: 'string' },
    gates: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          name: { type: 'string' },
          result: { type: 'string' },
          detail: { type: 'string' },
        },
        required: ['name', 'result'],
      },
    },
    test_evidence: { type: 'string' },
    notes: { type: 'string' },
  },
  required: ['repo', 'status'],
}

const VERDICT_SCHEMA = {
  type: 'object',
  properties: {
    verdict: { type: 'string', enum: ['pass', '__REDACTADO_PASS__', 'needs_human', 'blocked_env'] },
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          severity: { type: 'string', enum: ['alta', 'media', 'baja'] },
          path_line: { type: 'string' },
          claim: { type: 'string' },
        },
        required: ['severity', 'path_line', 'claim'],
      },
    },
    test_evidence: { type: 'string' },
    commit_hygiene: { type: 'string' },
  },
  required: ['verdict', 'findings'],
}

const task = args.task
const registry = args.registry
const repoStates = args.repo_states || {}
const mode = args.mode || 'dry_run'
const ts = args.ts || ''

if (!task || !registry || !Array.isArray(registry.repos)) {
  return { error: 'args incompletos: se requieren task y registry.repos', ts }
}

const cardOf = (repoPath) => registry.repos.find((r) => r.path === repoPath)
const isEligible = (card) => card && (!card.swarm || card.swarm.eligible !== false)
const isReadOnly = (item) =>
  item.intents.every((a) => a.intent === 'investigate' || a.intent === 'contract-verify')

// ─── Fase Route ───
phase('Route')
log(`Tarea: "${task}" (modo ${mode})`)

const routerPrompt =
  `Tarea del usuario: "${task}"\n\n` +
  `Cards del registry del umbrella (fuente: manifest per-repo):\n${JSON.stringify(registry.repos, null, 2)}\n\n` +
  `Estado git actual por repo (precheck del orquestador):\n${JSON.stringify(repoStates, null, 2)}\n\n` +
  `Aplicá TUS reglas de swarm-router. El slug debe ser kebab-case corto y global a la tarea.`

const plan = await agent(routerPrompt, {
  agentType: 'swarm-router',
  schema: ASSIGNMENTS_SCHEMA,
  phase: 'Route',
  label: 'router',
})

if (!plan) return { error: 'router sin resultado', task, ts }

// dry_run o ambigüedad: retorno temprano — el orquestador pregunta/aprueba y
// relanza con mode execute (el resume cachea el routing ya hecho).
if (mode === 'dry_run' || plan.questions.length) {
  return { plan, mode, ts, executed: false }
}

// ─── Preparación de items (JS puro: serializa intra-repo, fan-out K0.2) ───
const byRepo = new Map()
const discarded = []
for (const assignment of plan.assignments) {
  const card = cardOf(assignment.repo)
  if (!isEligible(card)) {
    discarded.push(assignment.repo)
    continue
  }
  const existing = byRepo.get(assignment.repo) || { repo: assignment.repo, intents: [] }
  existing.intents.push(assignment)
  byRepo.set(assignment.repo, existing)
}

// Fan-out de contratos: eventos tocados → consumers que los referencian.
// Un consumer ya asignado RECIBE además el intent contract-verify (no se salta).
const touchedEvents = plan.assignments
  .filter((a) => a.touches_contracts)
  .flatMap((a) => a.events || [])
const contractIntent = (repoPath, depends) => ({
  repo: repoPath,
  intent: 'contract-verify',
  rationale: `Referencia ${depends.join(', ')} — verificar compatibilidad (K0.2)`,
  touches_contracts: false,
  events: depends,
})
if (touchedEvents.length) {
  for (const repo of registry.repos) {
    if (!isEligible(repo)) continue
    const depends = (repo.references || []).filter((e) => touchedEvents.includes(e))
    if (!depends.length) continue
    const existing = byRepo.get(repo.path)
    if (existing) {
      existing.intents.push(contractIntent(repo.path, depends))
    } else {
      byRepo.set(repo.path, { repo: repo.path, intents: [contractIntent(repo.path, depends)] })
    }
  }
}

const items = Array.from(byRepo.values())
if (discarded.length) log(`Asignaciones descartadas (inelegibles/desconocidas): ${discarded.join(', ')}`)
log(`${items.length} repo(s): ${items.map((i) => i.repo).join(', ')}`)

const describeIntents = (item) =>
  item.intents.map((a) => `${a.intent} (${a.rationale})`).join(' | ')

const workerPrompt = (item, isRepair, findings) =>
  `Sos swarm-worker en ${item.repo}.\n` +
  `Tarea global: "${task}"\n` +
  `Asignación para ESTE repo: ${describeIntents(item)}\n` +
  `Slug de rama: ${plan.slug}\n` +
  `Card del registry (commands):\n${JSON.stringify(cardOf(item.repo), null, 2)}\n` +
  `repo_state: ${JSON.stringify(repoStates[item.repo] || {})}\n` +
  `Timestamp del orquestador: ${ts}\n` +
  (isReadOnly(item)
    ? `\nMODO READ-ONLY (${item.intents.map((a) => a.intent).join(', ')}): NO creés rama, NO commiteás, NO escribís código. Solo gates de lectura (contract-check + tests sin escribir nada) y diagnóstico. Status ok con los hallazgos en notes.\n`
    : '') +
  (isRepair
    ? `\nPROMPT DE REPARACIÓN: salteá el paso 3 del protocolo de entrada (NO crees rama nueva ni sufijo -2): la rama swarm/${plan.slug} YA existe con trabajo previo — parate en ella con git checkout swarm/${plan.slug} y commiteá ahí SOLO los fixes para estos findings del verifier:\n${JSON.stringify(findings || [], null, 2)}\n`
    : '')

const verifierPrompt = (item, workerResult) =>
  `Sos swarm-verifier en ${item.repo}.\n` +
  `Rama: ${workerResult.branch || 'swarm/' + plan.slug} | Base: ${(repoStates[item.repo] || {}).default_branch || 'master'}\n` +
  `Card del registry (commands):\n${JSON.stringify(cardOf(item.repo), null, 2)}\n` +
  `Asignación original: ${describeIntents(item)}\n` +
  `Scope declarado por el worker: ${workerResult.scope_declared || '(no declarado)'}\n` +
  `Resultado del worker:\n${JSON.stringify(workerResult, null, 2)}\n\n` +
  (isReadOnly(item) ? 'La asignación fue READ-ONLY: verificá solo gates y diagnóstico (no esperes rama ni commits).\n\n' : '') +
  `Aplicá TU procedimiento adversarial completo.`

// ─── Fases Execute → Verify → Repair (pipeline: paralelo ENTRE repos) ───
const results = await pipeline(
  items,
  async (item) => {
    // Estado ausente o sucio: sin agente — el reporte lo escala al usuario
    const state = repoStates[item.repo]
    if (!state) {
      return { repo: item.repo, outcome: 'blocked_needs_precheck', detail: 'Sin repo_state del orquestador (¿repo eligible sin precheck?)' }
    }
    if (state.dirty) {
      return {
        repo: item.repo,
        outcome: 'blocked_dirty',
        detail: `Archivos tracked sin commitear: ${state.dirty_files || '(ver git status)'}`,
      }
    }

    let workerResult = await agent(workerPrompt(item, false, null), {
      agentType: 'swarm-worker',
      schema: WORKER_RESULT_SCHEMA,
      phase: 'Execute',
      label: `worker:${item.repo}`,
    })
    if (!workerResult) return { repo: item.repo, outcome: 'no_worker_result' }

    // Worker bloqueado o fallido: nada que verificar (ni rama esperable)
    if (workerResult.status !== 'ok') {
      return { repo: item.repo, worker: workerResult, verdict: { verdict: 'needs_human', findings: [] }, repairs: 0 }
    }

    let verdict = await agent(verifierPrompt(item, workerResult), {
      agentType: 'swarm-verifier',
      schema: VERDICT_SCHEMA,
      phase: 'Verify',
      effort: 'high',
      label: `verify:${item.repo}`,
    })

    let repairs = 0
    while (verdict && verdict.verdict === '__REDACTADO_PASS__' && repairs < 2) {
      repairs += 1
      const findings = verdict.findings || []
      log(`${item.repo}: repair ronda ${repairs} (${findings.length} findings)`)
      const repairResult = await agent(workerPrompt(item, true, findings), {
        agentType: 'swarm-worker',
        schema: WORKER_RESULT_SCHEMA,
        phase: 'Repair',
        label: `repair:${item.repo}#${repairs}`,
      })
      if (repairResult) workerResult = repairResult
      verdict = await agent(verifierPrompt(item, workerResult), {
        agentType: 'swarm-verifier',
        schema: VERDICT_SCHEMA,
        phase: 'Repair',
        effort: 'high',
        label: `reverify:${item.repo}#${repairs}`,
      })
    }

    return {
      repo: item.repo,
      worker: workerResult,
      verdict: verdict || { verdict: 'needs_human', findings: [] },
      repairs,
    }
  }
)

return { task, slug: plan.slug, mode, ts, executed: true, results: results.filter(Boolean) }
