# PAPERCLIP_SETUP.md — Diseño de orquestación con Paperclip

Estado: **PILOTO OPERATIVO (smoke test completo 2026-09-27)**. Diseño original: 2026-09-26.
La compañía `VitriolTCG` existe en la instancia local (Paperclip 2026.916.1, puerto 3100, modo `local_trusted`). El agente CEO `Sacerdotisa` (hermes_gateway) completó su primer run de punta a punta. Sección 12: topología final verificada.

## 1. Objetivo

Usar Paperclip como capa de orquestación de agentes para el desarrollo de VitriolTCG. Paperclip despacha issues, controla costos y audita ejecuciones.[1][2] Los agentes hacen el trabajo. La revisión sigue en GitLab (merge requests).

## 2. Qué es Paperclip (resumen operativo)

- Servidor Node.js + UI React, open source (MIT), self-hosted.[2]
- Instalación: `npx paperclipai onboard --yes`. Postgres embebido local.[5]
- Los agentes reciben trabajo por heartbeats. Cada heartbeat ejecuta un ciclo: tomar issue, trabajar, reportar.[2][4]
- Control: budgets por agente, pause/resume, audit log, approvals del board.[1][2]

## 3. Decisiones tomadas (2026-09-26)

| # | Decisión | Alternativa descartada |
|---|----------|------------------------|
| D1 | Adaptadores mixtos: Claude Code para Backend y Frontend; **Hermes del contenedor (red host) via `hermes_gateway`** para CEO y DBA | Los 4 en Hermes, o `hermes_local` instalado en la Notebook (innecesario: el contenedor ya corre con red del host) |
| D2 | Piloto primero: CEO + 1 ingeniero (Backend). Org completa recién con datos del piloto | Org completa de entrada (4 agentes sin evidencia de rendimiento) |
| D3 | Revisión de código: merge requests en GitLab. Paperclip no reemplaza el proceso de review | Dejar que el CEO apruebe código |
| D4 | Paperclip corre en la Notebook (host), una sola instancia para todo el proyecto. El runtime Hermes es el contenedor existente (mismo localhost: ambos ven 127.0.0.1:8642) | Instalar Hermes en la Notebook o una instancia por repo |
| D5 | Un project de Paperclip por repo git del grupo `vitriol-tcg`. **Enmendado 2026-09-28 (VIT-5): un solo project `VitriolTCG` con workspace `non_git_path` en la raíz multi-repo `/home/desarrollador/ProyectoMagicTCG`** | Monorepo nuevo |
| D6 | Issues del piloto: checklist JWT de `docs/SOCIAL_TECH_DEBT_REMEDIATION.md` | Issues inventados para la demo |
| D7 | `approvals.mode: off` en el contenedor Hermes (2026-09-27). El adapter hermes_gateway no tiene handler del evento `approval.request` (verificado en dist 2026.916.1: cero menciones; hermes_local usa `--yolo` por diseño) — las notificaciones de approval NUNCA llegarían a Paperclip. Sin humano mirando, todo approval pendiente = run muerto en timeout (2 runs cancelados lo demostraron: run_74f0161e, run_e4360d4f). Decisión: human-in-the-loop en la capa de TAREAS (MRs en GitLab, issues, budgets), autonomía en la capa de COMANDOS dentro de la jaula del contenedor (sin docker.sock, sin secrets del host). `cron_mode: deny` se mantiene (los cron jamás tienen auto-aprobación) | Smart (derivó un comando legítimo a humano y mató el run), manual (muerte garantizada en timeout), allowlist (no cubre comandos imprevisibles), timeout corto (auto-deny sin contexto, rechazado por el user) |
| D8 | Kit agencial del umbrella (`.claude/` raíz) OBLIGATORIO para todo agente Claude Code (2026-09-29, VIT-19). Enforcement técnico, no de buena voluntad: cada repo git lleva `.claude/settings.json` que registra los hooks del kit (bloqueo real de escritura de código sin scope-guard via `pre-write.sh` exit 2) y `.claude/skills` como symlink al kit del umbrella (fuente única). Deploy por `infra/scripts/sync-agential-kit.py` (idempotente). Además, las instrucciones de los 3 agentes claude_local documentan el flujo obligatorio (`/scope-guard` → `/pre-validate` → `/test-sample` → `/integration-gate`) y el fix de paths (`${HOME}/ProyectoMagicTCG` estaba roto desde la mudanza a `/home/desarrollador/workspace/...`) | Duplicar el kit por repo (19 copias que derivan), confiar solo en las instrucciones del bundle (persuasivo, no coercitivo; no bloquea nada), settings de usuario (`~/.claude/settings.json`, global a proyectos ajenos) |
| D9 | **Kit per-repo (2026-09-29, VIT-23/K0+K6): cada repo lleva SU propio manifest.yaml + architecture.md; la raíz del umbrella DEJA de ser fuente de contratos.** Decisiones K0 del board: K0.1 per-repo (cada `.claude/` de repo tiene su manifest+architecture; el symlink de skills nunca los materializó, por diseño: el deploy VIT-19 solo creaba settings.json + skills), K0.2 contracts en el repo PRODUCTOR (packages/events declara los eventos; cada consumer los referencia), K0.3 docs/ y docs/feedback son del board, fuera de territorio agencial. Ejecutado por la cadena K (VIT-24..36): K1 hooks con resolución de root por sesión (cwd-walk al primer ancestro con `.claude/` o `.git/`, fallback umbrella solo si no encuentra), K2 skill discover-project con semántica per-repo (guard contra el manifest ajeno, contracts solo propios), K3a 19 manifests per-repo generados con seeding del raíz + verificación contra código (generación en frío PROHIBIDA), K3b sync-agential-kit.py scaffoldea manifest/architecture faltantes sin pisar existentes, K5-S smoke verde en 2 dueños distintos (inyección per-repo, bloqueo, touch+write, aislamiento de flags), K5-A auditoría 19/19 OK con D1-D6 resueltas o documentadas, K6 borra el manifest+architecture raíz (backup en `.claude/deprecated/`). El kit compartido de la raíz queda reducido a hooks/ + skills/ (README nuevo en `.claude/README.md`). Cambio de residencia del manifest de un repo = edición directa por su dueño, regla manifest-sync vigente | Índice raíz solo-contracts (mantenía 2 fuentes de verdad), 20 copias generadas en frío (perdía mock_policy/boundaries/test counts del manifest raíz original), dejar el manifest raíz como fallback permanente (deriva garantizada: K3a corrigió 6 divergencias del raíz contra el código real) |
| D10 | **Protocolo de diagnóstico para pedidos vagos (2026-09-30, VIT-37): la sección "Diagnóstico de pedidos vagos (triaje síntoma -> causa)" pasa a las INSTRUCTIONS de todos los roles ingenieriles.** Contenido mínimo: síntoma vago => diagnóstico en SOLO LECTURA primero (nada de fix reflexivo); seguir el mapa del propio manifest (backend: `contracts.http_clients` con path:line y `contracts.references` con `producer_repo`; frontend/mobile: §4 de MAPEO_PROYECTO + `api_dir`/`services_dir` como puertas de red; devops: `contracts.provisioning` + `boundaries.cross_repo`; DBA: migraciones + docs de esquema); causa fuera de territorio propio => reportar con evidencia y escalar a la CEO, nunca escribir fuera de scope; causa en repo propio pero distinto del workspace del issue => pedir reasignación del workspace (o issue nuevo), no forzar el fix desde la sesión equivocada (el hook inyecta el manifest del repo de la sesión). Aplicado vía bundle managed (PUT `/api/agents/{id}/instructions-bundle/file`) en Maestro/Ilusionista/Convocador + verificación byte-equality por GET (protocolo VIT-29); DBA (Archivero Mayor, hermes_gateway, instructions INLINE) parcheado via PATCH `/api/agents/{id}` con `adapterConfig.instructions` completo + verificación por re-GET; copia repo `agents/DBA_INSTRUCTIONS.md` sincronizada. Smoke real: VIT-38 (pedido vago "el app no muestra el inventario" al Maestro con workspace bff-repo) — diagnóstico solo-lectura siguiendo el mapa (mobile→BFF→library con path:line en cada salto), cero código escrito, escalado al board | Dejar el criterio implícito en cada agente (pedidos vagos dependen del criterio no-escrito), o soportar multi-repo en un solo issue con manifest combinado (ya propuesto como título en VIT-23, decisión separada del board) |

## 4. Organigrama

### 4.1 Piloto (fase 1)

```
Board (vos)
 └── Sacerdotisa (CEO) — Hermes del contenedor via hermes_gateway (ZAI/GLM)
      ├── Archivero Mayor (DBA) — Hermes via hermes_gateway
      ├── Maestro de los Vínculos (Backend Eng) — Claude Code (claude_local)  [contratado 2026-09-29, VIT-11; § 5.2]
      ├── El Ilusionista (Frontend Designer) — Claude Code (claude_local)  [contratado 2026-09-29, VIT-13; § 5.4]
      └── Convocador de Círculos (DevOps Eng) — Claude Code (claude_local)  [contratado 2026-09-29, VIT-15; § 5.5]
```

### 4.2 Org completa (fase 2, si el piloto rinde)

```
Board (vos)
 └── Sacerdotisa (CEO) — Hermes del contenedor via hermes_gateway (ZAI/GLM)
      ├── DBA — Hermes via hermes_gateway (ZAI/GLM)
      ├── Backend Eng — Claude Code (claude_local)
      └── Frontend Eng — Claude Code (claude_local)
```

## 5. Configuración por agente

### 5.1 CEO / Sacerdotisa (Hermes via hermes_gateway) — CONFIG EN VIVO

Creada 2026-09-27 por API; id `28960ee4-1809-4121-b1c5-9acd5394a01c`, compañía `30ff6602-10df-4874-b12f-15efb6d4aec0`. La key quedó guardada como secret_ref (encriptada por Paperclip).

```json
{
  "name": "Sacerdotisa",
  "role": "ceo",
  "adapterType": "hermes_gateway",
  "adapterConfig": {
    "apiBaseUrl": "http://127.0.0.1:8642",
    "apiKey": "<__REDACTADO_AUTHORIZATION_DE_UMBRELLA__ del .env del contenedor>",
    "sessionKeyStrategy": "issue",
    "timeoutSec": 900
  },
  "budgetMonthlyCents": 2000
}
```

Notas (verificadas en el primer run):
- `heartbeat.enabled: false` (default): cada run se dispara manual con `POST /api/agents/{agentId}/heartbeat/invoke -d '{"wakeReason":"manual"}'`. Activar heartbeat solo si se quiere trabajo autónomo.
- `timeoutSec: 900`: GLM tarda 21-37 s por llamada; el default del adapter (600) puede quedar corto en ciclos largos.
- Sesión persistente por issue via `X-Hermes-Session-Key` (sessionKeyStrategy `issue`).[3]
- Job description del CEO: descomponer goals en issues, asignar, priorizar, reportar al board. NO escribir código. NO aprobar su propia estrategia (board approval).[2]

### 5.2 Backend Eng / Maestro de los Vínculos (Claude Code) — CONFIG EN VIVO

Creado 2026-09-29 por API (VIT-11); id `c36c1fa4-b452-49e0-acfa-5e072f21a730`, role engineer, reportsTo Sacerdotisa. Instrucciones: instructions-bundle gestionado por Paperclip, entry `BACKEND_INSTRUCTIONS.md` (fuente: `agents/BACKEND_INSTRUCTIONS.md` del proyecto). Smoke test VIT-12 verde (run cd1cbbc9).

```json
{
  "name": "Maestro de los Vínculos",
  "role": "engineer",
  "title": "Backend Engineer",
  "adapterType": "claude_local",
  "adapterConfig": {
    "model": "claude-sonnet-4-5",
    "timeoutSec": 900,
    "instructionsBundle": {
      "entryFile": "BACKEND_INSTRUCTIONS.md",
      "instructions": "...agents/BACKEND_INSTRUCTIONS.md..."
    }
  },
  "budgetMonthlyCents": 6000
}
```

Notas (verificadas en el smoke test):
- Engine ACP por default (Node v24.21 del host lo satisface); `claude --version` no es prerrequisito en esta vía.
- `ANTHROPIC_API_KEY` no está en el entorno del host: el ACP usa la sesión subscription de Claude (`~/.claude/.credentials.json`). `test-environment` da PASS sin key.
- Sin `ANTHROPIC_MODEL` explícito el ACP abre con `claude-opus-5` por default del adapter; el PATCH a `claude-sonnet-4-5` aplica a sesiones nuevas.
- El issue debe llevar `projectWorkspaceId` apuntando a un repo git (ver hallazgo 11).

### 5.3 DBA (Hermes, fase 2)

Igual al CEO con estos cambios:
- `toolsets`: `terminal,file` (sin web).
- Job description: migraciones Alembic, índices, auditoría de esquema. Regla crítica del proyecto: generar migraciones sí, ejecutarlas contra la base de datos NO sin permiso explícito (ver `CLAUDE.md` del repo raíz).
- Workspace: repo `infra`.

### 5.4 Frontend Designer / El Ilusionista (Claude Code) — CONFIG EN VIVO

Creado 2026-09-29 por API (VIT-13); id `14011434-47f5-414b-a781-deba0274f637`, role designer, reportsTo Sacerdotisa. Instrucciones: instructions-bundle gestionado por Paperclip, entry `FRONTEND_INSTRUCTIONS.md` (fuente: `agents/FRONTEND_INSTRUCTIONS.md` del proyecto; verificado byte-idéntico vía API). Smoke test VIT-14 verde (run 722e1676): confirmó scope, reglas, flujo MR, y verificó `src/lib/config.ts` + cruce mapa §4 vs código. Workspaces git del project creados: `frontend-repo` (frontend/) y `mobile-repo` (mobile/).

```json
{
  "name": "El Ilusionista",
  "role": "designer",
  "title": "Frontend Designer",
  "icon": "wand",
  "reportsTo": "28960ee4-1809-4121-b1c5-9acd5394a01c",
  "adapterType": "claude_local",
  "adapterConfig": {
    "model": "claude-sonnet-4-5",
    "timeoutSec": 900,
    "instructionsBundle": {
      "entryFile": "FRONTEND_INSTRUCTIONS.md",
      "instructions": "...agents/FRONTEND_INSTRUCTIONS.md..."
    }
  },
  "budgetMonthlyCents": 4000
}
```

Notas (verificadas en el smoke test):
- Misma base técnica que § 5.2 (engine ACP, sesión subscription, sin ANTHROPIC_API_KEY).
- La sesión ACP nueva abrió directo con `claude-sonnet-4-5` (a diferencia del Backend Eng, que corrió su primer smoke con opus-5 por sesión persistente previa).
- Los issues del Ilusionista deben llevar `projectWorkspaceId` git (`frontend-repo` o `mobile-repo` según el repo del cambio); la raíz non-git sigue siendo trampa mortal para claude_local.

### 5.5 DevOps Eng / Convocador de Círculos (Claude Code) — CONFIG EN VIVO

Creado 2026-09-29 por API (VIT-15); id `71e2f160-34e6-49fd-aa22-7c0aecce629a`, role engineer, title DevOps Engineer, reportsTo Sacerdotisa. Instrucciones: instructions-bundle gestionado por Paperclip, entry `DEVOPS_INSTRUCTIONS.md` (fuente: `agents/DEVOPS_INSTRUCTIONS.md` del proyecto; verificado byte-idéntico vía API file route). Workspace git del project creado: `ci-templates-repo` (ci-templates/). Smoke test VIT-16 verde (run fa654c7b succeeded ~2 min; modelo `claude-sonnet-4-5` confirmado en la sesión ACP nueva; claims del reporte verificados contra el repo: branch master, commit 644eedd, Makefile:351).

```json
{
  "name": "Convocador de Círculos",
  "role": "engineer",
  "title": "DevOps Engineer",
  "icon": "terminal",
  "reportsTo": "28960ee4-1809-4121-b1c5-9acd5394a01c",
  "adapterType": "claude_local",
  "adapterConfig": {
    "model": "claude-sonnet-4-5",
    "timeoutSec": 900,
    "instructionsBundle": {
      "entryFile": "DEVOPS_INSTRUCTIONS.md",
      "instructions": "...agents/DEVOPS_INSTRUCTIONS.md..."
    }
  },
  "budgetMonthlyCents": 3000
}
```

Notas (contratación VIT-15):
- HALLAZGO API: en 2026.916.1 el POST de agente con `instructionsBundle.instructions` NO materializa el bundle: devuelve 201 con `instructionsFilePath` apuntando a `AGENTS.md`, pero el archivo contiene SOLO el preámbulo genérico de Paperclip (4230 bytes) sin el texto fuente. El shape que SÍ funciona en create es `instructionsBundle: {entryFile, files: {"NAME.md": "<texto>"}}`. Fix aplicado en vivo: PUT `/api/agents/{id}/instructions-bundle/file` con el fuente + PATCH entryFile + DELETE del `AGENTS.md` espurio.
- Misma base técnica que § 5.2/§ 5.4 (engine ACP, Node v24.21.0, sesión subscription sin ANTHROPIC_API_KEY; `test-environment` todo info/verde).
- Los issues del Convocador deben llevar `projectWorkspaceId` git (`infra-repo` o `ci-templates-repo` según el repo del cambio); la raíz non-git sigue siendo trampa mortal para claude_local.
- El primer run `assignment` murió con "ACP agent reported a terminal access failure" (tercera ocurrencia del patrón VIT-13); el retry `automation` del scheduler lo recuperó solo (run fa654c7b), sin clear-error.

## 6. Heartbeats y budgets

| Agente | Heartbeat | Budget mensual (USD) | Justificación |
|--------|-----------|----------------------|---------------|
| CEO | 30 min | 20 | Despacho y control, poco código |
| Backend Eng | 5 min | 60 | Mayor volumen de tokens |
| DBA | 30 min | 20 | Trabajo esporádico |
| Frontend Eng | 15 min | 40 | Volumen medio |

Reglas:
- Warning al 80 % del budget; hard stop al 100 %.[1]
- Sin sub-agentes paralelos dentro de un mismo ciclo (latencia GLM).[3]

## 7. Proyectos y workspaces

El proyecto tiene 19 repos git, todos con remote en GitLab (192.0.2.23, grupo `vitriol-tcg`). Solo `microservices/social` no tiene remote.

Mapa Paperclip:
- 1 compañía: `VitriolTCG`.
- ~~1 project de Paperclip por repo.~~ **Enmendado 2026-09-28 (VIT-5)**: 1 solo project `VitriolTCG` con workspace primario `non_git_path` en la raíz `/home/desarrollador/ProyectoMagicTCG` (la raíz NO es repo git; es el contenedor de los 19 repos). El mapa de servicios y sistemas vive en `docs/MAPA_PROYECTO.md`. Sub-workspaces por repo se agregan solo si la operación real lo exige.

Consecuencia: las tasks que cruzan repos (ej. cambiar `packages/events` + 3 consumers) se dividen en un issue por repo, con dependencias explícitas (blocker dependencies de Paperclip).[2]

## 8. Plan de ejecución del piloto (runbook)

Verificado contra la API el 2026-09-27: puerto 3100, modo `local_trusted` (sin auth para el board local).[8][9]. Los payloads de agentes, issues y projects siguen los schemas de la API documentada.[10][11][12]

### 8.0 Prerrequisitos (tarea del usuario en la Notebook)

```bash
# Claude Code: verificar autenticación existente
claude auth status --text
# Si devuelve "logged in" (suscripción OAuth o API key), NO hace falta exportar nada:
# el adapter claude_local lanza el CLI como proceso hijo y usa sus credenciales propias.
# Solo si se desea facturación por Console: export ANTHROPIC_API_KEY=... (en ~/.bashrc)

# Hermes ya instalado (vía install.sh oficial); verificar:
hermes --version
```

Credenciales de Claude Code en Linux: `~/.claude/.credentials.json` (tokens OAuth si usás suscripción; no es una API key copiable).

### 8.1 Instalar Paperclip

```bash
npx paperclipai onboard --yes
```

Postgres embebido, local files, sin cuenta.[5] Verificar: `curl http://localhost:3100/api/companies` debe devolver `[]` o la compañía creada.[8][9]

### 8.2 Registrar el adapter Hermes

Opción preferida (sin tocar código del server): usar el soporte de external adapters de Paperclip, con `npm install hermes-paperclip-adapter` dentro del directorio del server.[3][13] Fallback: registro directo en `server/src/adapters/registry.ts` (3 líneas, documentado en el README del adapter).[3]

### 8.3 Crear compañía y project

```bash
curl -X POST http://localhost:3100/api/companies \
  -H "Content-Type: application/json" \
  -d '{"name": "VitriolTCG", "description": "Orquestación del desarrollo de VitriolTCG", "issuePrefix": "MTCG"}'
```

Guardar el `id` de la respuesta. Crear el project con workspace:

```bash
curl -X POST http://localhost:3100/api/companies/{companyId}/projects \
  -H "Content-Type: application/json" \
  -d '{
    "name": "backend",
    "workspace": {"name": "Main", "cwd": "/home/desarrollador/ProyectoMagicTCG/microservices", "isPrimary": true}
  }'
```

Nota: ajustar `cwd` al path real en la Notebook. En esta VM el proyecto está en `/workspace/desarrollosPersonales/ProyectoMagicTCG` (mount del host); en la Notebook es `/home/desarrollador/...` según cómo esté montado.

### 8.4 Crear agentes

CEO (Hermes):

```bash
curl -X POST http://localhost:3100/api/companies/{companyId}/agents \
  -H "Content-Type: application/json" \
  -d '{
    "name": "CEO VitriolTCG",
    "role": "ceo",
    "adapterType": "hermes_local",
    "adapterConfig": {
      "model": "glm-5.3",
      "provider": "zai",
      "persistSession": true,
      "timeoutSec": 900,
      "toolsets": "terminal,file,web"
    },
    "budgetMonthlyCents": 2000
  }'
```

Backend Eng (Claude Code). Crear SOLO después de validar `claude --version` y la API key:

```bash
curl -X POST http://localhost:3100/api/companies/{companyId}/agents \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Backend Eng",
    "role": "engineer",
    "reportsTo": "{ceoAgentId}",
    "adapterType": "claude_local",
    "adapterConfig": {
      "command": "claude",
      "model": "claude-sonnet-4-5"
    },
    "budgetMonthlyCents": 6000
  }'
```

### 8.5 Cargar los 3 issues del piloto (checklist JWT real)

Los issues salen de `docs/SOCIAL_TECH_DEBT_REMEDIATION.md` (checklist sin tachar, verificada). Cada uno asignado al Backend Eng, en el project `backend`:

```bash
# Issue 1: crear el package mtcg-common-security
curl -X POST http://localhost:3100/api/companies/{companyId}/issues \
  -H "Content-Type: application/json" \
  -d '{
    "title": "JWT: crear package mtcg-common-security con JWTService",
    "description": "Seguir docs/SOCIAL_TECH_DEBT_REMEDIATION.md secciones 238-244: crear packages/mtcg-common-security/pyproject.toml (pydantic>=2, pyjwt>=2.8.0, sin depender de mtcg-common), mover JWTService/TokenPayload/TokenPair desacoplando de auth_service.config (constructor recibe config por argumento), exceptions.py con InvalidTokenError/ExpiredTokenError/WrongTokenTypeError, tests de creación/validación/expiración/refresh-as-access. Validar: pytest packages/mtcg-common-security/tests/ -x -q. Commit: feat: paquete mtcg-common-security con JWTService",
    "status": "todo",
    "priority": "high",
    "assigneeAgentId": "{backendEngAgentId}"
  }'
```

```bash
# Issue 2: migrar auth al package
curl -X POST http://localhost:3100/api/companies/{companyId}/issues \
  -H "Content-Type: application/json" \
  -d '{
    "title": "JWT: migrar auth al package",
    "description": "SOCIAL_TECH_DEBT_REMEDIATION.md secciones 247-251: agregar mtcg-common-security a microservices/auth/pyproject.toml (confirmar con board), reemplazar auth_service/security/jwt.py por shim re-exportando de mtcg_common_security, adaptar get_jwt_service() inyectando config, correr suite auth completa (esperado 1031 tests verdes), commit refactor: usar JWTService de mtcg-common-security",
    "status": "todo",
    "priority": "high",
    "assigneeAgentId": "{backendEngAgentId}"
  }'
```

Issue 3 (bff, secciones 254-258): mismo patrón. Agregar `mtcg-common-security` a `microservices/bff/pyproject.toml`, shim de `bff_service/security/jwt.py`, verificar `websocket_compat.py:19` y `routes.py:20` (importan vía shim), suite de bff completa, commit `refactor: usar JWTService de mtcg-common-security` en el repo bff.

### 8.6 Arrancar el piloto

```bash
# Desde el directorio del server de Paperclip (o el servicio si quedó como servicio)
paperclipai run
```

UI en http://localhost:3100. Monitorear runs desde el dashboard; el CEO despierta por heartbeat, toma el goal, delega al Backend Eng.

### 8.7 Criterios de decisión

| Métrica | Expandir | Ajustar | Descartar |
|---------|----------|---------|-----------|
| Issues cerrados (tarde) | ≥ 2 | 1 | 0 |
| Costo total del piloto | < USD 5 | 5-10 | > USD 10 |
| Intervenciones manuales | ≤ 2 | 3-5 | > 5 |
| Tests verdes sin fix manual | sí | no | no |

## 9. Riesgos y mitigaciones

| Riesgo | Mitigación |
|--------|------------|
| Docker corre en el host, no en la VM | Los issues de integración (`make test-integration`) quedan fuera del heartbeat. El agente edita y corre unit tests con el venv local |
| Latencia GLM (21-37 s por llamada) | `timeoutSec: 900`, heartbeats espaciados, sin paralelismo intra-ciclo |
| Adapter Hermes requiere registro manual en `registry.ts` | Documentado en el README del adapter; patch chico al server de Paperclip |
| Doble harness (`.claude/` propio + skills de Paperclip) | **Resuelto 2026-09-29 (VIT-19, D8)**: manda el kit del umbrella, enforcement por hooks en cada repo (`sync-agential-kit.py`). Paperclip aporta issues/bundles; el kit aporta el workflow de código |
| `social` sin remote | `git push` pendiente; no bloquea el piloto |

## 10. Decisiones operativas resueltas

- Q1 (resuelta → D4): Paperclip corre en la Notebook. La VM de Hermes queda fuera del loop de ejecución.
- Q2 (resuelta): el CEO usa `hermes_local` (CLI local en la Notebook). `hermes_gateway` queda como upgrade futuro si se quiere centralizar.
- Q3 (abierta): budgets en USD vía `budgetMonthlyCents` (cents). Los valores de § 6 son heurísticos; ajustar tras el piloto.

## 11. Reglas de governance para los agentes

Estas reglas van en el prompt de cada agente. Son las reglas críticas del proyecto (`CLAUDE.md`), adaptadas:

1. Nunca escribir en la base de datos sin permiso explícito del board.
2. Nunca instalar dependencias nuevas sin aprobación.
3. Warnings de lint y typecheck son errores.
4. Un commit por cambio lógico. Branch por issue. Merge a `master` solo vía merge request.
5. Todo cambio de arquitectura se documenta antes de ejecutarse.

## 12. Topología final verificada (2026-09-27)

> **Actualización de puertos (2026-10-02, VIT-44 issue 0):** Loki pasa a
> publicarse en el **3110** (mapping `"3110:3100"`, puerto de contenedor
> intacto). El **3100 queda reservado en exclusiva para Paperclip**. Los dos
> procesos llegaron a disputarse el 3100 según el orden de arranque (drift
> verificado 2026-10-01 y 2026-10-02); esta separación lo elimina. Docs de
> observabilidad actualizadas en infra/docs/.

```
Notebook (host, 192.0.2.20)
 ├── Paperclip server (puerto 3100, local_trusted, Postgres embebido)
 │     └── Sacerdotisa (CEO, hermes_gateway)
 │            └── POST /v1/runs → http://127.0.0.1:8642 (SSE + polling)
 └── Contenedor Hermes (red del host → mismo localhost)
       └── API server del gateway (api_server platform)
              ├── health: GET /health → {"status":"ok","version":"0.21.5"}
              ├── auth: Bearer __REDACTADO_AUTHORIZATION_DE_UMBRELLA__
              └── modelo: glm-5.3 via ZAI (key del contenedor)
```

Hallazgos del puente (verificados, no supuestos):

1. **Red**: el contenedor corre con red del host, así que Paperclip y el API server comparten `127.0.0.1`. Cero exposición a la LAN.
2. **Key**: la auth usa `__REDACTADO_AUTHORIZATION_DE_UMBRELLA__` de `/opt/data/.env` del contenedor. Con líneas duplicadas, dotenv corona la ÚLTIMA (verificado: la 511 autentica, la 510 no). Ver key vigente: `docker exec hermes sh -c "grep '^__REDACTADO_AUTHORIZATION_DE_UMBRELLA__=' /opt/data/.env | tail -1"`.
3. **Gate de approvals**: el primer run murió por `approval.request` sin respuesta (modo `manual` + run desatendido → timeout 900 s). Fix elegido por el board: `approvals.mode: smart` (auto-aprueba bajo riesgo via sub-LLM; trade-off: aplica a TODO el perfil, incluidas sesiones interactivas). El smoke test posterior completó sin colgado.
4. **Smoke test**: issue de solo lectura ("resumir PAPERCLIP_SETUP.md") → run completado con resumen fiel de D1-D6 y detección espontánea de que el doc quedó desactualizado. Puente verificado de punta a punta.
5. **Costo**: run 1 (cancelado por approval-timeout): ~31k tokens; run 2 (smoke test): completado. Budget: 0 cents registrados (hermes_gateway reporta usage; Paperclip marcó spent 0 en este caso).
6. **Rutas API**: crear lleva companyId (`POST /api/companies/{id}/agents`); modificar NO (`PATCH /api/agents/{agentId}`, `routes/agents.ts:5220`). Wake: `POST /api/agents/{agentId}/heartbeat/invoke` (idem, sin companyId). Comentarios de issue: `GET /api/issues/{issueId}/comments`.
7. **timeoutSec es el reloj de vida del run**: 900 s mató a la Sacerdotisa a mitad de una contratación multi-paso (22 llamadas GLM a 10-50 s cada una, más un execute_code de 208 s cortado por "explicit stop requested"). Subido a 2400 s el 2026-09-28. GLM lenta => agentes de gestión necesitan 2400; ingenieros de tareas cortas toleran 900.
8. **Primer subordinado real**: la Sacerdotisa contrató al DBA (agente `dba`, id 02242053, hermes_gateway) ejecutando su propio issue de contratación: el contenedor ve 127.0.0.1:3100 (red host) así que el CEO ejecuta los curls de la API de Paperclip él mismo. Smoke test del DBA (VIT-4): auditoría de solo lectura completada con hallazgos reales (20 migraciones, no 21; revision ID duplicado en commit d81f0de del repo infra). Issue done con 2 comentarios de reporte.
9. **Issues blocked por runs muertos**: el recovery de Paperclip no reintenta automáticamente acciones de outcome no verificado (anti-doble-ejecución, `execution-recovery-resolution.ts:481`); el issue queda `blocked` con `executionRunId` limpio. Revivir: comentario del board en el issue (resume explícito; `blocked` es estado resumible, `issues.ts:2349`). El botón "Retry agent" de la UI solo existe para el tipo `deliberate_wait_without_target`, no para muertes por timeout.
10. **approvals final**: modo `off` desde 2026-09-27 (decisión D7). El hallazgo 3 queda superado: el adapter jamás muestra approvals; smart derivó un comando legítimo a humano y mató el run igual que manual.
11. **Backend Eng contratado (2026-09-29, VIT-11)**: agente `Maestro de los Vínculos` (claude_local, id c36c1fa4) creado por API con instructions-bundle (fuente `agents/BACKEND_INSTRUCTIONS.md`). Dos hallazgos operativos: (a) el primer run murió con "ACP agent reported a terminal access failure" porque el issue no tenía workspace del project (projectId null) y el ACP abrió en el workspace fallback no-git de Paperclip; fix: crear workspace secundario git (`auth-repo` → `microservices/auth`) y parchear el issue con `projectWorkspaceId`; (b) la sesión ACP persistente abre con el modelo default (`claude-opus-5`) hasta que el PATCH de `model` alcanza sesiones nuevas; configurado `claude-sonnet-4-5` + `timeoutSec: 900`. Smoke test VIT-12: lectura y resumen fiel de instrucciones, run cd1cbbc9 succeeded, agente idle. NOTA: los issues que usen el workspace raíz non-git del project siguen necesitando workspace git asignado (mismo pitfall de claude_local de siempre); `microservices/auth` quedó como workspace por defecto de facto.
12. **Frontend Designer contratado (2026-09-29, VIT-13)**: agente `El Ilusionista` (claude_local, id 14011434) creado por API con instructions-bundle (fuente `agents/FRONTEND_INSTRUCTIONS.md`, byte-idéntico verificado vía API file route), `claude-sonnet-4-5` + `timeoutSec: 900` + budget 4000 cents. Workspaces git creados: `frontend-repo` y `mobile-repo`. Patrón confirmado (segunda ocurrencia, también visto en Maestro run 44ece607): el run `assignment` inicial de un agente claude_local recién creado muere en ~3 s con "terminal access failure" AUNQUE el issue ya tenga `projectWorkspaceId` git correcto; el retry `automation` del scheduler (transient_failure) recupera solo y completa. No requiere clear-error del agente. Contramedida: al asignar el primer issue a un claude_local nuevo, no diagnosticar el primer failure: esperar el retry (~60 s) y recién fallar si el retry también muere. Smoke VIT-14: run 722e1676 succeeded ~2,5 min; reporte con verificación real de config.ts:11, MAPEO §4 y cruce endpoints mapa-vs-código; issue done por el propio agente.
13. **DevOps Eng contratado (2026-09-29, VIT-15)**: agente `Convocador de Círculos` (claude_local, id 71e2f160) creado por API. Hallazgo API nuevo: el POST de agente con `instructionsBundle.instructions` (string) NO materializa el bundle en 2026.916.1 — devuelve 201 "managed" pero el `AGENTS.md` creado contiene solo el preámbulo genérico de Paperclip; el shape válido en create es `instructionsBundle.files` (mapa nombre→contenido, ver VIT-11) o corregir post-create con PUT file + PATCH entryFile + DELETE del espurio (lo aplicado acá). Workspace git `ci-templates-repo` creado (faltaba; infra-repo ya existía del DBA). Tercera ocurrencia del patrón terminal-access-failure en primer run assignment; retry automation recuperó solo (run fa654c7b). Smoke VIT-16.
14. **Kit agencial obligatorio (2026-09-29, VIT-19, decisión D8)**: el `.claude/` del umbrella es OBLIGATORIO para todo agente Claude Code, con enforcement técnico: (a) `.claude/settings.json` por repo registra los 4 hooks del kit apuntando al umbrella con paths absolutos del HOST — Claude Code NO camina hacia arriba del project root, y Paperclip despacha claude_local a workspaces git, así que sin esto las sesiones nacían sin kit (prueba: `infra/.claude/settings.local.json` y `frontend/.claude/settings.local.json` creados por sesiones de agentes el 29-09, sin settings.json del proyecto); (b) `.claude/skills` por repo es un symlink al kit del umbrella (fuente única, cero copias); (c) los hooks tenían paths rotos desde la mudanza del proyecto a `/home/desarrollador/workspace/...` (`${HOME}/ProyectoMagicTCG/...` ya no existía: ni el propio usuario tenía el kit activo en sesiones nuevas); corregidos en settings.json y GLMsettings.json. Hallazgo técnico del kit: `pre-write.sh` dependía de `jq` (ausente en el host) para parsear stdin y fail-openeaba SILENCIOSAMENTE — reescrito con fallback a python3 y, si no hay parser, BLOQUEA (fail-closed del gate de escritura). El hook bloqueante + el flag `touch .scope-guard-done` son el mecanismo de obligatoriedad real: sin scope-guard no hay Write/Edit de código. Pendiente del board: commitear `.claude/` en cada repo (quedó untracked) y opcionalmente `sudo apt install jq` para el camino preferido de los hooks.
15. **Env ZAI/GLM en todos los settings.json (2026-09-29, board comment en VIT-19)**: directo del board, bloque `env` agregado a los 21 settings.json (19 repos + kit raíz + GLMsettings): `ANTHROPIC_AUTH_TOKEN` (mismo token que ya vivía en GLMsettings.json), `ANTHROPIC_BASE_URL=https://api.z.ai/api/anthropic`, `API_TIMEOUT_MS=3000000`, y los 3 `ANTHROPIC_DEFAULT_*_MODEL=glm-5.3` (GLMsettings además pasó de glm-5.1 a glm-5.3 y quedó sin su env duplicado). El generador `sync-agential-kit.py` ahora EMITE el env (re-ejecutar no lo pisa) y se corrigió su re-run sobre symlinks preexistentes (FileExistsError). Verificado en vivo (VIT-21, El Ilusionista en frontend-repo): sesión nueva con `ANTHROPIC_BASE_URL`, defaults `glm-5.3` y `API_TIMEOUT_MS` presentes; el kit sigue inyectando contexto. Nota: `ANTHROPIC_MODEL=claude-sonnet-4-5` sigue viniendo del adapter (Paperclip), los `DEFAULT_*` redirigen haiku/sonnet/opus a glm-5.3. TRADE-OFF pendiente del board: el token viaja en TEXTO PLANO en settings.json; si se commitea `.claude/` en los 19 repos, el secreto entra al historial git de todos (settings.json es el archivo "compartido" de Claude Code; el gitignored es settings.local.json). Alternativa si eso no se quiere: mover el env a settings.local.json por repo (no viaja en commits) o a `~/.claude/settings.json` del host (una sola vez, global).
16. **Flags de scope-guard namespaced por sesión (2026-09-29, board comment en VIT-19)**: el board detectó una condición de carrera real: el flag `touch .scope-guard-done` era UN archivo compartido en el `.claude/` del umbrella (los hooks resuelven PROJECT_ROOT desde la ubicación del script, compartida por los 19 repos via settings), y con dos agentes concurrentes: (a) el UserPromptSubmit de B borraba el flag que A acababa de crear (A bloqueado a mitad de tarea), o (b) el flag de A autorizaba a B a escribir sin scope-guard. Fix: los 3 hooks con estado (`reset-scope-guard.sh`, `pre-write.sh`, `post-write-reminder.sh`) namespacelan los flags por `session_id` (campo del stdin de los hooks de Claude Code; sha256[:12] como sufijo): `.scope-guard-done.<hash>` / `.post-write-reminded.<hash>`. Sin session_id en el stdin, se cae al flag legacy compartido (compatibilidad interactivo). El contexto inyectado ahora aclara que el path es EXCLUSIVO de la sesión, y `reset-scope-guard.sh` borra flags de sesiones muertas (>7 días, find -mtime +7 -delete). SKILL.md de scope-guard (sección 7) e instrucciones de los 3 agentes actualizadas: usar SIEMPRE el path inyectado, nunca uno copiado. Verificado con simulación de dos sesiones concurrentes: prompts de ambas sesiones no se pisan el flag mutuamente, B bloqueado aunque A tenga su flag, A pasa con el suyo, legacy sin session_id sigue funcionando, flags viejos purgados. NOTA: el symlink de skills en sí nunca fue el problema (contenido inmutable compartido); el estado mutable compartido eran los flags.
17. **Protocolo de diagnóstico para pedidos vagos (2026-09-30, VIT-37, decisión D10)**: sección "Diagnóstico de pedidos vagos (triaje síntoma -> causa)" agregada a las INSTRUCTIONS de los 3 ingenieros (BACKEND/FRONTEND/DEVOPS) por los canales verificados: PUT bundle managed en Paperclip + byte-equality verificada vía GET + sincronización de las copias `agents/*.md` del repo (evita doc muerta). Contenido: síntoma vago => diagnóstico en SOLO LECTURA primero; seguir el mapa del manifest propio (http_clients / references / producer_repo como trazas); según dónde caiga la causa (repo ajeno => reportar + escalar a CEO; repo propio distinto del workspace => pedir reasignación; repo del workspace => flujo normal); reporte de triaje como entrega válida aunque no concluya. DBA: existe como agente vivo (Archivero Mayor, hermes_gateway, id 02242053, instructions INLINE, no bundle: por eso no apareció en el sondeo de bundles); su sección fue aplicada por este run via PATCH adapterConfig.instructions + re-GET verificado (5608 bytes, byte-igual a `agents/DBA_INSTRUCTIONS.md`). Corrección post-cierre: el comentario de cierre de VIT-37 (run d968dd88) y este changelog habían declarado «hoy no existe agente DBA» — falso; causa: ambos runs filtraron por bundles managed y el DBA es inline. Smoke VIT-38: pedido vago real ("el app no muestra el inventario") al Maestro con workspace bff-repo; run a773b3a9 (assignment, post-PUT): diagnóstico íntegro en solo lectura, traza app->BFF->library->JWT siguiendo el mapa con evidencia path:line en 5 repos, CERO escrituras, causa probable reportada (mismatch de tenant/entorno, no regresión de código) con queries de confirmación para el board. Protocolo verificado de punta a punta contra el criterio del issue.

Pendientes operativos:
- Cargar los 3 issues JWT (§ 8.5) asignados a Maestro de los Vínculos (con `projectWorkspaceId` git del repo correspondiente) y correr la tarde del piloto (§ 8.7 criterios).
- Cargar el primer issue real de frontend/mobile para El Ilusionista (con `projectWorkspaceId` = `frontend-repo` o `mobile-repo` según el repo tocado).
- Verificar en el primer issue real que la sesión ACP nueva ya use `claude-sonnet-4-5` (el smoke test corrió con opus-5 por la sesión persistente previa al PATCH).
- Evaluar timeouts por rol: CEO ya en 2400 s; DBA en 900 s (ok por ahora, subir si una auditoría completa se corta).

## Sources

[1] https://paperclip.ing — Paperclip landing
[2] https://github.com/PaperclipAI/paperclip — Paperclip repo GitHub
[3] https://github.com/NousResearch/hermes-paperclip-adapter — Hermes Paperclip adapter
[4] https://paperclipai-paperclip.mintlify.app/agents/overview — Agent Integration Overview
[5] https://paperclip.ing/llms.txt — Paperclip llms.txt
[6] https://github.com/paperclipai/paperclip/blob/ea3a5ea7/docs/adapters/overview.md — Adapters overview (repo)
[7] https://paperclip.ing/product/bring-your-own-agent/ — Bring Your Own Agent
[8] https://mintlify.wiki/paperclipai/paperclip/api/authentication.md — API Authentication
[9] https://mintlify.wiki/paperclipai/paperclip/api/companies.md — API Companies
[10] https://mintlify.wiki/paperclipai/paperclip/api/agents.md — API Agents
[11] https://mintlify.wiki/paperclipai/paperclip/api/issues.md — API Issues
[12] https://mintlify.wiki/paperclipai/paperclip/api/projects.md — API Projects
[13] https://mintlify.wiki/paperclipai/paperclip/agents/custom-adapters.md — Custom adapters
