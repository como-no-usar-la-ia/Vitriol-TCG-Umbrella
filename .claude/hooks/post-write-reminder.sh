#!/bin/bash
# Hook: PostToolUse (Write|Edit) (kit v5, fusión umbrella Vitriol)
# Recuerda el ciclo post-chunk (Nyquist sampling) tras modificar código.
# Solo dispara una vez por prompt para no ser repetitivo.
# PROJECT_ROOT por FILE_PATH-walk (mismo criterio que pre-write: el marcador
# vive en el repo del archivo escrito, no en el de la sesión).

INPUT=$(cat)
FILE_PATH=$(echo "$INPUT" | jq -r '.tool_input.file_path // ""' 2>/dev/null)
SID=$(echo "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
[ -z "$SID" ] && SID="${CLAUDE_CODE_SESSION_ID:-default}"

if [ -z "$FILE_PATH" ]; then
    exit 0
fi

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
FILE_DIR="$(dirname "$FILE_PATH")"
if [ -d "$FILE_DIR" ]; then
    PROJECT_ROOT="$(resolve_root_by_walk "$FILE_DIR")" || true
fi
[ -z "$PROJECT_ROOT" ] && PROJECT_ROOT="$UMBRELLA_ROOT"

MARKERS="$PROJECT_ROOT/.claude/markers"

REMINDER_FLAG="$MARKERS/agential-$SID-post-write-reminded"
if [ -f "$REMINDER_FLAG" ]; then
    exit 0
fi

MANIFEST="$PROJECT_ROOT/.claude/manifest.yaml"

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

if [ "$IS_CODE" = false ]; then
    exit 0
fi

mkdir -p "$MARKERS" 2>/dev/null
touch "$REMINDER_FLAG"

MSG="Ciclo post-chunk (ejecutar antes de continuar):
  1. /pre-validate  — typecheck + lint + boundaries + cobertura (<10s)
  2. /test-sample   — tests del modulo afectado (PASS / FAIL / VACIO)
  3. /contract-check — solo si tocaste contratos o interfaces compartidas
  4. /security-check — si tocaste auth, SQL, secrets o configuración de red
Al terminar TODOS los chunks: /integration-gate y /spec-review antes del commit"

jq -n --arg msg "$MSG" '{
    "hookSpecificOutput": {
        "hookEventName": "PostToolUse",
        "additionalContext": $msg
    }
}' 2>/dev/null

exit 0
