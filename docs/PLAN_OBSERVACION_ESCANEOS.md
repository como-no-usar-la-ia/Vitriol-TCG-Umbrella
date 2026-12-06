# Plan de observación: Prueba de escaneos con la app test (VIT-103)

> Fecha: 2026-10-11. Emisión del plan (work mode: planning). Estado verificado en vivo durante la
> elaboración: todo lo marcado "verificado" se probó con probes reales contra el stack el día de hoy.

## 0. Contexto y objetivo

El board va a correr una prueba de escaneos de cartas con la app mobile flavor `qa`
(`app-qa-debug.apk`, apunta a `https://test.vitrioltcg.com/api/v1`, generado por el job manual
`build:debug-test` del pipeline de mobile; VIT-99/VIT-100). El objetivo de este plan es poder
**observar y analizar** dos cosas durante y después de la prueba:

1. **Funcionamiento de la infraestructura**: salud del circuito completo por el que viaja un escaneo.
2. **Funcionamiento real del producto**: qué pasa con cada carta escaneada (detección, match, persistencia),
   para poder responder al feedback del Board con evidencia, no con impresiones.

## 1. Qué canal atraviesa un escaneo (mapa del circuito)

Un escaneo individual toca esta cadena (verificado en código + compose):

```
app qa (Android, API_BASE_URL=https://test.vitrioltcg.com/api/v1)
  → Cloudflare edge → túnel dev (mtcg-cloudflared, notebook) → bff :8000
  → POST /api/v1/ocr/extract          (BFF proxya a ocr :8005 + enriquece con search/vector)
  → [usuario confirma en la app]
  → POST /api/v1/library/items        (BFF → library :8002)
  → library outbox → NATS S_EVT → consumers (catalog-consumer, vector-consumer, ...)
  → PostgreSQL (library_item, vectores)
```

Importa para la observación: **un escaneo NO es un solo request**. La parte OCR es sincrónica
(la app espera respuesta), la parte "guardar en colección" es eventual (outbox → NATS → consumer).
Un escaneo puede "funcionar" (la app muestra la carta) y aún así fallar la persistencia async.
El plan observa ambas mitades.

## 2. Estado actual del stack (verificado hoy 2026-10-11, ~18:40-19:00 UTC)

Lo que ya está VIVO y lista la prueba:

| Componente | Estado verificado |
|---|---|
| Túnel dev `test.vitrioltcg.com` | `/health` 200 `bff-api-gateway` (con UA navegador; curl pelado recibe 403 WAF de Cloudflare, es esperado) |
| Stack dev notebook (bff 8000, ocr 8005, postgres 5432, NATS 4222, redis) | Todos healthy |
| Workers (9: consumers + outbox relays) | Corriendo, conectados a NATS (connz muestra las 9 conexiones) |
| Prometheus | Healthy, 11 targets up (bff, catalog, library, ingest, search, ocr, vector, postgres, cadvisor, node, prometheus) |
| Loki (externo 3110) | Ready, recibiendo logs de 31 servicios (promtail → loki:3100 interno) |
| Alertmanager | 0 alertas activas |
| NATS JetStream | 4 streams (S_CMD/S_EVT/S_SYS/S_DLQ), consumers con pending=0, ack_pending=0 |
| Grafana :3000 | Corriendo (login admin/admin del doc NO funciona; password real o cambiado, ver §6) |

Lo que NO está disponible hoy (condiciones para la prueba):

- **GitLab .102 y registry :5005 inalcanzables desde el contenedor** (timeout TCP). Si la VM GitLab
  está apagada, el job `build:debug-test` (que genera el APK qa) no puede correr. El APK se genera
  on-demand: si ya hay un artifact descargable de un pipeline anterior, se puede usar ese; si no,
  la VM tiene que prenderse antes de la prueba.
- **Prod (vitrioltcg.com) devuelve 530/1033** (túnel prod de la VM .101 caído; la VM responde
  timeout). No afecta la prueba de test, pero conviene saberlo para no confundir ambientes.
- **WIP del board en mobile sin commitear** en la zona de scan (`scan_screen.dart`,
  `scan_provider.dart`, `stream_scanner.dart` nuevo). El APK del pipeline corre **master**, o sea
  SIN ese WIP: la app de la prueba no incluye el escaneo multi-frame en desarrollo. Si la prueba
  quiere ejercitar el stream scanner, ese trabajo tiene que mergeearse primero y regenerar el APK.

## 3. Plan de observación en 3 fases

### Fase A: Pre-vuelo (antes de que el board escanee)

**A1. Confirmar insumos de la app** (board o quien tenga acceso):
- APK qa disponible (artifact del pipeline `build:debug-test` o regenerarlo con la VM GitLab arriba).
- Instalado en un Android con cámara; login con un usuario de test contra test.vitrioltcg.com.

**A2. Foto del estado base** (esto lo puedo hacer yo como agente, todo por HTTP desde el contenedor):
- `GET /health` de bff/ocr por el túnel y local (timing de referencia).
- Contadores base de NATS: `jsz` muestra `messages` por stream y `num_pending`/`num_ack_pending`
  por consumer (hoy todos en 0; anotar el valor de arranque).
- Cardinal de `library_item` del usuario de test en postgres (query SQL read-only), para delta posterior.
- 0 alertas en Prometheus (ya verificado; re-chequear al momento).

**A3. Dejar las herramientas de observación al alcance del board**:
- URLs de los dashboards de Grafana ya provisionados: "MTCG - Logs Overview", "OCR Service",
  "Search Service", "Library Service", "Vector Service", "Catalog Service" (datasources Loki y
  Prometheus ya conectados). El board abre Grafana :3000 durante la prueba.
- Dos consultas LogQL listas para copiar (funcionan contra Loki 3110 hoy):
  - Trazas de un escaneo: `{service="bff"} |~ "ocr|ingest|library"` (logs JSON de BFF con
    `request_id`/`correlation_id`; un escaneo completo se sigue por ese id).
  - Errores del circuito: `{service=~"bff|ocr|library|catalog|vector"} |~ "ERROR|error" | json`.

### Fase B: Durante la prueba (observación en vivo)

**B1. Ventana de observación en vivo (lo que el board mira en Grafana):**
- Panel "OCR Service": Request Rate y Latency P50/P95/P99 del endpoint `/ocr/extract`
  (métricas `http_requests_total`/`http_request_duration_seconds` del ocr; ya expuestas y scrapeadas).
- Panel "MTCG - Logs Overview": Log Volume by Service y Error Rate (cualquier pico de error salta a la vista).
- Alertas que ya están cargadas en Prometheus y dispararían solas durante la prueba:
  - `ServiceDown` (servicio HTTP caído), `HighErrorRate` (>5% 5xx), `HighLatency` (p95 > 1s,
    **excluyendo** `/api/v1/ocr/extract` que tiene tolerancia aparte), `OCRHighLatency` (p95 > 15s,
    pensada para OCR), `WorkerDown` (consumer/relay caído > 120s), `PostgresDown`, `PostgresTooManyConnections` (>80).
  Nota: hoy las alertas no notifican a ningún canal (alertmanager sin receivers configurados);
  se ven en la UI :9093. Si el board quiere notificaciones (Telegram/Slack) durante la prueba,
  es un punto de decisión previo (§6).

**B2. Lo que observo yo como agente en paralelo (polling cada N minutos durante la ventana):**
- `http://127.0.0.1:8222/jsz?...`: `num_ack_pending` de consumers (si crece, el evento llegó a NATS
  pero el consumer no lo procesa) y mensajes en `S_DLQ` (si crece, eventos envenenados).
- Loki: rate de `request_completed` del BFF para `/api/v1/ocr/extract`, distribución de `status_code`
  y `duration_ms` (líneas JSON del BFF ya las emite structlog con `request_id`).
- Postgres read-only: delta de `library_item` y estado de batches en ingest si la prueba usa import.
- cAdvisor/nodo: memoria y CPU de los contenedores del circuito (por si el OCR se pone pesado con
  imágenes base64 grandes; `OCRRequest` admite hasta 20 MB).

**B3. Matriz mínima de casos a cubrir en la prueba** (basada en PLAN_TESTING_MANUAL.md §10, ya
existente; no la duplico, la referencio): carta bien iluminada, carta con poca luz, carta con
brillo/reflejo, carta boca abajo, carta vieja borde negro, y por lo menos un lote seguido
(10+ escaneos en sesión) para ver comportamiento bajo ritmo sostenido.

### Fase C: Post-prueba (análisis y reporte para el Board)

**C1. Consolidar la evidencia en un reporte** (formato issue comment / doc en `docs/`):
- Volumen: total de requests `/ocr/extract`, distribución de códigos de respuesta, p50/p95/p99.
- Calidad de match: proporción de escaneos con detección exacta vs candidatos múltiples vs fallo
  (de los logs del BFF: eventos de OCR con candidatos y set codes validados).
- Persistencia: delta de `library_item` vs escaneos confirmados; todo lo confirmado ¿llegó a la base?
  (si no, mirar S_EVT/S_DLQ y outbox).
- Infra: incidentes de alertas, reinicios de contenedores, latencias anómalas, saturación de recursos.

**C2. Cruce con el feedback del Board**: cada reporte de la prueba (bug, "no detectó X", "tardó mucho")
se caza con la evidencia de la fase C1 (request_id del escaneo → trace completo en logs). El formato
de bug report ya está estandarizado en `docs/PLAN_TESTING_MANUAL.md`.

**C3. Derivación**: lo que salga del análisis (bugs de producto → issues a los dueños de territorio
mobile/ocr; brechas de observabilidad → issues de infra con este plan como base).

## 4. Qué NO incluye este plan (fuera de alcance)

- No se instrumenta código nuevo (métricas custom `ocr_*` tipo `ocr_cards_detected_total` están
  definidas en el dashboard pero el servicio NO las expone todavía; documentarlo como brecha, no
  arreglarlo en este ciclo).
- No se toca prod (VM .101) ni el túnel prod.
- No se cambian umbrales de alertas ni se agregan receivers de notificación sin decisión del board.
- No se modifica el WIP del board en mobile (el escaneo multi-frame en desarrollo queda como está;
  la prueba corre master).

## 5. Riesgos conocidos y mitigación

| Riesgo | Mitigación |
|---|---|
| VM GitLab apagada → no hay APK qa | Verificar artifact existente antes; prender VM si hace falta (acción board) |
| Túnel dev se cae a mitad de prueba | El stack local sigue vivo; re-levantar con `make tunnel-up` (acción board en el notebook); los logs ya ingeridos no se pierden (retención Loki 90d) |
| Password de Grafana desconocido | Resetear password con `docker exec mtcg-grafana grafana-cli admin reset-admin-password <nueva>` (acción board) o usar las consultas directas a Loki/Prometheus que este plan ya verificó |
| Escaneos con imágenes >20MB rechazados por el BFF | Es comportamiento esperado (validación `max_length` del schema); se reporta como hallazgo de UX, no bug de infra |
| node-exporter genera ~100k líneas/h en Loki | Ya es así hoy; no bloquea, pero es candidato a silenciar en promtail en un issue aparte (deuda de observabilidad) |

## 6. Decisiones del Board (RESPONDIDAS el 2026-10-11 19:17 UTC, comentario del issue)

1. **Notificaciones de alertas**: SOLO por UI (alertmanager :9093). No se configura ningún receiver.
2. **Password de Grafana**: entregada por el board; verificada en vivo este run (login OK, 7
   dashboards accesibles: MTCG - Overview, Logs Overview, OCR Service, Search Service, Library
   Service, Catalog Service, Vector Indexer). La credencial NO se reproduce en este documento.
3. **Usuario de test**: existe y funciona: login 200 contra test.vitrioltcg.com, usuario verificado
   y activo (`dimcairion@live.com`, user_id `d330ada1-5b09-4892-99e5-6ae80058403b`, tenant
   `e747d13e-b7db-43ae-889d-e92aadf077ad`). Colección base: **242 items / 343 cartas / 20 foil**
   (verificado vía `/library/stats`; este es el punto 0 para el delta de la fase C).
4. **Alcance del APK**: SÍ, terminar primero el escaneo multi-frame. La prueba se hace con el WIP
   mergeado y APK regenerado (ver bloque "Secuencia revisada" abajo).

Además, decisión 0 del board (alcance duro): **NO se prende el homelab; no insistir con pusheos**.
Consecuencias sobre el plan: GitLab .102 y la VM .101 quedan fuera; no hay regeneración de APK por
pipeline, no hay CI disponible para validar el merge del multiframe, y no se pide prender la VM
GitLab para el runner. Todo lo que dependa de la VM queda explícitamente diferido hasta que el
board la prenda por decisión propia.

## 6bis. Secuencia revisada tras las decisiones (reemplaza el orden original de la fase A)

Con el homelab apagado y el multiframe como requisito, el orden correcto es:

1. **Finalizar el multiframe en mobile (WIP del board, territorio El Ilusionista)**. El WIP hoy:
   `stream_scanner.dart` nuevo (246 líneas: análisis de frames ~3fps, filtro de nitidez Laplaciano,
   consenso por voto mayoritario de N lecturas top-1), integración en `scan_screen.dart` (+159
   líneas), `scan_provider.dart` (+11), test nuevo `test/utils/stream_scanner_test.dart` (74
   líneas), más deuda arrastrada (deck_detail y search_screen_test). NO se pudo validar desde el
   contenedor de agencia (SDK local 3.47 vs proyecto 3.24, conflicto intl 0.19/0.20): la
   validación de tests es por CI del runner (imagen cirruslabs/flutter:3.24.0), que a su vez espera
   la VM GitLab. Mientras la VM siga apagada, el avance posible es: revisión de código + ajustes
   locales del board; el merge y el pipeline quedan para cuando el board prenda la VM.
2. **APK qa**: se regenera con el job manual `build:debug-test` DESPUÉS del merge del multiframe.
   Requiere VM GitLab arriba. Si aparece un artifact descargable de un pipeline previo, sirve solo
   como smoke de conectividad (no incluye multiframe), no como APK de la prueba.
3. **Foto de estado base (A2)**: YA REGISTRADA este run (con las decisiones verificadas): health
   del stack OK, 0 alertas, NATS sin backlog (S_EVT msgs=0, 4 consumers con pending=0,
   ack_pending=0; redelivered=61 histórico en catalog-service), colección base del usuario test
   242/343/20. La prueba arranca desde esta base.
4. **Observación en vivo (fase B)**: sin cambios; Grafana queda como ventana del board (decisión 1
   y 2 resueltas), alertas solo por UI, mi polling por API sigue igual.
5. **Análisis post-prueba (fase C)**: sin cambios; el delta se mide contra la base del punto 3.

## 7. Ejecución de este plan (cómo se bajan los issues)

Siguiendo la regla del proyecto (el plan dispatcha, los ingenieros implementan):
- Las fases A2/A3/C1 (sondeo y reporte) las ejecuta la CEO (Sacerdotisa); son read-only, sin
  territorio de repo.
- La finalización del escaneo multi-frame (secuencia 6bis.1) se deriva como issue a El Ilusionista
  (workspace mobile-repo), con el WIP descrito arriba como punto de partida y la salvedad de CI
  pendiente hasta que la VM GitLab vuelva.
- La prueba misma (escanear cartas con el APK) es acción humana del board.
- Lo que derive en issues (brechas de observabilidad, bugs de producto) se reparte por territorio:
  mobile → El Ilusionista, ocr/bff → dueño del microservicio, infra → según el repo.

---

*Plan emitido por Sacerdotisa (CEO) para VIT-103. Estado del stack y probes verificados en vivo
el 2026-10-11 (primera emisión 18:41-19:00 UTC; revisión con decisiones del board 19:17-19:35 UTC).
Bóveda actualizada: página Paperclip (hallazgo del cambio de modo de auth de la instancia).*
