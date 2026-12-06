#!/bin/bash
# Hook: UserPromptSubmit (kit v5, fusión umbrella Vitriol)
# Limpia checkpoints e inyecta contexto PER-PROMPT (sobrevive compactaciones).
# Marcadores POR SESIÓN en .claude/markers/ (árbol del proyecto, no /tmp: un
# touch vía Bash en /tmp es invisible al hook en sandbox — hallazgo it4).
#
# Resolución multi-repo (K0.1): PROJECT_ROOT por cwd-walk (primer ancestro con
# .claude/ o .git/ desde el cwd de la sesión) → inyecta el manifest/arquitecture
# DE ESE repo. La raíz del umbrella no tiene manifest vigente (deprecado K6):
# una sesión en la raíz recibe solo el recordatorio (por diseño).

INPUT=$(cat)
SID=$(echo "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
[ -z "$SID" ] && SID="${CLAUDE_CODE_SESSION_ID:-default}"
CWD=$(echo "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UMBRELLA_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

resolve_root_by_cwd() {
    local dir="$1"
    while [ -n "$dir" ] && [ "$dir" != "/" ]; do
        if [ -e "$dir/.claude" ] || [ -e "$dir/.git" ]; then
            printf '%s\n' "$dir"
            return 0
        fi
        dir="$(dirname "$dir")"
    done
    return 1
}

PROJECT_ROOT=""
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
    PROJECT_ROOT="$(resolve_root_by_cwd "$CWD")" || true
fi
if [ -z "$PROJECT_ROOT" ]; then
    PROJECT_ROOT="$UMBRELLA_ROOT"
fi

MARKERS="$PROJECT_ROOT/.claude/markers"
rm -f "$MARKERS/agential-$SID-scope-guard-done" \
      "$MARKERS/agential-$SID-post-write-reminded" \
      "$MARKERS/agential-$SID-deps-approved" \
      "$MARKERS/agential-$SID-suite-ok" 2>/dev/null

ARCH="$PROJECT_ROOT/.claude/architecture.md"
MANIFEST="$PROJECT_ROOT/.claude/manifest.yaml"

CONTEXT="Checkpoints limpiados. Si la tarea implica cambios de codigo -> ejecutar scope-guard antes de editar archivos. SCOPE_GUARD_FLAG: $MARKERS/agential-$SID-scope-guard-done (touch este archivo para habilitar escritura de codigo; el path es EXCLUSIVO de esta sesion)"

# Inyectar architecture.md completo (sin comentarios ni líneas vacías)
if [ -f "$ARCH" ]; then
    ARCH_CONTENT=$(grep -v '^[[:space:]]*#' "$ARCH" | grep -v '^[[:space:]]*$')
    if [ -n "$ARCH_CONTENT" ]; then
        CONTEXT="$CONTEXT

=== ABSTRACCIONES Y ANTI-PATRONES (architecture.md de $PROJECT_ROOT) ===
$ARCH_CONTENT"
    fi
fi

# Glosario de dominio (capa operativa): inyectar SOLO si es chico (<2KB);
# más grande → acceso pull por skills (grill-me, scope-guard lo leen directo).
GLOSS="$PROJECT_ROOT/.claude/glossary.md"
if [ -f "$GLOSS" ]; then
    GLOSS_BYTES=$(wc -c < "$GLOSS")
    if [ "$GLOSS_BYTES" -lt 2048 ]; then
        GLOSS_CONTENT=$(grep -v '^[[:space:]]*#' "$GLOSS" | grep -v '^[[:space:]]*$')
        if [ -n "$GLOSS_CONTENT" ]; then
            CONTEXT="$CONTEXT

=== GLOSARIO DEL DOMINIO (términos canónicos) ===
$GLOSS_CONTENT"
        fi
    fi
fi

# Extraer un bloque YAML de primer nivel
extract_yaml_block() {
    local key="$1"
    local file="$2"
    awk -v k="${key}:" 'found && /^[^ #]/{exit} $0==k{found=1; next} found{print}' "$file"
}

# Inyectar secciones clave del manifest (structure/commands/repos/testing/commits)
if [ -f "$MANIFEST" ]; then
    MANIFEST_SNIPPET=""
    for key in structure commands repos testing commits; do
        BLOCK=$(extract_yaml_block "$key" "$MANIFEST")
        [ -n "$BLOCK" ] && MANIFEST_SNIPPET="${MANIFEST_SNIPPET}
$key:
$BLOCK"
    done
    if [ -n "$MANIFEST_SNIPPET" ]; then
        CONTEXT="$CONTEXT

=== MANIFEST — ESTRUCTURA, COMANDOS, REPOS, TESTING ($PROJECT_ROOT) ===
$MANIFEST_SNIPPET"
    fi
fi

# Brief de tarea por sesión: el prompt humano original, verbatim. Re-inyectarlo
# en cada prompt lo hace inmune a compactaciones. Regla 9 del CLAUDE.md.
BRIEF="$PROJECT_ROOT/.claude/task-briefs/$SID.md"
if [ -f "$BRIEF" ]; then
    BRIEF_BODY=$(cat "$BRIEF")
    BRIEF_BYTES=$(printf '%s' "$BRIEF_BODY" | wc -c)
    BRIEF_WARN=""
    [ "$BRIEF_BYTES" -gt 4000 ] && BRIEF_WARN=" — OJO ${BRIEF_BYTES}B: recortalo, se paga en CADA prompt"
    CONTEXT="=== BRIEF DE LA TAREA (verbatim${BRIEF_WARN}) — tarea cerrada -> rm .claude/task-briefs/$SID.md ===
$BRIEF_BODY

$CONTEXT"
fi

jq -n --arg ctx "$CONTEXT" '{
    "hookSpecificOutput": {
        "hookEventName": "UserPromptSubmit",
        "additionalContext": $ctx
    }
}' 2>/dev/null

exit 0
