#!/bin/bash
# Hook: SessionStart (startup|resume|compact) (kit v5, fusión umbrella Vitriol)
# Recordatorio mínimo + AUTOVERIFICACIÓN DE HOOKS: los hooks de este kit fallan
# ABIERTO (un comando inaccesible es no-bloqueante y silencioso — ver informe
# benchmark §8: 15 runs corrieron con hooks rotos sin síntoma visible). Este
# hook chequea que los scripts referenciados en settings existan y sean
# ejecutables, y avisa si no. No puede verificarse a sí mismo — cubre a los demás.
# Multi-repo (K0.1): verifica el settings.json de la RAÍZ (relativo al script)
# y, si la sesión arrancó dentro de un repo (cwd-walk), también el de ESE repo
# (el que cablea los hooks de la sesión con paths absolutos del host).

INPUT=$(cat)
CWD=$(echo "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Higiene: barrir marcadores huérfanos de sesiones muertas (>1 día sin tocar).
# Sesión activa re-toca sus marcadores en cada prompt (reset los limpia por SID).
for MDIR in "$SCRIPT_DIR/../markers"; do
    [ -d "$MDIR" ] && find "$MDIR" -name 'agential-*' -mtime +1 -delete 2>/dev/null
done
# También los markers del repo de la sesión (si difiere de la raíz)
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
    D="$CWD"
    while [ -n "$D" ] && [ "$D" != "/" ]; do
        if [ -e "$D/.claude" ] || [ -e "$D/.git" ]; then
            [ -d "$D/.claude/markers" ] && find "$D/.claude/markers" -name 'agential-*' -mtime +1 -delete 2>/dev/null
            break
        fi
        D="$(dirname "$D")"
    done
fi

MSG="Antes de escribir codigo: ejecutar scope-guard. Antes de crear algo nuevo: verificar el mapa de abstracciones. Warnings = errores. 0 tests = no validado."

BROKEN=""

check_settings() {
    local settings="$1"
    [ -f "$settings" ] || return 0
    while IFS= read -r cmd; do
        # Expandir ${HOME} manualmente (el JSON guarda el literal)
        p="${cmd//\$\{HOME\}/$HOME}"
        if [ ! -x "$p" ]; then
            BROKEN="$BROKEN
  - $cmd ($settings)"
        fi
    done < <(jq -r '.hooks[][].hooks[].command' "$settings" 2>/dev/null | sort -u)
}

# 1. Settings de la raíz del umbrella (relativo a este script)
check_settings "$SCRIPT_DIR/../settings.json"

# 2. Settings del repo de la sesión (cwd-walk: el que cablea ESTA sesión)
if [ -n "$CWD" ] && [ -d "$CWD" ]; then
    D="$CWD"
    while [ -n "$D" ] && [ "$D" != "/" ]; do
        if [ -e "$D/.claude" ] || [ -e "$D/.git" ]; then
            check_settings "$D/.claude/settings.json"
            break
        fi
        D="$(dirname "$D")"
    done
fi

# 3. Todos los .sh del directorio hooks deben ser ejecutables (cubre a
#    sandbox-guard.sh, que no figura en settings — lo invoca commit-gate.sh)
for f in "$SCRIPT_DIR"/*.sh; do
    [ -e "$f" ] || continue
    if [ ! -x "$f" ]; then
        BROKEN="$BROKEN
  - $f"
    fi
done

if [ -n "$BROKEN" ]; then
    MSG="$MSG

[KIT DEGRADADO] Hooks inaccesibles (el kit corre SIN esos gates y no va a bloquear nada):$BROKEN
Arreglá el path antes de confiar en los gates de esta sesión."
fi

jq -n --arg msg "$MSG" '{
    "hookSpecificOutput": {
        "hookEventName": "SessionStart",
        "additionalContext": $msg
    }
}' 2>/dev/null

exit 0
