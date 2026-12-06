# CLAUDE.md

## Reglas Críticas

**NUNCA escribir en la base de datos (producción ni test) sin permiso explícito del usuario.** Esto incluye INSERT, UPDATE, DELETE, DROP, TRUNCATE, ALTER. Antes de ejecutar cualquier operación de escritura en una DB, el agente DEBE frenar, explicar qué quiere hacer y por qué, y esperar confirmación.

Las operaciones de solo lectura (SELECT, EXPLAIN, \dt, \d, etc.) están permitidas sin restricción.

**Generar archivos de migración está permitido. Ejecutar migraciones o scripts SQL contra una DB requiere permiso explícito.** (El hook sandbox-guard bloquea `psql -f`, redirecciones `< archivo.sql` y pipes `| psql`: el contenido no es visible en el comando.)

**NUNCA instalar una dependencia nueva sin permiso explícito del usuario.** Antes de agregar cualquier dependencia: explicar qué y por qué, verificar si ya existe algo en el proyecto que cubra esa necesidad, esperar confirmación. (El hook pre-write bloquea la edición de manifests de dependencias: pyproject.toml, requirements.txt, package.json, pubspec.yaml, etc.)

**Warnings de compilación, linting y type checking se tratan como errores.** No considerar un cambio como válido si produce warnings. Corregir antes de avanzar.

### General
- Preferir dependencias existentes sobre nuevas
- Preferir stdlib del lenguaje sobre dependencias externas
- dev dependencies van como dev

## Estilo de Código

### Nomenclatura

**Convención idiomática**:
- Clases: PascalCase
- Métodos/atributos: convención del lenguaje (snake_case en Python, lowerCamelCase en JS/TS/GDScript)
- Constantes: UPPER_SNAKE_CASE
- Tests: `test_<acción>_<escenario>`

### Principios
- Funciones: máximo ~30 líneas, una sola responsabilidad
- Nombres que revelen intención, sin abreviaturas
- Comentarios solo para el PORQUÉ, nunca el QUÉ
- Extraer código duplicado solo cuando aparece 3+ veces
- Preferir excepciones sobre retornos nulos
- Sin argumentos booleanos en funciones públicas
- Preferir código explícito sobre abstracciones prematuras

### Idioma
- Comentarios: español
- Documentación: español

## Reglas de Desarrollo

**Estas reglas se aplican a TODA tarea de código. Son el workflow, no sugerencias.**

0. **Determinismo sobre memoria:** ante "proceso determinístico" vs "el agente debería acordarse", elegí lo determinístico — script/hook/check > instrucción. Todo proceso que dependa de que el modelo recuerde, va a fallar.

1. **Antes de escribir código:** Analizar impacto (scope-guard). Revisar `.claude/architecture.md` del repo (resuelto por FILE_PATH-walk: los marcadores viven en el repo del archivo que se escribe) para identificar abstracciones reutilizables. Comunicar qué módulos se tocan, qué se reutiliza, y el plan de chunks. Marcar `touch .claude/markers/agential-$CLAUDE_CODE_SESSION_ID-scope-guard-done` (marcador por sesión en el árbol del proyecto — NO en /tmp: invisible al hook en sandbox).

2. **Antes de crear algo nuevo:** Verificar en architecture.md y en el codebase que no exista ya. `grep -r "class Base" packages/` toma 2 segundos. Si existe algo similar, extenderlo o reutilizarlo. Si no existe pero el patrón se repite, extraer la abstracción.

3. **Después de cada cambio:** Correr typecheck + lint. Warnings = errores. Corregir antes de continuar.

4. **Después de cada chunk:** Correr tests del módulo afectado. Si 0 tests ejecutados → alertar, eso NO es éxito. Proponer escribir tests si no hay cobertura.

5. **Si toca contratos o shared packages:** Correr tests de todos los consumers afectados. Verificar backward compatibility.

6. **Al terminar la tarea:** Correr suite completa de tests. Si impacto MEDIO+: también tests de integración.

7. **Commits:** Seguir reglas de la sección Commits. Un commit por cambio lógico.

8. **Si la arquitectura cambió:** Proponer actualización de `.claude/manifest.yaml`, `.claude/architecture.md` y `.claude/glossary.md` del repo con confirmación del usuario. Si la decisión es difícil de revertir (one-way door), dejar además un ADR en `.claude/decisions/` (template en ese directorio).

9. **Tareas largas (propensas a compactación):** al arrancar, guardar el prompt original verbatim en `.claude/task-briefs/$CLAUDE_CODE_SESSION_ID.md` del repo. El hook lo re-inyecta en cada prompt: el pedido original no se degrada con las compactaciones. Borrarlo al cerrar la tarea.

10. **Al cerrar una tarea con errores corregidos o gates fallidos:** ejecutar skills/retro — cada error verificado se convierte en prevención determinística (check en checks.yaml > regla en hook > anti-patrón en prosa como último recurso).

## Commits

1. `git status` para ver qué hay pendiente
2. Agrupar por cambio lógico
3. Para cada grupo: `git add <archivos>` → `git commit [flags del manifest] -m "tipo: descripción"`.
   Antes de CADA commit: correr y citar la suite del módulo (el hook commit-gate lo exige:
   `touch .claude/markers/agential-$CLAUDE_CODE_SESSION_ID-suite-ok` — en comando SEPARADO del
   commit — SOLO después de citar resultados reales; luego del commit, `rm` del marcador:
   una verificación = un commit lógico).
4. Un commit por cambio lógico, nunca un commit gigante
5. Máx 72 caracteres en el subject, sin cuerpo largo, flags: "--no-gpg-sign", sin firmar, sin `Co-Authored-By` ni trailers de atribución
6. Si no está seguro cómo agrupar → preguntar
7. **Revisión por sampling calibrada:** `.claude/review-log.md` (lo escribe commit-gate) es el
   frame de muestreo para revisar commits en dominios críticos.

## Bóveda de conocimiento (regla permanente)

Los hallazgos reutilizables no viven solo en la memoria del proyecto. Al cerrar
una tarea donde aprendiste algo que sirve AFUERA de ella (bug con causa raíz
verificada, decisión de arquitectura con alternativas, trampa de infraestructura),
registrálo en la bóveda Obsidian compartida:

- Ruta: `/home/desarrollador/workspace/BovedaCompartida`. NO es un repo
  de producto y está FUERA del workspace git del proyecto.
- Tenés las skills `llm-wiki` y `obsidian` (en `${HOME}/.claude/skills`) con el
  procedimiento completo. Resumen: leé `SCHEMA.md`; bumpá o creá la página bajo
  **el dominio correspondiente** (este proyecto vive en `entities/oficina/` y
  `concepts/oficina/`; frontmatter con `updated:`, mínimo 2 `[[wikilinks]]`);
  agregá la entrada a `index.md` y una línea a `log.md`; verificá con
  `python3 /home/desarrollador/workspace/BovedaCompartida/lint.py` (0 errores).
- Si el scope-guard de tu kit bloquea la escritura fuera del repo, NO lo
  fuerces: dejá el hallazgo completo en el comentario de cierre para
  que el usuario lo derive a la bóveda.
- Hallazgo menor o dudoso: no fuerces página; mencionado en el cierre basta.

## Documentación del Proyecto

**Leer el doc relevante ANTES de modificar un área del sistema.**

| Área | Doc | Estado |
|------|-----|--------|
| Semantic Search Improvements | [`docs/SEMANTIC_SEARCH_IMPROVEMENTS.md`](./docs/SEMANTIC_SEARCH_IMPROVEMENTS.md) | ✅ |
| Rule Engine Service Spec | [`docs/RULE_ENGINE_SERVICE_SPEC.md`](./docs/RULE_ENGINE_SERVICE_SPEC.md) | 🔄 En desarrollo |
| Hybrid Search + Deckbuilder | [`docs/STAGE3_HYBRID_SEARCH_DECKBUILDER.md`](./docs/STAGE3_HYBRID_SEARCH_DECKBUILDER.md) | ✅ |
| Semantic search / Embeddings | [`docs/VECTOR_INDEXER.md`](./docs/VECTOR_INDEXER.md) | ✅ |
| Lairen TCG | [`docs/LAIREN_TCG_INTEGRATION.md`](./docs/LAIREN_TCG_INTEGRATION.md) | ✅ |
| CI/CD (GitLab) | [`docs/CICD_SETUP.md`](./docs/CICD_SETUP.md) | ✅ |
| Calidad de tests | [`docs/LIBRARY_TEST_QUALITY_AUDIT.md`](./docs/LIBRARY_TEST_QUALITY_AUDIT.md) | ✅ |
| E2E flows | [`docs/E2E_TESTING.md`](./docs/E2E_TESTING.md) | ✅ |
| Docker / Hot-reload | [`docs/DOCKER_DEVELOPMENT.md`](./docs/DOCKER_DEVELOPMENT.md) | ✅ |
| Demo ngrok | [`docs/NGROK_DEMO_SETUP.md`](./docs/NGROK_DEMO_SETUP.md) | ✅ |
| TLS / Seguridad | [`docs/PENDING_HTTPS_SECURITY.md`](./docs/PENDING_HTTPS_SECURITY.md) | ⏳ |
| Frontend roadmap | [`docs/PLAN_FRONTEND_MOBILE.md`](./docs/PLAN_FRONTEND_MOBILE.md) | ✅ |
| Frontend dev guide | [`frontend/DESARROLLO.md`](./frontend/DESARROLLO.md) | ✅ |
| Flutter mobile | [`mobile/README.md`](./mobile/README.md) | ✅ |
| Flutter diseño / tokens | [`docs/DESIGN_HANDOFF_VITRIOL_TCG.md`](./docs/DESIGN_HANDOFF_VITRIOL_TCG.md) | 🔄 En progreso |
| Docker Compose | [`infra/README.md`](./infra/README.md) | ✅ |
