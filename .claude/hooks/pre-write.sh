#!/bin/bash
# Hook: PreToolUse (Write|Edit) — combinado (kit v5, fusión umbrella Vitriol)
# Une en UN proceso (un hook por evento: comparten stdin) los gates de:
#   1.  scope-guard (marcador por sesión, en el árbol del repo resuelto)
#   1b. dependencias (manifests de deps requieren permiso explícito)
#   1c. trinquete (checks.yaml — cada entrada nació de un error verificado)
#   2.  mock policy (recordatorio contextual en archivos de test)
#
# Resolución de PROJECT_ROOT (fusión multi-repo K0.1):
#   1. FILE_PATH-walk: desde el DIRECTORIO del archivo a escribir, subiendo al
#      primer ancestro con .claude/ o .git/ → el repo REAL del archivo. Cierra
#      el gap del flag compartido: un subagente del swarm con cwd en la raíz
#      que escribe en microservices/bff deja el marcador en bff/, no en la raíz.
#   2. cwd-walk (fallback): desde el cwd del input.
#   3. Umbrella (fallback final): ubicación de este script.
# Marcadores en el árbol del proyecto (no /tmp): un touch vía Bash en /tmp es
# invisible al hook en sandbox (hallazgo it4 del benchmark).

LOG=/tmp/pre-write-hook.log
_log() { echo "$(date '+%H:%M:%S') $*" >> "$LOG"; }

INPUT=$(timeout 10 cat)
CAT_EXIT=$?
_log "--- hook invocado (cat exit=$CAT_EXIT input_len=${#INPUT})"

if [ $CAT_EXIT -ne 0 ]; then
    _log "cat timeout/error — allowing"
    exit 0
fi

# FILE_PATH y SID (jq preferido; python3 fallback — sin parser NO hay fail-open
# del gate si el input traía file_path)
FILE_PATH=""
SID=""
CWD=""
if command -v jq >/dev/null 2>&1; then
    FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
    SID=$(echo "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
    CWD=$(echo "$INPUT" | jq -r '.cwd // ""' 2>/dev/null)
elif command -v python3 >/dev/null 2>&1; then
    PARSED=$(echo "$INPUT" | python3 -c 'import json,sys
d=json.load(sys.stdin)
print(d.get("tool_input",{}).get("file_path") or "")
print(d.get("session_id") or "")
print(d.get("cwd") or "")' 2>/dev/null)
    FILE_PATH="$(printf '%s\n' "$PARSED" | sed -n '1p')"
    SID="$(printf '%s\n' "$PARSED" | sed -n '2p')"
    CWD="$(printf '%s\n' "$PARSED" | sed -n '3p')"
fi
[ -z "$SID" ] && SID="${CLAUDE_CODE_SESSION_ID:-default}"

if [ -z "$FILE_PATH" ]; then
    HAS_RAW=$(echo "$INPUT" | grep -c 'file_path' || true)
    if [ "$HAS_RAW" -gt 0 ]; then
        _log "file_path en input pero sin parser (jq/python3) — BLOQUEADO"
        echo "No se pudo verificar scope-guard (sin jq ni python3 para parsear el input del hook). Instalá jq o python3, o creá el marcador a mano y reintentá." >&2
        exit 2
    fi
    exit 0
fi
_log "file_path=$FILE_PATH sid=${SID:0:8} cwd=$CWD"

# ─── Resolución de PROJECT_ROOT (ver cabecera) ───
resolve_root_by_walk() {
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UMBRELLA_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

PROJECT_ROOT=""
# 1. FILE_PATH-walk: el repo real del archivo que se va a escribir
FILE_DIR="$(dirname "$FILE_PATH")"
if [ -d "$FILE_DIR" ]; then
    PROJECT_ROOT="$(resolve_root_by_walk "$FILE_DIR")" || true
fi
# 2. cwd-walk del input
if [ -z "$PROJECT_ROOT" ] && [ -n "$CWD" ] && [ -d "$CWD" ]; then
    PROJECT_ROOT="$(resolve_root_by_walk "$CWD")" || true
fi
# 3. umbrella
if [ -z "$PROJECT_ROOT" ]; then
    PROJECT_ROOT="$UMBRELLA_ROOT"
    _log "FALLBACK walks sin resultado -> $UMBRELLA_ROOT"
fi

# El root resuelto puede no tener .claude/ aún: el marcador debe poder crearse
mkdir -p "$PROJECT_ROOT/.claude/markers" 2>/dev/null

MARKERS="$PROJECT_ROOT/.claude/markers"
MANIFEST="$PROJECT_ROOT/.claude/manifest.yaml"

# --- Leer code_extensions del manifest (per-repo) ---
CODE_EXTS=""
if [ -f "$MANIFEST" ]; then
    CODE_EXTS=$(sed -n '/^ *code_extensions:/,/^[^ ]/{/^ *- /p}' "$MANIFEST" 2>/dev/null \
        | sed 's/.*- *"\{0,1\}\([^"#]*\)"\{0,1\}.*/\1/' \
        | tr -d ' ' \
        | grep -v '^$')
fi

if [ -z "$CODE_EXTS" ]; then
    CODE_EXTS=".py
.js
.ts
.jsx
.tsx
.go
.rs
.gd
.cs
.cpp
.h
.java
.kt
.swift
.dart
.svelte
.vue"
fi

IS_CODE=false
while IFS= read -r ext; do
    if [[ "$FILE_PATH" == *"$ext" ]]; then
        IS_CODE=true
        break
    fi
done <<< "$CODE_EXTS"

# --- ¿Es un manifest de dependencias? (gate de deps — regla dura del CLAUDE.md) ---
BASENAME=$(basename "$FILE_PATH")
DEPS_MANIFEST=false
case "$BASENAME" in
    pom.xml|build.gradle|build.gradle.kts|settings.gradle|settings.gradle.kts|\
    package.json|requirements.txt|pyproject.toml|setup.py|Pipfile|\
    Gemfile|Cargo.toml|go.mod|composer.json|mix.exs|pubspec.yaml|*.csproj|*.fsproj)
        DEPS_MANIFEST=true ;;
esac

# No es código → solo queda el gate de dependencias
if [ "$IS_CODE" = false ]; then
    if [ "$DEPS_MANIFEST" = true ] && [ ! -f "$MARKERS/agential-$SID-deps-approved" ]; then
        echo "DEPENDENCIA NUEVA: modificar $BASENAME requiere permiso explícito del usuario (regla dura del proyecto).

1. Decirle al usuario QUÉ dependencia, POR QUÉ, y qué alternativa existente se evaluó
2. Esperar su aprobación explícita en el chat
3. Recién entonces: touch $MARKERS/agential-$SID-deps-approved
4. Editar el manifest y luego: rm $MARKERS/agential-$SID-deps-approved (una aprobación = una edición)" >&2
        _log "deps-gate BLOQUEADO: $BASENAME"
        exit 2
    fi
    exit 0
fi

# === Parte 1: scope-guard (marcador por sesión, en el repo del archivo) ===
if [ ! -f "$MARKERS/agential-$SID-scope-guard-done" ]; then
    _log "BLOQUEADO — scope-guard no ejecutado (root=$PROJECT_ROOT)"
    echo "scope-guard __REDACTADO_AUTH__ antes de modificar codigo.

1. Analizar impacto del cambio
2. Revisar abstracciones existentes en .claude/architecture.md del repo
3. Comunicar el plan al usuario
4. Ejecutar: touch $MARKERS/agential-$SID-scope-guard-done

Recien ahi podes escribir codigo." >&2
    exit 2
fi

# === Parte 1b: gate de dependencias (manifests que además son código) ===
if [ "$DEPS_MANIFEST" = true ] && [ ! -f "$MARKERS/agential-$SID-deps-approved" ]; then
    echo "DEPENDENCIA NUEVA: modificar $BASENAME requiere permiso explícito del usuario (regla dura del proyecto).

1. Decirle al usuario QUÉ dependencia, POR QUÉ, y qué alternativa existente se evaluó
2. Esperar su aprobación explícita en el chat
3. Recién entonces: touch $MARKERS/agential-$SID-deps-approved
4. Editar el manifest y luego: rm $MARKERS/agential-$SID-deps-approved (una aprobación = una edición)" >&2
    _log "deps-gate BLOQUEADO: $BASENAME"
    exit 2
fi

# === Parte 1c: checks del trinquete (checks.yaml — retro-driven) ===
# Cada entrada existe porque un error verificado ya ocurrió (ver skills/retro).
# Se matchea el CONTENIDO que se está escribiendo (Write: content, Edit: new_string).
CHECKS="$PROJECT_ROOT/.claude/checks.yaml"
if [ -f "$CHECKS" ]; then
    NEW_CONTENT=$(echo "$INPUT" | jq -r '.tool_input.content // .tool_input.new_string // empty' 2>/dev/null)
    if [ -n "$NEW_CONTENT" ]; then
        while IFS='|' read -r pat scope reason; do
            [ -z "$pat" ] && continue
            pat=${pat//\"/}; pat=${pat//\'/}
            scope=${scope//\"/}; scope=${scope//\'/}
            if [ -n "$scope" ] && ! echo "$FILE_PATH" | grep -qE "$scope" 2>/dev/null; then
                continue
            fi
            if echo "$NEW_CONTENT" | grep -qE "$pat" 2>/dev/null; then
                echo "CHECK DEL TRINCHETE: el contenido viola un check verificado.
Motivo del check: ${reason:-ver checks.yaml}
Patrón: $pat
Cada check existe porque ese error YA ocurrió y se retro-alimentó (skills/retro).
Si es un falso positivo legítimo, pedile al usuario remover la entrada de
.claude/checks.yaml — no la saltes." >&2
                _log "trinquete BLOQUEADO: $pat"
                exit 2
            fi
        done < <(awk '
            /^ *- pattern:/ {pat=$0; sub(/^ *- pattern: */, "", pat)}
            /^ *mode:/ {mode=$0; sub(/^ *(- )?mode: */, "", mode)}
            /^ *scope:/ {scope=$0; sub(/^ *(- )?scope: */, "", scope)}
            /^ *reason:/ {reason=$0; sub(/^ *(- )?reason: */, "", reason);
                if (mode == "forbidden") printf "%s|%s|%s\n", pat, scope, reason}
        ' "$CHECKS")
    fi
fi

# === Parte 2: mock policy (solo archivos de test — recordatorio contextual) ===
if [ -f "$MANIFEST" ] && \
   echo "$FILE_PATH" | grep -qiE '(test_|_test\.|\.test\.|\.spec\.|/tests/)'; then

    MOCK_POLICY=$(grep 'mock_policy:' "$MANIFEST" 2>/dev/null | head -1 | awk '{print $2}' | tr -d '"')

    if [ "$MOCK_POLICY" = "restrict" ] || [ "$MOCK_POLICY" = "prohibit" ]; then
        FORBIDDEN=$(awk '/^  mock_forbidden:/{found=1; next} found && /^  [a-z]/{exit} found && /^    - /{gsub(/.*- /, ""); gsub(/ *#.*/, ""); printf "%s, ", $0}' "$MANIFEST" 2>/dev/null | sed 's/, $//')
        MSG="MOCK POLICY ($MOCK_POLICY): NO mockear: ${FORBIDDEN:-database, event_bus, internal_services, repositories}. Solo servicios externos."
        if command -v jq >/dev/null 2>&1; then
            jq -n --arg msg "$MSG" '{
                "hookSpecificOutput": {
                    "hookEventName": "PreToolUse",
                    "permissionDecision": "allow",
                    "additionalContext": $msg
                }
            }' 2>/dev/null
        else
            echo "$MSG" >&2
        fi
        _log "mock policy: $MOCK_POLICY (root=$PROJECT_ROOT)"
    fi
fi

exit 0
