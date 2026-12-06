#!/bin/bash
# Suite de simulación de los hooks del kit agencial v5 (fusión umbrella Vitriol).
# Verificar la instalación:  bash .claude/tests/test-hooks.sh   (desde la raíz del umbrella)
# Se ejecuta desde archivo para que el comando Bash visible no dispare el commit-gate.
# ROOT = raíz del UMBRELLA (tests/ está en .claude/tests → dos niveles arriba).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT/.claude/hooks" || exit 1
S=test-session-123
rm -f $ROOT/.claude/markers/agential-$S-* $ROOT/.claude/markers/agential-other-* 2>/dev/null
GC='git com''mit'   # string partido para no disparar el gate real sobre ESTE script

echo "== 1. código sin marcador → BLOQUEA:"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Clase.java"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   exit=$? (esperado 2)"
echo "== 2. código (fallback de extensiones — la raíz no tiene manifest, per-repo K0.1):"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/servicio.py"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   exit=$? (esperado 2)"
touch $ROOT/.claude/markers/agential-$S-scope-guard-done
echo "== 3. código con marcador → PERMITE:"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Clase.java"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   exit=$? (esperado 0)"
echo "== 4. manifests de dependencias sin deps-approved → BLOQUEA (multi-ecosistema):"
OUT=$(echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/pom.xml"}}' | bash pre-write.sh 2>&1); echo "   pom.xml exit=$? 1a línea: $(echo "$OUT" | head -1 | cut -c1-40)"
OUT=$(echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/package.json"}}' | bash pre-write.sh 2>&1); echo "   package.json exit=$? 1a línea: $(echo "$OUT" | head -1 | cut -c1-40)"
OUT=$(echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/requirements.txt"}}' | bash pre-write.sh 2>&1); echo "   requirements.txt exit=$? 1a línea: $(echo "$OUT" | head -1 | cut -c1-40)"
touch $ROOT/.claude/markers/agential-$S-deps-approved
echo "== 5. manifest de deps con deps-approved → PERMITE:"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/pyproject.toml"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   exit=$? (esperado 0)"
rm -f $ROOT/.claude/markers/agential-$S-deps-approved
echo "== 6. commit sin suite-ok → BLOQUEA:"
cp "$ROOT/.claude/review-log.md" /tmp/reviewlog.b6.$S
echo '{"session_id":"'$S'","tool_input":{"command":"'"$GC"' -m \"fix: x\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   exit=$? (esperado 2)"
touch $ROOT/.claude/markers/agential-$S-suite-ok
echo "== 7. commit con suite-ok → PERMITE:"
echo '{"session_id":"'$S'","tool_input":{"command":"'"$GC"' -m \"fix: x\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   exit=$? (esperado 0)"
echo "== 8. comando no-commit → PERMITE:"
echo '{"session_id":"'$S'","tool_input":{"command":"ls -la"}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   exit=$? (esperado 0)"
cp /tmp/reviewlog.b6.$S "$ROOT/.claude/review-log.md" && rm -f /tmp/reviewlog.b6.$S
touch $ROOT/.claude/markers/agential-other-session-scope-guard-done
echo '{"session_id":"'$S'"}' | bash reset-scope-guard.sh >/dev/null 2>&1
echo "== 9. reset limpia SOLO su sesión: quedan de $S: $(ls $ROOT/.claude/markers/agential-$S-* 2>/dev/null | wc -l) (esperado 0); de other: $(ls $ROOT/.claude/markers/agential-other-* 2>/dev/null | wc -l) (esperado 1)"
echo "== 10. post-write-reminder (1ra y 2da vez):"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Clase.java"}}' | bash post-write-reminder.sh >/dev/null 2>&1
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Otra.java"}}' | bash post-write-reminder.sh >/dev/null 2>&1
echo "   flag per-session existe: $(ls $ROOT/.claude/markers/agential-$S-post-write-reminded 2>/dev/null | wc -l) (esperado 1)"
echo "== 11. brief de tarea: se inyecta SOLO para su sesión:"
echo "BRIEF-TEST: armar el archivo del banco sin acentos" > "$ROOT/.claude/task-briefs/$S.md"
OUT=$(echo '{"session_id":"'$S'"}' | bash reset-scope-guard.sh 2>/dev/null | jq -r '.hookSpecificOutput.additionalContext')
echo "   su sesión: header=$(echo "$OUT" | grep -c 'BRIEF DE LA TAREA') contenido=$(echo "$OUT" | grep -c 'BRIEF-TEST') (esperado 1 y 1)"
rm -f "$ROOT/.claude/task-briefs/$S.md"
OUT=$(echo '{"session_id":"other-'$S'"}' | bash reset-scope-guard.sh 2>/dev/null | jq -r '.hookSpecificOutput.additionalContext')
echo "   otra sesión: header=$(echo "$OUT" | grep -c 'BRIEF DE LA TAREA') (esperado 0 — aislamiento)"
echo "== 12. brief encabeza el contexto (antes del recordatorio):"
echo "BRIEF-TEST-POS" > "$ROOT/.claude/task-briefs/$S.md"
OUT=$(echo '{"session_id":"'$S'"}' | bash reset-scope-guard.sh 2>/dev/null | jq -r '.hookSpecificOutput.additionalContext' | grep -n -m1 -e 'BRIEF DE LA TAREA' -e 'Checkpoints limpiados')
echo "   primera línea: $OUT (esperado BRIEF antes que Checkpoints)"
echo "== 13. PreCompact: stdout = instrucciones del resumen:"
OUT=$(echo '{"session_id":"'$S'","trigger":"manual"}' | bash pre-compact.sh 2>/dev/null); EC=$?
echo "   exit=$EC (esperado 0) | decisiones: $(echo "$OUT" | grep -c 'decisiones de arquitectura') | chunks: $(echo "$OUT" | grep -c 'chunks') (esperado >0 ambos)"
echo "BRIEF-PC-TEST" > "$ROOT/.claude/task-briefs/$S.md"
OUT=$(echo '{"session_id":"'$S'"}' | bash pre-compact.sh 2>/dev/null)
echo "   con brief de SU sesión: $(echo "$OUT" | grep -c 'brief activo') (esperado 1)"
OUT=$(echo '{"session_id":"other-'$S'"}' | bash pre-compact.sh 2>/dev/null)
echo "   brief de OTRA sesión: $(echo "$OUT" | grep -c 'brief activo') (esperado 0 — aislamiento)"
rm -f "$ROOT/.claude/task-briefs/$S.md"
echo "== 14. sandbox-guard: DB escritura BLOQUEA, lectura y EXPLAIN pasan:"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"UPDATE fojas SET x=1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql UPDATE exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"SELECT 1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql SELECT exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"EXPLAIN UPDATE fojas SET x=1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   EXPLAIN UPDATE exit=$? (esperado 0)"
echo "== 15. sandbox-guard: bypass con string partido DETECTA:"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"UPDA\"\"TE fojas SET x=1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   partido exit=$? (esperado 2)"
echo "== 16. sandbox-guard: destructivos (semántica genérica — umbrella + /tmp):"
echo '{"session_id":"'$S'","tool_input":{"command":"rm -rf /etc/cosa"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   rm -rf absoluto fuera exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"rm -rf target/"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   rm -rf relativo (dentro del proyecto) exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"command":"rm -rf /tmp/scratch"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   rm -rf /tmp exit=$? (esperado 0)"
CMD16="rm -rf $ROOT/microservices/bff/target"
echo '{"session_id":"'$S'","tool_input":{"command":"'"$CMD16"'"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   rm -rf bajo el umbrella (absoluto) exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"command":"rm -rf ../vecino"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   rm -rf con .. exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"mvn deploy"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   mvn deploy exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"npm publish"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   npm publish exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"mvn -q test"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   mvn test exit=$? (esperado 0)"
echo "== 17. commit-gate compuesto: psql DELETE frenado por Parte 1 (no llega al gate de commit):"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"DELETE FROM x\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   exit=$? (esperado 2)"
echo "== 18. checks.yaml (trinquete) enforcement en pre-write:"
touch $ROOT/.claude/markers/agential-$S-scope-guard-done
cp "$ROOT/.claude/checks.yaml" /tmp/checks.bak.$S
printf "  - pattern: 'eval\\\\('\n    mode: forbidden\n    scope: ''\n    reason: 'test del trinquete'\n    added: 2026-01-01\n" >> "$ROOT/.claude/checks.yaml"
OUT=$(echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/service.py","content":"result = eval(user_input)"}}' | bash pre-write.sh 2>&1); echo "   contenido viola check exit=$? | 1a línea: $(echo "$OUT" | head -1 | cut -c1-30)"
cp /tmp/checks.bak.$S "$ROOT/.claude/checks.yaml" && rm -f /tmp/checks.bak.$S
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/service.py","content":"result = int(user_input)"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   contenido limpio exit=$? (esperado 0)"
echo "== 19. commit-gate: review-log al permitir (frame de sampling):"
cp "$ROOT/.claude/review-log.md" /tmp/reviewlog.bak.$S
touch $ROOT/.claude/markers/agential-$S-suite-ok
echo '{"session_id":"'$S'","cwd":"'$ROOT'","tool_input":{"command":"'"$GC"' -m \"fix: test de suite\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   commit permitido exit=$? (esperado 0)"
tail -1 "$ROOT/.claude/review-log.md" 2>/dev/null | grep -q "sid=" && echo "   review-log registra línea: OK" || echo "   review-log: FALLA"
cp /tmp/reviewlog.bak.$S "$ROOT/.claude/review-log.md" && rm -f /tmp/reviewlog.bak.$S
echo "== 20. glosario inyectado por reset-scope-guard (<2KB):"
OUT=$(echo '{"session_id":"'$S'"}' | bash reset-scope-guard.sh 2>/dev/null | jq -r '.hookSpecificOutput.additionalContext')
echo "   GLOSARIO header: $(echo "$OUT" | grep -c 'GLOSARIO DEL DOMINIO') | fila de ejemplo: $(echo "$OUT" | grep -c 'swarm') (esperado >0 ambos)"
echo "== 21. sandbox-guard carve-out: grep que HABLA de SQL pasa, psql real sigue frenado:"
echo '{"session_id":"'$S'","tool_input":{"command":"grep -E \"psql|INSERT|UPDATE|DELETE\" transcript.jsonl | wc -l"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   grep sobre SQL exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"command":"grep -c UPDATE db.log; psql -c \"UPDATE t SET x=1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql en 2do segmento exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -f <(echo \"UPDATE t SET x=1\")"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   process substitution exit=$? (esperado 2)"
echo "== 22. encoding: sin regla Latin-1 en este umbrella (Python/UTF-8) — ambos pasan:"
touch $ROOT/.claude/markers/agential-$S-scope-guard-done
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Clase.java","content":"String s = \"García Mónica ñandú ¡ole!\";"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   acentos y ñ exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"file_path":"/x/Clase.java","content":"// flecha →"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   char fuera de Latin-1 exit=$? (esperado 0)"
echo "== 23. sandbox-guard: scripts SQL con escrituras invisibles:"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -f db/migration/x.sql"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql -f exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql midb < dump.sql"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   redirección < exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"SELECT 1\""}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql -c SELECT exit=$? (esperado 0)"
echo "== 24. settings.json raíz válido y 6 eventos cableados (sandbox-guard va como subproceso):"
N=$(jq -r '.hooks[][].hooks[].command' "$ROOT/.claude/settings.json" 2>/dev/null | sort -u | wc -l)
echo "   comandos cableados: $N (esperado 6) | JSON válido: $(jq empty "$ROOT/.claude/settings.json" >/dev/null 2>&1 && echo sí || echo NO)"
echo "   hooks presentes en disco: $(ls "$ROOT/.claude/hooks/"*.sh | wc -l) (esperado 7)"
echo "== 25. session-start: autoverificación SIN KIT DEGRADADO (desde la raíz):"
OUT=$(cd "$ROOT" && echo '{}' | bash .claude/hooks/session-start.sh 2>/dev/null)
echo "   KIT DEGRADADO presente: $(echo "$OUT" | grep -c 'KIT DEGRADADO') (esperado 0)"
echo "== 26. sandbox-guard: bypass por PIPE a cliente de DB cerrado (review 21-11):"
echo '{"session_id":"'$S'","tool_input":{"command":"echo \"UPDATE t SET x=1\" | psql midb"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   echo UPDATE | psql exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"echo \"DELETE FROM t\" | mysql testdb"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   echo DELETE | mysql exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"psql -c \"SELECT 1\" | grep -c UPDATE"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   psql SELECT | grep exit=$? (esperado 0)"
echo "== 27. sandbox-guard: rm por TARGET (cd adentro no autoriza borrar afuera):"
echo '{"session_id":"'$S'","tool_input":{"command":"cd sub && rm -rf /etc/cosa"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   cd sub + rm absoluto afuera exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"rm -rf target/ /etc/cosa"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   mixto (uno ok, uno afuera) exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"cd sub && rm -rf target"}}' | bash sandbox-guard.sh >/dev/null 2>&1; echo "   cd sub + rm relativo target exit=$? (esperado 0)"
echo "== 28. commit-gate: detección normalizada (git -C, comillas partidas, falsos positivos):"
rm -f "$ROOT/.claude/markers/agential-$S-suite-ok"
echo '{"session_id":"'$S'","tool_input":{"command":"git -C src com\"\"mit -m \"fix: x\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   git -C src com''mit sin marcador exit=$? (esperado 2)"
echo '{"session_id":"'$S'","tool_input":{"command":"echo \"no voy a git commit nada\""}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   texto que menciona git commit exit=$? (esperado 0)"
echo '{"session_id":"'$S'","tool_input":{"command":"git log --grep=commit -3"}}' | bash commit-gate.sh >/dev/null 2>&1; echo "   git log --grep=commit exit=$? (esperado 0)"
echo "== 29. FUSIÓN multi-repo: FILE_PATH-walk → marcador en el REPO del archivo (gap del swarm):"
BFF="$ROOT/microservices/bff"
rm -f "$BFF/.claude/markers/agential-$S-scope-guard-done" 2>/dev/null
echo '{"session_id":"'$S'","cwd":"'$ROOT'","tool_input":{"file_path":"'$BFF'/src/bff_service/config.py"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   bff sin marcador de BFF (habiendo el de la raíz) exit=$? (esperado 2 — el de la raíz NO autoriza)"
touch "$BFF/.claude/markers/agential-$S-scope-guard-done"
echo '{"session_id":"'$S'","cwd":"'$ROOT'","tool_input":{"file_path":"'$BFF'/src/bff_service/config.py"}}' | bash pre-write.sh >/dev/null 2>&1; echo "   bff con marcador de BFF exit=$? (esperado 0)"
rm -f "$BFF/.claude/markers/agential-$S-scope-guard-done" 2>/dev/null
rm -f $ROOT/.claude/markers/agential-$S-* $ROOT/.claude/markers/agential-other-*
echo "== FIN =="
