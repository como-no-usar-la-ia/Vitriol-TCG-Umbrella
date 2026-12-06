---
name: discover-project
description: "Bootstrap automático del kit agencial completo: manifest + architecture map + scaffold de hooks. Usar cuando el proyecto no tiene .claude/manifest.yaml o .claude/architecture.md, o cuando están vacíos. Detecta lenguaje, estructura, comandos, testing y repos EMPIRICAMENTE (sin tablas fijas de lenguajes: manda el disco). También cuando el usuario dice 'inicializar skills', 'configurar agential kit', o 'generar manifest'."
---

# discover-project — Bootstrap del Kit Agencial

## Propósito

Generar el estado que el kit consume (manifest + architecture map) detectando
el proyecto **empíricamente**, y opcionalmente instalar el kit completo
(hooks + convenciones).

**Principio rector: sin tablas fijas de lenguajes.** No asumir por tabla lo
que se puede contar del disco — una tabla Java hoy es una tabla sin Kotlin,
C# o Ruby mañana. La detección cuenta archivos reales.

## Instrucciones

### 1. Verificar qué falta

- `.claude/manifest.yaml` con contenido → no regenerar (si hay que actualizarlo, eso es manifest-sync).
- `.claude/architecture.md` con contenido → no regenerar.
- Si alguno falta o está vacío → continuar con discovery.

### 2. Detectar el proyecto (empírico)

**Build system / lenguaje:** listar los marcadores PRESENTES en el disco.
Referencia orientativa (NO exhaustiva — importa lo que haya, no la lista):
pom.xml, build.gradle, package.json, pyproject.toml, requirements.txt, go.mod,
Cargo.toml, project.godot, *.uproject, pubspec.yaml, Gemfile, composer.json,
mix.exs, *.csproj, CMakeLists.txt. La combinación hallada ES el build system.
Marcador desconocido → investigarlo (Read), no forzarlo a una categoría.

**code_extensions:** contar extensiones reales del árbol, excluyendo artefactos:

```bash
find . \( -name target -o -name node_modules -o -name .git -o -name build -o -name dist \) -prune \
  -o -type f -print | sed 's/.*\.//' | grep -v / | sort | uniq -c | sort -rn | head -20
```

Quedarse con las dominantes de código + configs que el proyecto EDITA
(.xml, .sql, .yaml según corresponda). El recuento real pisa cualquier
suposición de tabla.

**Estructura / comandos / package manager:** directorios convencionales para
services_dir, shared_packages_dir, infra_dir, migrations_dir; comandos de
Makefile, package.json, pyproject.toml, docker-compose; package manager de
los lockfiles presentes.

**testing (empírico):** buscar dirs y patrones de test (test/, tests/,
__tests__/, src/test/, spec/, *Test.java, *Tests.java, test_*.py, *_test.go,
*.spec.ts, *_test.rs, *_test.c) y derivar el comando del build system
detectado (mvn test, npm test, go test ./..., pytest, cargo test, dotnet test).
Incierto → `# TODO: verify`. Un manifest sin testing deja a los gates
de tests sin denominador.

**repos (empírico):** `find . -maxdepth 3 -name .git -type d`. Si la raíz NO
es repo git y los subdirectorios sí → **multi-repo**: listar cada repo y
documentar "los commits se hacen DENTRO de cada repo" (esto cambia el flujo
de commit completo). Raíz con .git → repo __REDACTADO_PASSWORDS__.

**commits:** si hay git, `git log --oneline -20` para detectar el estilo
vigente (conventional commits, prefijos propios, longitud). Sin señal → TODO.

**contracts:** buscar schemas de eventos, protos, openapi. Si NO hay:
`contracts: off` explícito con comentario — nunca dejar null silencioso
(un null crea un gate inerte). No inferir dependencias productor→consumer:
dejar TODO.

### 3. Generar architecture.md (borrador)

Buscar patrones reutilizables con `grep -a` SIEMPRE. Sin `-a`, grep clasifica
como binarios los archivos con NUL o encodings legacy (ISO-8859 y similares)
y los saltea **en silencio** — el mapa nace incompleto sin síntoma (causa
raíz verificada en el proyecto origen: utilitarios enteros invisibles al grep
común):

```bash
grep -rIna "class .*Base\|abstract class\|Mixin\|interface " src/ packages/ 2>/dev/null | head -50
grep -rIna "extends \|implements " src/ packages/ 2>/dev/null | head -50
```

Con los resultados, generar: tabla de patrones base encontrados, estructura
de módulos inferida, anti-patrones vacío (el usuario los completa).

### 4. Presentar y confirmar

Mostrar ambos archivos. Marcar lo incierto con `# TODO: verify`. Pedir
confirmación antes de guardar. El architecture.md generado es un PUNTO DE
PARTIDA: el usuario conoce su codebase mejor.

### 5. Scaffold del kit completo

Si el proyecto no tiene hooks, o el usuario pidió "configurar agential kit":

1. **Copiar los 7 hooks** desde la distribución del kit (la carpeta que
   contiene este `.claude/` — p.ej. la copia compartida del equipo; si el kit
   ya vive instalado en OTRO proyecto del equipo, copiar de ahí SIEMPRE que
   sea la instalación más actualizada, nunca de copias viejas, para no
   freezar versiones):
   `session-start.sh`, `reset-scope-guard.sh`, `pre-write.sh`,
   `post-write-reminder.sh`, `commit-gate.sh` (invoca `sandbox-guard.sh` como
   subproceso — un solo hook por evento: dos hooks del mismo evento comparten
   stdin), `pre-compact.sh`, `sandbox-guard.sh`
   → `.claude/hooks/` del proyecto destino. Copiar también `.claude/skills/`
   completa (el kit son hooks + skills + artefactos de estado).
2. **Verificar el deps-gate de pre-write.sh** contra los manifests de
   dependencias DETECTADOS en el paso 2: la lista genérica cubre los comunes
   (pom, package.json, requirements, go.mod, Cargo.toml, ...); si el proyecto
   usa un manifest exótico, agregarlo al case `DEPS_MANIFEST`.
3. **Cablear `.claude/settings.json`** (crear si no existe) con los 6 eventos:
   SessionStart (matcher `startup|resume|compact`) → session-start.sh ·
   UserPromptSubmit → reset-scope-guard.sh · PreToolUse (`Write|Edit`) →
   pre-write.sh · PreToolUse (`Bash`) → commit-gate.sh · PostToolUse
   (`Write|Edit`) → post-write-reminder.sh · PreCompact (matcher
   `manual|auto`) → pre-compact.sh. Paths del PROYECTO DESTINO (una copia que
   retiene el path de otra instalación corre los hooks equivocados).
4. **Crear los artefactos de estado**:
   - `.claude/markers/` con su `.gitignore` (marcadores por sesión del kit —
     en el árbol del proyecto, NO en /tmp: en sandbox el touch vía Bash
     queda invisible al hook)
   - `.claude/task-briefs/` con su README (briefs por sesión)
   - `.claude/glossary.md` SOLO con el encabezado — el glosario de dominio se
     MINTA en grill-me durante el trabajo, no se escribe de antemano
   - `.claude/decisions/` con el `0000-template.md` (ADRs de one-way doors)
   - `.claude/checks.yaml` con `checks: []` — trinquete retro-driven: vacío
     hasta que la skill retro agregue la primera entrada por error verificado
   - `.claude/review-log.md` con su encabezado (lo escribe commit-gate)
5. **Smoke de instalación** (el kit verifica su propia instalación):
   `echo '{}' | bash .claude/hooks/session-start.sh` → la salida NO debe
   contener "[KIT DEGRADADO]"; `echo '{"session_id":"smoke","tool_input":{"file_path":"/tmp/X.<ext de código>"}}' | bash .claude/hooks/pre-write.sh`
   → exit 2 (el gate frena sin marcador); y `echo '{"session_id":"smoke","tool_input":{"command":"psql -c \"UPDATE x SET y=1\""}}' | bash .claude/hooks/sandbox-guard.sh`
   → exit 2 (el gate de DB frena la escritura). Verificado = instalar.
6. **Proponer** (no escribir) las reglas de CLAUDE.md: marcador scope-guard
   por sesión, regla de briefs de tarea, sección Commits según lo detectado
   en el paso 2.
