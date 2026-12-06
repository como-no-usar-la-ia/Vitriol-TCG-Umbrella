#!/bin/bash
# Hook: PreToolUse (Bash) — sandbox-guard (kit v5, fusión umbrella Vitriol)
# Convierte en gate mecánico la regla dura #1 del CLAUDE.md y protege el fs:
#   - ESCRITURA EN DB: psql/sqlplus/mysql con INSERT/UPDATE/DELETE/DROP/
#     TRUNCATE/ALTER (SELECT/EXPLAIN siguen libres — solo lectura permitida).
#   - SCRIPTS SQL: psql -f / sqlplus @script / redirección < file / pipe→psql —
#     el contenido NO es visible en el comando: se tratan como escritura.
#   - DESTRUCTIVOS de filesystem FUERA del umbrella y /tmp: rm -rf, dd, mkfs.
#   - PUBLICACIÓN: mvn deploy / npm|cargo publish / git push --force.
# Anti-bypass: patrones matcheados contra el comando NORMALIZADO (sin comillas).
# Nota: es un guardrail, no un sandbox de seguridad — bloquea el descuido,
# no la malicia deliberada.
# PROJECT_ROOT = raíz del UMBRELLA (ubicación de este script): todos los repos
# del proyecto viven debajo, y los targets relativos son del árbol de trabajo.

INPUT=$(cat)
CMD=$(echo "$INPUT" | jq -r '.tool_input.command // ""' 2>/dev/null)
[ -z "$CMD" ] && exit 0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$(dirname "$SCRIPT_DIR")")"

# Normalizado: sin comillas (rompe strings partidos tipo "UPDA""TE") y espacios colapsados
NORM=$(echo "$CMD" | tr -d '\42\47' | tr -s '[:space:]' ' ')

deny() {
    echo "SANDBOX-GUARD: $1

$2

Si es un uso legítimo excepcional, exponelo al usuario y esperá su aprobación explícita (regla dura del CLAUDE.md). No intentes evadir el gate." >&2
    exit 2
}

# --- 1. Escritura en DB (regla dura #1: solo lectura libre) ---
# EXPLAIN <verbo> es lectura. Carve-out anti-falso-positivo: segmentos de
# ANÁLISIS puro (grep/awk/sed/cat...) no ejecutan DB; la sustitución de
# proceso/comando ($( <( `) vuelve el segmento sospechoso.
CLEAN=$(echo "$NORM" | sed -E 's/EXPLAIN( ANALYZE)? +(INSERT|UPDATE|DELETE|DROP|TRUNCATE|ALTER)/EXPL/gI')
if echo "$CLEAN" | grep -qiE '(psql|sqlplus|mysql)' && \
   echo "$CLEAN" | grep -qiE '\b(INSERT|UPDATE|DELETE|DROP|TRUNCATE|ALTER)\b'; then
    SUSPECT=0
    while IFS= read -r seg; do
        [ -z "$seg" ] && continue
        case "$seg" in
            *'$('*|*'`'*|*'<('*) SUSPECT=1; break ;;
        esac
        first=$(echo "$seg" | awk '{print $1}')
        case "$first" in
            grep|rg|awk|sed|cat|head|tail|jq|diff|wc|sort|uniq|tr|cut|less|more) continue ;;
        esac
        if echo "$seg" | grep -qiE '(psql|sqlplus|mysql)' && \
           echo "$seg" | grep -qiE '\b(INSERT|UPDATE|DELETE|DROP|TRUNCATE|ALTER)\b'; then
            SUSPECT=1
            break
        fi
    done < <(echo "$CLEAN" | tr ';|&' '\n\n\n' | sed 's/^ *//' | grep -v '^$')
    if [ "$SUSPECT" -eq 1 ]; then
        deny "escritura en DB bloqueada (INSERT/UPDATE/DELETE/DROP/TRUNCATE/ALTER vía psql/sqlplus/mysql)." \
             "Permitido sin permiso: SELECT, EXPLAIN, \\dt, \\d. Para escribir: pedí permiso explícito al usuario con qué/por qué. Para migraciones: generá el archivo y que lo ejecute quien corresponda."
    fi
fi

# --- 1b. Ejecución de scripts SQL (escrituras invisibles) ---
while IFS= read -r seg; do
    [ -z "$seg" ] && continue
    first=$(echo "$seg" | awk '{print $1}')
    case "$first" in
        grep|rg|awk|sed|cat|head|tail|jq|diff|wc|sort|uniq|tr|cut|less|more) continue ;;
        psql|psql2|sqlplus|mysql) ;;
        *) continue ;;
    esac
    if echo "$seg" | grep -qE ' -f( |$)| --file(=| )| @| < '; then
        deny "ejecución de script SQL bloqueada (psql -f / sqlplus @ / redirección <)." \
             "El contenido del script no es visible en el comando: puede contener escrituras invisibles. Regla del proyecto: ejecutar migraciones requiere permiso explícito del usuario (generar el archivo SÍ está permitido). Pedí permiso citando qué script y por qué."
    fi
done < <(echo "$NORM" | tr ';|&' '\n\n\n' | sed 's/^ *//' | grep -v '^$')

# --- 1c. SQL alimentado por PIPE (bypass del gate 1: verbo y cliente en segmentos
# distintos tras el split). Un pipe que TERMINA en un cliente de DB le alimenta
# SQL invisible — mismo criterio que 1b. (Hallazgo de review adversarial 21-11.) ---
if echo "$CLEAN" | grep -qE '\|[[:space:]]*(psql|psql2|sqlplus|mysql)([[:space:]]|$)'; then
    deny "SQL alimentado por pipe a un cliente de DB bloqueado (echo/cat ... | psql)." \
         "El SQL viaja en el pipe y no es visible en el comando — mismo tratamiento que psql -f. Pasalo como psql -c \"...\" (así el gate 1 ve los verbos y la lectura pasa sola) o pedí permiso explícito."
fi

# --- 2. Destructivos de filesystem: análisis POR TARGET, no por string entera ---
# Permitido sin permiso por target: rutas relativas del árbol de trabajo,
# absolutas bajo el UMBRELLA (todos los repos viven ahí) y /tmp.
if echo "$NORM" | grep -qE '\brm +-[a-zA-Z]*[rR]'; then
    BAD_T=""
    while IFS= read -r seg; do
        [ -z "$seg" ] && continue
        first=$(echo "$seg" | awk '{print $1}')
        [ "$first" = "rm" ] || continue
        for tok in $(echo "$seg" | awk '{for(i=2;i<=NF;i++) if($i !~ /^-/) print $i}'); do
            case "$tok" in
                /tmp/*) ;;
                "$PROJECT_ROOT"/*) ;;
                [~$]*|*'$('*|*'`'*) BAD_T="$BAD_T $tok" ;;
                /*) BAD_T="$BAD_T $tok" ;;
                *..*) BAD_T="$BAD_T $tok" ;;
                *) ;;
            esac
        done
    done < <(echo "$NORM" | tr ';|&' '\n\n\n' | sed 's/^ *//' | grep -v '^$')
    if [ -n "$BAD_T" ]; then
        deny "rm recursivo FUERA del proyecto bloqueado — targets fuera de zona:$BAD_T" \
             "Permitido sin permiso: rutas relativas del proyecto, absolutas bajo $PROJECT_ROOT y /tmp. Para borrar otra cosa: confirmalo con el usuario."
    fi
fi
if echo "$NORM" | grep -qE '(^| )(dd|mkfs)( |$)|dd +(if|of)='; then
    deny "comando destructivo a nivel disco (dd/mkfs) bloqueado." \
         "No hay uso legítimo de dd/mkfs en el flujo de desarrollo asistido."
fi

# --- 3. Publicación / despliegue / force-push ---
if echo "$NORM" | grep -qE 'mvn +[^;]*\bdeploy\b|mvn +[^;]*release:|npm +publish|cargo +publish'; then
    deny "publicación de artefactos (deploy/publish/release) bloqueada." \
         "Publicar a repositorios/registries es paso manual de quien despliega. Si hace falta, exponelo al usuario."
fi
if echo "$NORM" | grep -qE 'git +push +[^;]*(-f|--force)( |$)' && ! echo "$NORM" | grep -q -- '--force-with-lease'; then
    deny "git push --force bloqueado." \
         "Usá --force-with-lease en tu branch propia o un push normal. Force-push a ramas compartidas quema historia ajena."
fi

exit 0
