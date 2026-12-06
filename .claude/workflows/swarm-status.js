export const meta = {
  name: 'swarm-status',
  description: 'Estado git de los repos del umbrella (read-only): branch, dirty, ahead, anomalías',
  whenToUse: 'Monitoreo del enjambre: qué repo está sucio, con commits sin push o en branch huérfana',
  phases: [{ title: 'Status', detail: 'un agente read-only por repo' }],
}

// args: { repos: ['microservices/bff', ...], root: '/ruta/umbrella' }
const repos = (args && args.repos) || []
const root = (args && args.root) || '/home/desarrollador/workspace/desarrollosPersonales/ProyectoMagicTCG'

const REPO_STATUS_SCHEMA = {
  type: 'object',
  properties: {
    path: { type: 'string' },
    branch: { type: 'string' },
    dirty: { type: 'boolean' },
    dirty_files: { type: 'array', items: { type: 'string' } },
    ahead: { type: 'string' },
    last_commit: { type: 'string' },
    anomaly: { type: 'string' },
  },
  required: ['path', 'branch', 'dirty'],
}

const INNEGOCIABLES =
  `Innegociables: SOLO git de lectura (status/log/rev-list/branch). JAMÁS push, pull, merge, ` +
  `rebase, stash, reset, checkout, fetch. JAMÁS leas .git/config ni corras git config --get/-l, ` +
  `git ls-remote o git remote -v (las URLs llevan tokens embebidos): "sin remotos" solo se infiere ` +
  `de los mensajes de error de rev-list, sin inspeccionar remotes.\n\n`

phase('Status')
log(`Inspeccionando ${repos.length} repos (read-only, un agente por repo)`)

const results = await pipeline(
  repos,
  (repo) =>
    agent(
      `Sos el monitor del umbrella Vitriol TCG. Inspeccioná UN repo: ${repo} (raíz ${root}).\n\n` +
        INNEGOCIABLES +
        `Ejecutá (todas de lectura):\n` +
        `- git -C ${repo} status --porcelain=v1 --branch\n` +
        `- git -C ${repo} log -1 --format='%h %ad %s' --date=__REDACTADO_INTERNAL_API_SECRET__\n` +
        `- git -C ${repo} rev-list --count @{u}..HEAD 2>/dev/null || echo sin-upstream\n\n` +
        `Criterios:\n` +
        `- dirty=true SOLO si hay líneas tracked (que no empiezan con ??). Las ?? de .claude/ ` +
        `son el kit (by design): van en dirty_files pero NO marcan dirty.\n` +
        `- ahead: count de commits sin push, o 'sin-upstream' si no hay tracking.\n` +
        `- anomaly (si aplica): upstream borrado ([gone]), ahead>0, o branch de issue vieja vit-*.\n` +
        `Devolvé UNA entrada con path: '${repo}'.`,
      { phase: 'Status', schema: REPO_STATUS_SCHEMA, effort: 'low', label: `status:${repo}` }
    ),
  (status, repo) => (status ? { ...status, path: repo } : { path: repo, error: 'sin resultado' })
)

return { repos: results.filter(Boolean) }
