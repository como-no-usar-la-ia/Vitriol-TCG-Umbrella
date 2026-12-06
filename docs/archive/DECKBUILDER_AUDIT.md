# Auditoría del Deckbuilder — Errores de Diseño

**Fecha:** 2026-02-28
**Módulo:** `microservices/library/src/library_service/deckbuilder/`
**Archivos:** `format_rules.py`, `validator.py`, `analyzer.py`, `suggester.py`

---

## BUGS (código roto que produce resultados incorrectos)

### 1. Espacio inicial en nombre de carta — `format_rules.py:64,96`
`" Ragavan, Nimble Pilferer"` tiene un espacio al inicio en `MODERN_BANNED` y `VINTAGE_RESTRICTED`. Nunca hará match porque `canonical_name` no tiene espacio inicial. **La carta pasa validación cuando debería ser baneada/restringida.**

### 2. Sol Ring marcado como baneado en Commander — `format_rules.py:114`
Sol Ring es **legal** en Commander y es una de las cartas más jugadas del formato. Está incorrectamente en `COMMANDER_BANNED`. Cualquier mazo Commander con Sol Ring será marcado como inválido.

### 3. `catalog.colors` no existe como atributo directo — `suggester.py:121`
```python
colors = catalog.colors or []  # AttributeError o valor incorrecto
```
`CatalogItem` almacena colores en `attributes` JSONB. El método correcto es `catalog.get_colors()`. El validator usa `get_colors()` con fallback (línea 307), pero el suggester no.

### 4. `_get_format_name_from_id` es un stub que retorna `None` — `validator.py:336-344`
Si no se pasa `format_name` explícitamente y el deck solo tiene `format_id`, la validación **siempre falla** con `UNKNOWN_FORMAT`. El método nunca consulta la tabla `game_format`.

### 5. `update_deck` bug con Ellipsis — `repository.py` (deck repo)
`location_id` usa `...` como default y la comparación `location_id != ...` siempre es `True` cuando se pasa `None`. Esto hace que `location_id` se sobreescriba a `None` en cada update, desvinculando el mazo de su ubicación silenciosamente.

### 6. "Cryptic Scrolling" no es una carta real de MTG — `suggester.py:65`
En `COLOR_STAPLES["C"]`, `"Cryptic Scrolling"` no existe. La query al catálogo simplemente no retornará resultados para esta entrada. Reemplazar por carta real (ej: "Mind Stone").

---

## ERRORES DE DISEÑO (código que funciona pero con problemas conceptuales)

### 7. Suggester ignora el formato del mazo
Sugiere cartas baneadas en el formato del mazo. Ejemplo: sugiere `Sol Ring` y `Mana Crypt` (colorless staples) para mazos Standard/Modern/Pioneer donde están baneadas. No cruza la lista de staples con las ban lists.

### 8. Query de criaturas sin filtro de juego — `suggester.py:317-322` ✅ RESUELTO (2026-02-28)
```python
select(CatalogItem).where(CatalogItem.type_line.ilike("%Creature%")).where(CatalogItem.cmc <= 3).limit(10)
```
No filtra por `game_id`. Puede sugerir criaturas de Lairen TCG para un mazo de MTG.
**Solución:** Se agregó parámetro `game_id` a `_suggest_fill_gaps()` que se obtiene de `deck.game_id`. La query ahora filtra por `CatalogItem.game_id == game_id`.

### 9. Categorías de sugerencias basadas en string matching — `suggester.py:160-162`
```python
mana_curve_suggestions = [s for s in final if "mana" in s.reason.lower()]
archetype_suggestions = [s for s in final if "synergy" in s.reason.lower()]
```
`archetype_suggestions` siempre está vacío porque ninguna `reason` contiene "synergy". Las categorías son frágiles — un cambio en el texto del reason rompe la clasificación.

### 10. Validación de Commander superficial — `validator.py:267-284` ✅ RESUELTO (2026-02-28)
Solo verifica que `commander_id` exista. No valida:
- Que el commander sea Legendary Creature (o tenga "can be your commander")
- Restricción de color identity (cartas del mazo deben estar dentro de la identidad de color del commander)
- Partners/companion

**Solución:**
- Validación de Legendary Creature implementada ✅
- Validación de color identity implementada ✅ — usa `get_color_identity()` de CatalogItem
- Partners/companion: pendiente (baja prioridad)

### 11. Sin validación de sideboard ⏳ PENDIENTE (Fase 3+)
`FormatRules` define `sideboard_size` (15 para formatos constructed) pero no hay modelo de sideboard ni validación. El campo es declarativo pero inútil.
**Requiere:** nuevo campo `is_sideboard: bool` en `LibraryItem`, cambios de API, y lógica de validación completa.

### 12. Lógica duplicada entre validator y analyzer ✅ RESUELTO (2026-02-28)
`validator._build_stats()` (líneas 286-334) reimplementa distribución de colores, tipos y curva de mana que ya hace el analyzer. Lógica duplicada que puede divergir.
**Solución:** Se creó `stats.py` con funciones compartidas (`calculate_color_counts`, `calculate_type_counts`, `calculate_cmc_counts`, `build_stats_dict`). El validator usa directamente `build_stats_dict`. El analyzer usa las funciones de conteo crudo y agrega lógica de porcentajes.

### 13. Porcentaje de colores incluye tierras y puede superar 100% — `analyzer.py` ✅ RESUELTO (2026-02-28)
El denominador de `percentage` es `total_cards` (incluye tierras). Las cartas multicolor incrementan múltiples contadores. Resultado: los porcentajes suman más de 100%.
**Solución:** El denominador ahora es `total_non_land` (cartas no-tierra). Los porcentajes representan "% de hechizos que requieren este color", lo cual es semánticamente correcto para MTG. Una carta multicolor R+W cuenta para ambos colores, así que R=100% y W=50% es válido cuando todos los hechizos usan R y la mitad usan W.

### 14. `estimated_price` nunca se calcula
El analyzer lee `deck.estimated_price` pero nada en el codebase escribe este campo. Siempre es `None`/0.

---

## PROBLEMAS ARQUITECTÓNICOS

### 15. Ban lists hardcodeadas y desactualizadas
Las listas de cartas baneadas/restringidas son `frozenset` estáticas. WotC actualiza las ban lists cada ~3 meses. Ya hay errores factuales (Sol Ring, Ragavan con espacio). La tabla `GameFormat` tiene un campo `constraints` JSONB que podría usarse para esto pero está ignorado.

### 16. Zero tests para el deckbuilder ✅ RESUELTO (2026-02-28)
- `microservices/library/tests/`: 46 tests unitarios para validator, analyzer, suggester ✅
- `microservices/bff/tests/`: 16 tests unitarios para los 3 endpoints de deckbuilder (10 + 6 error handling) ✅
- `microservices/bff/tests/integration/`: 16 tests E2E para el flujo completo ✅
- **Total deckbuilder tests:** 78

### 17. SvelteKit frontend sin features de deckbuilder
El frontend web tiene CRUD de mazos pero **no** tiene validate, analyze, ni suggestions. No hay tipos, stores, ni componentes. Solo Flutter tiene la UI completa.

### 18. BFF deck routes sin error handling ✅ RESUELTO (2026-02-28)
Las rutas de deckbuilder en el BFF no atrapan excepciones de `LibraryServiceClient`. Si Library retorna 404/500, la excepción propaga sin mapear a HTTP response apropiado (depende de handler global que puede no cubrir todos los casos).
**Solución:** Se agregó manejo de excepciones `NotFoundError` → 404, `InternalServiceError` → 502, y `ServiceClientError` genérico → 502. Se agregó logging estructurado para cada caso. Tests de error handling agregados (6 tests nuevos).

---

## PLAN DE CORRECCIÓN (priorizado)

### Fase 1 — Bugs críticos (datos incorrectos) ✅ COMPLETADO (2026-02-28)
1. ✅ **Fix espacio en Ragavan** — `format_rules.py:64,96`
2. ✅ **Fix Sol Ring** — mover de `COMMANDER_BANNED` a legal
3. ✅ **Fix `catalog.colors`** — usar `get_colors()` en `suggester.py:121`
4. ✅ **Fix "Cryptic Scrolling"** — reemplazar por carta real ("Mind Stone")
5. ✅ **Fix `_get_format_name_from_id`** — implementar query a `game_format`
6. ✅ **Fix `update_deck` Ellipsis bug** — corregir comparación de `location_id`

### Fase 2 — Errores de diseño ✅ COMPLETADO (2026-02-28)
7. ✅ **Filtrar sugerencias por formato** — cruzar staples con ban list del formato
8. ✅ **Filtrar query de criaturas por game_id** — usar `deck.game_id` en `_suggest_fill_gaps()`
9. ✅ **Categorías de sugerencias** — usar enum `SuggestionCategory`
10. ✅ **Validación Commander** — verificar Legendary Creature + color identity ✅

### Fase 3 — Tests ✅ COMPLETADO (2026-02-28)
11. ✅ **Tests unitarios** para validator, analyzer, suggester (46 tests en `test_deckbuilder.py`)
12. ✅ **Tests BFF** para validate, analyze, suggestions endpoints (16 tests en `test_deck_routes.py`)
13. ✅ **Tests de integración** E2E para el flujo completo (16 tests en `test_deckbuilder_e2e.py`)

**Nota:** Los tests de integración se skipean automáticamente si los servicios no están corriendo.
Para ejecutarlos: `cd infra && make full && cd microservices/bff && pytest tests/integration/test_deckbuilder_e2e.py -v`

### Archivos a modificar

| Archivo | Cambios |
|---------|---------|
| `microservices/library/src/library_service/deckbuilder/format_rules.py` | Fix ban lists (1,2) |
| `microservices/library/src/library_service/deckbuilder/suggester.py` | Fix colors, filtros, categorías (3,4,7,8,9) |
| `microservices/library/src/library_service/deckbuilder/validator.py` | Fix format_id lookup (5), commander (10) |
| `microservices/library/src/library_service/db/repository.py` | Fix Ellipsis bug (6) |
| `microservices/library/tests/test_deckbuilder_*.py` | Tests nuevos (11) |
| `microservices/bff/tests/test_deck_routes.py` | Tests deckbuilder (12) |
