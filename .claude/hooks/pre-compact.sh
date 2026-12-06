#!/bin/bash
# Hook: PreCompact (matcher manual|auto) (kit v5)
# Su stdout se convierte en INSTRUCCIONES para el resumen de compactación:
# único punto de control programático sobre qué comprime el resumidor.
# Objetivo: preservar lo que la re-inyección per-prompt NO cubre — decisiones,
# estado de avance, hallazgos. El brief verbatim ya lo re-inyecta
# reset-scope-guard.sh. Falla abierto: siempre exit 0.

INPUT=$(cat)
SID=$(echo "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
[ -z "$SID" ] && SID="${CLAUDE_CODE_SESSION_ID:-default}"
CWD=$(echo "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UMBRELLA_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

PROJECT_ROOT="$UMBRELLA_ROOT"
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
    D="$CWD"
    while [ -n "$D" ] && [ "$D" != "/" ]; do
        if [ -e "$D/.claude" ] || [ -e "$D/.git" ]; then
            PROJECT_ROOT="$D"
            break
        fi
        D="$(dirname "$D")"
    done
fi

BRIEF="$PROJECT_ROOT/.claude/task-briefs/$SID.md"

INSTRUCCIONES="Compact Instructions (kit agencial):
- Preservá VERBATIM: el pedido original de la tarea, las decisiones de arquitectura y sus porqués (incluyendo alternativas descartadas), y convenciones o reglas descubiertas en esta sesión.
- Preservá estado operativo: chunks completados vs pendientes, suites ejecutadas con su número real (Tests run: N), archivos tocados con path exacto, errores abiertos y workarounds vigentes.
- NO hace falta preservar: outputs completos de herramientas ni contenido de archivos leídos (se releen); razonamiento intermedio comprimilo sin culpa."

if [ -f "$BRIEF" ]; then
    INSTRUCCIONES="$INSTRUCCIONES
- Hay un brief activo de esta sesión ($PROJECT_ROOT/.claude/task-briefs/$SID.md): mantené el pedido original textual y el avance contra ese pedido."
fi

printf '%s\n' "$INSTRUCCIONES"
exit 0
