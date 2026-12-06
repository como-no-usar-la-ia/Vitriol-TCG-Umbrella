export const meta = {
  name: 'swarm-review',
  description: 'Review masivo read-only: un swarm-reviewer por repo + verificación adversarial de findings',
  whenToUse: 'Auditoría paralela del umbrella sin tocar git: gates de cada manifest + findings verificados',
  phases: [
    { title: 'Review', detail: 'un swarm-reviewer por repo (gates del manifest + dimensiones)' },
    { title: 'Verify', detail: 'refutadores adversariales de findings severity >= media' },
  ],
}

// args: { repos: [{path, card}], intensity: 'quick'|'full' }
const repos = (args && args.repos) || []
const intensity = (args && args.intensity) || 'quick'

const FINDINGS_SCHEMA = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          severity: { type: 'string', enum: ['alta', 'media', 'baja'] },
          dimension: { type: 'string' },
          path_line: { type: 'string' },
          claim: { type: 'string' },
        },
        required: ['severity', 'path_line', 'claim'],
      },
    },
    gates: { type: 'string' },
  },
  required: ['findings'],
}

const VERDICT_SCHEMA = {
  type: 'object',
  properties: {
    real: { type: 'boolean' },
    reason: { type: 'string' },
  },
  required: ['real', 'reason'],
}

const reviewPrompt = (repo) =>
  `Review read-only del repo ${repo.path} del umbrella Vitriol TCG.\n` +
  `intensity: ${intensity}\n` +
  `Card del registry (commands ya extraídos de su manifest):\n${JSON.stringify(repo.card, null, 2)}\n\n` +
  `Seguí TU procedimiento de swarm-reviewer. Tu texto final es data para el orquestador.`

const refutePrompt = (repoPath, finding) =>
  `Intentá REFUTAR este finding sobre el repo ${repoPath} del umbrella Vitriol TCG:\n` +
  `${JSON.stringify(finding, null, 2)}\n\n` +
  `Seguí TU procedimiento de swarm-refuter (solo lectura; default refutado sin evidencia).`

phase('Review')
log(`Review ${intensity} de ${repos.length} repos (read-only)`)

const results = await pipeline(
  repos,
  async (repo) => {
    const review = await agent(reviewPrompt(repo), {
      agentType: 'swarm-reviewer',
      schema: FINDINGS_SCHEMA,
      phase: 'Review',
      label: `review:${repo.path}`,
    })
    if (!review) return { repo: repo.path, error: 'reviewer sin resultado', confirmed: [], low: [] }
    const findings = review.findings || []
    const serious = findings.filter((f) => f.severity !== 'baja')
    const low = findings.filter((f) => f.severity === 'baja')
    if (!serious.length) {
      log(`${repo.path}: sin findings >= media`)
      return { repo: repo.path, gates: review.gates, confirmed: [], low }
    }
    const verdicts = await parallel(
      serious.map((f) => () =>
        agent(refutePrompt(repo.path, f), {
          agentType: 'swarm-refuter',
          schema: VERDICT_SCHEMA,
          phase: 'Verify',
          label: `verify:${repo.path}`,
        })
      )
    )
    const confirmed = serious
      .map((f, i) => ({ ...f, reason: verdicts[i] ? verdicts[i].reason : 'sin veredicto' }))
      .filter((f, i) => verdicts[i] && verdicts[i].real)
    log(`${repo.path}: ${confirmed.length}/${serious.length} findings confirmados`)
    return { repo: repo.path, gates: review.gates, confirmed, low }
  }
)

return results.filter(Boolean)
