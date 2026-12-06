# Auditoría de Tests — OCR Service

**Fecha:** 2026-04-01 → actualizado 2026-04-02
**Estado actual:** 226 tests recolectados 226 passed, 0 skipped (146s)
**Nota:** Todos los gaps del audit implementados. Ver historial de cambios abajo.

---

## Fortalezas

1. **Naming convention correcta** — `test_<acción>_<escenario>` consistente en toda la suite.
2. **Cobertura excelente de `_parse_set_info`** — 18+ tests cubriendo MTG patterns, texto concatenado, números sucios, falsos positivos españoles (UNO/TU/SU), artistas pegados (ENDANSCOTT), Pattern 3/3b footer language, Y→V, Pattern 5b.
3. **Detección de idioma bien cubierta** — 16 tests para es/fr/de/it/pt/ja/ko/ru + edge cases de español sin tildes (Tesseract pierde acentos).
4. **Framework de fotos reales bien diseñado** — Auto-descubrimiento en `tests/test_cards/`, parametrizado, fuzzy matching, categorías con umbrales diferenciados.
5. **Docstrings de calidad** — Explican el POR QUÉ (bug real, escenario de producción), no el QUÉ.
6. **Tests de regresión contra bugs reales** — `clean_for_set` (dígitos corrompidos), PSM 6 vs 7 (cámara real), "Coast3O4" (retro-frame), "MOl24" → 124.

---

## Problemas Críticos — RESUELTOS

| # | Problema | Estado |
|---|---------|--------|
| 1 | `good/` vacío — framework de fotos reales muerto | ✅ `tests/test_cards/good/` tiene 12 imágenes |
| 2 | `_extract_multi_region` sin tests | ✅ `TestExtractMultiRegion` (7 tests: texto+set_info, clean_for_set, crop adaptativo, footer_language, top vacío, dimensions, game param) |
| 3 | `_enhance_image` sin tests | ✅ `TestEnhanceImage` (4 tests: resize grande, sin resize pequeña, BGR 3-channel, grayscale→BGR) |
| 4 | `_build_footer_text` sin tests | ✅ `TestBuildFooterText` (6 tests: solo footer, separación oracle/footer, sin bbox→None, vacío→None, candidato único, threshold mínimo 50px) |

---

## Problemas Altos — RESUELTOS

| # | Problema | Estado |
|---|---------|--------|
| 5 | Tests de Lairen fuera de lugar en `test_routes.py` | ✅ `TestCleanTextLairenFixes` y `TestLairenAutoDetection` están en `test_processor.py` |
| 6 | `_ocr_tesseract_multiline` sin test | ✅ `TestOCRTesseractMultiline` (2 tests: PSM 6 config + bbox) |
| 7 | `_run_ocr` sin test — fallback dual-engine | ✅ `TestRunOCR` (4 tests: RapidOCR primario, fallback Tesseract top, fallback Tesseract bottom, ambos fallan) |
| 8 | `_pre_clean_digit_tokens` sin test | ✅ `TestPreCleanDigitTokens` (5 tests) |
| 9 | `_is_valid_set_candidate` sin test directo | ✅ `TestIsValidSetCandidate` (6 tests) |
| 10 | `_crop_region` sin test | ✅ `TestCropRegion` (3 tests: top/bottom/full) |
| 11 | Pattern 3/3b/Y→V/5b sin cobertura | ✅ 4 tests en `TestParseSetInfo` |

## Problemas Medios — RESUELTOS

| # | Problema | Estado |
|---|---------|--------|
| 12 | 413 no testeado en routes | ✅ `TestImageSizeLimit` |
| 13 | Parámetro `game` no testeado | ✅ `TestGameParameter` (lairen + mtg) |
| 14 | `\1` en tests alemanes | ✅ Reescritos con "Blitz", "Drache", "Feuer" |
| 15 | Fixture `processor` duplicada | ✅ En `conftest.py`, sin duplicados |
| 16 | `_normalize_collector_number` no parametrizado | ✅ `@pytest.mark.parametrize` con 9+1 casos |
| 17 | `import cv2` al final del archivo | ✅ Movido al top (línea 7) |
| 18 | Assertion condicional en `test_footer_language_preferred_over_heuristic` | ✅ Assertion directa e incondicional |

---

## Cobertura por Método

| Método | Tests directos | Estado |
|--------|:-:|---|
| `_clean_text` | 4 | OK |
| `_parse_ocr_result` | 4 | OK |
| `_select_best_candidate` | 2 | OK |
| `_parse_set_info` | 18+ | Excelente |
| `_normalize_collector_number` | 10 (parametrizado) | Excelente |
| `_detect_language` | 16 | Excelente |
| `_detect_card_region` | 3 | OK |
| `_preprocess` | 3 | OK |
| `_ocr_tesseract` | 2 | OK |
| `_ocr_tesseract_multiline` | 2 | OK |
| `_extract_set_codes_from_concatenated` | 1 | Mínimo |
| `extract_text` (async) | 5 | OK (vía integration) |
| `_extract_multi_region` | 7 | Excelente |
| `_enhance_image` | 4 | OK |
| `_build_footer_text` | 6 | Excelente |
| `_crop_region` | 3 | OK |
| `_run_ocr` | 4 | OK |
| `_is_valid_set_candidate` | 6 | OK |
| `_pre_clean_digit_tokens` | 5 | OK |
| `_parse_set_info_lairen` | 0 | Indirecto (vía `TestLairenAutoDetection`) |
| `_fuzzy_match_lairen_set` | 0 | Sin cobertura |

---

## Análisis de Mocks

### Estado actual: mocks correctamente distribuidos

| Categoría | Tests | Valoración |
|-----------|:-----:|------------|
| Funciones puras sin mock | ~190 tests | Correcto |
| Mocks de Tesseract (`_ocr_tesseract`) | 2 | OK — assertion directa en `call_kwargs.kwargs['config']` |
| Mocks de Tesseract (`_ocr_tesseract_multiline`) | 2 | OK — misma estrategia |
| Mocks para `_run_ocr` | 4 | OK — cubre 3 paths del fallback dual-engine |
| Mocks para `_extract_multi_region` | 7 | OK — `_run_ocr` mockeado para aislar orquestación |

### Gaps menores restantes

- **`__init__` / `_ensure_initialized`**: no se testean los paths donde un motor falla en inicialización. Requeriría mock de `_RAPIDOCR_AVAILABLE` / `_TESSERACT_AVAILABLE`. Impacto bajo.
- **`_fuzzy_match_lairen_set`**: sin tests directos. Se ejercita indirectamente via `TestLairenAutoDetection`.

---

## Valoración Global

La suite cubre ahora toda la capa de orquestación/plumbing que antes estaba sin cobertura. Los 226 tests pasan en ~146s. Los únicos gaps menores son `_fuzzy_match_lairen_set` (solo Lairen, impacto acotado) y los paths de inicialización de `__init__` (bajo riesgo en producción).
