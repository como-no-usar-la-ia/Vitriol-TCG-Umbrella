# Glosario del dominio — Vitriol TCG (umbrella)

# Capa OPERATIVA: términos canónicos que el agente debe usar sin ambigüedad.
# Se mintea durante grill-me (una fila por término que el usuario disambigua).
# Mantener <2KB para que el hook lo inyecte per-prompt (más grande = pull).

- **umbrella**: la raíz `/ProyectoMagicTCG` (NO es repo git); paraguas de 19 repos.
- **kit**: skills+hooks compartidos de `.claude/` de la raíz; deploy con `sync-agential-kit.py`.
- **swarm**: enjambre multi-repo (`/swarm`, `/swarm-review`, `/swarm-status`); workers en rama `swarm/<slug>`.
- **registry**: `infra/config/agential/registry.yaml` — cards de routing generadas desde los manifest.
- **BFF**: `microservices/bff`, API Gateway (puerto 8000); única puerta síncrona de frontends.
- **evento/contrato**: subjects `evt.*.v1`/`cmd.*.v1` por NATS JetStream; el PRODUCTOR de schemas es `packages/events` (regla K0.2).
- **package**: repo de `packages/` consumido vía path editable (dev) o vendorizado (CI).
- **manifest**: `.claude/manifest.yaml` per-repo — mapa verificado path:line (K0.1). El de la raíz está DEPRECADO.
- **vit-<n>**: issue del board GitLab; las ramas de trabajo llevan ese prefijo.
