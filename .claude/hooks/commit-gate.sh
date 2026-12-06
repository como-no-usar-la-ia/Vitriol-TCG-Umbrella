#!/bin/bash
# Hook: PreToolUse (Bash) — commit-gate + sandbox-guard (compuesto) (kit v5)
# Parte 1: sandbox-guard para TODO comando Bash (escritura DB, destructivos,
#          publicación) — invocado como subproceso con stdin re-serializado
#          (un solo hook por evento: dos hooks del mismo evento comparten stdin
#          y el segundo se queda sin input — lección v1 del kit).
# Parte 2: gate de commits: bloquea `git commit` sin suite registrada.
#          Cierra el ciclo de integration-gate: "no se commitea lo que no se
#          verificó". Trust model: el marcador lo toca el agente tras correr y
#          citar resultados reales; si toca sin correr, el teatro queda en transcript.
# Parte 3: review-log — al PERMITIR un commit, registra la línea (frame de
#          muestreo para la política de revisión por sampling del CLAUDE.md).
#
# Resolución multi-repo (K0.1): PROJECT_ROOT por cwd-walk desde el cwd del
# input (sesión en un repo → marcadores/review-log de ESE repo); fallback a la
# raíz del umbrella (donde viven los hooks). El mensaje de bloqueo SIEMPRE
# trae el path exacto del marcador → self-healing.

INPUT=$(cat)
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // ""' 2>/dev/null)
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

PROJECT_ROOT="$UMBRELLA_ROOT"
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
    WALKED="$(resolve_root_by_cwd "$CWD")" || true
    [ -n "$WALKED" ] && PROJECT_ROOT="$WALKED"
fi

MARKERS="$PROJECT_ROOT/.claude/markers"
mkdir -p "$MARKERS" 2>/dev/null

# === Parte 1: sandbox-guard (todo comando Bash) ===
SANDBOX="$SCRIPT_DIR/sandbox-guard.sh"
if [ -x "$SANDBOX" ]; then
    SB_OUT=$(printf '%s' "$INPUT" | bash "$SANDBOX" 2>&1)
    SB_RC=$?
    if [ $SB_RC -ne 0 ]; then
        echo "$SB_OUT" >&2
        exit $SB_RC
    fi
fi

# === Parte 2: gate de commits (solo git commit) ===
# Detección por segmento sobre el comando NORMALIZADO (sin comillas — anti-bypass
# hallazgo de review 21-11: el grep crudo se saltaba `git -C sap com''mit`).
NORMG=$(echo "$CMD" | tr -d '\42\47' | tr -s '[:space:]' ' ')
GATED=0
while IFS= read -r seg; do
    [ -z "$seg" ] && continue
    first=$(echo "$seg" | awk '{print $1}')
    if [ "$first" = "git" ] && echo "$seg" | grep -qE '(^| )git( +-[a-zA-Z-]+( +[^ -][^ ]*)?)* +commit( |$)'; then
        GATED=1
        break
    fi
done < <(echo "$NORMG" | tr ';|&' '\n\n\n' | sed 's/^ *//' | grep -v '^$')
[ "$GATED" -eq 1 ] || exit 0

if [ ! -f "$MARKERS/agential-$SID-suite-ok" ]; then
    echo "COMMIT-GATE: no se commitea sin suite registrada (regla del proyecto: integration-gate antes de commits).

1. Correr los tests del módulo tocado (commands.test del manifest del repo; suite completa si el impacto fue MEDIO+)
2. Citar el resultado REAL (Tests run: N, failures: 0 / N passed). 0 tests ejecutados NO alcanza.
3. Si el commit es SOLO docs/config sin código: declaralo al usuario y recién ahí tocá el marcador.
4. Ejecutar: touch $MARKERS/agential-$SID-suite-ok (en comando SEPARADO del commit: este hook evalúa ANTES de que el comando corra)
5. Commitear y luego: rm $MARKERS/agential-$SID-suite-ok (una verificación = un commit lógico)" >&2
    exit 2
fi

# === Parte 3: review-log (frame de muestreo — política de sampling del CLAUDE.md) ===
REVIEW_LOG="$PROJECT_ROOT/.claude/review-log.md"
{
    echo "- $(date '+%Y-%m-%d %H:%M') | sid=${SID:0:8} | cwd=${CWD:-?} | ${CMD:0:140}"
} >> "$REVIEW_LOG" 2>/dev/null

exit 0
