# Análisis de Errores OCR - Lairen TCG

> **CORRECCIONES IMPLEMENTADAS** — Todas las correcciones de regex recomendadas en este documento (6→ó, l/l→1/1, correcciones de dígitos) fueron implementadas en `processor.py`. Las referencias de líneas están desactualizadas (el archivo creció de ~900 a 1210 líneas). Ver `_RE_SPANISH_O` (línea 100), `_clean_text()` (línea 587) y `_RE_LAIREN_SLASH` (línea 97).

**Fecha:** 2026-02-28
**Carta de prueba:** Reina de la infección (Trono, 15/121)

## Resumen de Problemas

### 1. Errores de Reconocimiento de Caracteres

| Error OCR | Valor Correcto | Frecuencia | Contexto |
|-----------|----------------|------------|----------|
| `6` | `ó` | Alta | "infecci6n" → "infección" |
| `l` | `1` | Alta | "l5" → "15", "l/l" → "1/1" |
| `O` | `0` | Media | "2O24" → "2024", "O7" → "07" |
| `n` | `ñ` | Media | "dano" → "daño" |
| `4` | (collector number) | Baja | "Tronol4" cuando debería estar separado |

### 2. Concatenación de Tokens

El OCR une tokens adyacentes que deberían estar separados:
- `"Trono 15/121"` → `"Tronol5/l2l"` (nombre + collector number pegados)
- `"1/1"` → `"l/l"` (stats de criatura)

### 3. Normalización Parcial

**Funciona (`_normalize_collector_number`):**
- `l` → `1`, `I` → `1`, `|` → `1`
- `O` → `0`, `o` → `0`
- `Z` → `2`, `S` → `5`

**NO funciona:**
- Segundo número del formato `X/Y` (el total de cartas)
  - `"l5/l2l"` → collector_number = `"15"` (correcto) pero ignora `/121`
- Números en texto de carta (`l/l` stats de criatura)

### 4. Detección de Idioma Falla

`_detect_language()` busca caracteres como `ó`, `ñ` para detectar español.
Pero si el OCR ya convirtió `ó` → `6` y `ñ` → `n`, no hay nada que detectar:

```
[OCR] Detected language: 'en' from text: 'Reina de la infecci6n'
```

Resultado: La carta se procesa como inglés, saltándose la resolución de nombres traducidos.

### 5. Detección de Set Lairen

**Sin `game="lairen"`:**
- El patrón de fuzzy match busca sets de Lairen pero con poca precisión
- `"Tronol5/l2l"` → fuzzy match → `"profundidades"` (ratio 0.76) ❌
- Debería ser: `"trono"` o `"trono compartido"`

**Con `game="lairen"`:**
- Busca patrones específicos: `"Pacto S"`, `"Trono"`, `"Fund."`, `"Herman."`
- Fuzzy match contra lista de sets conocidos
- Resultado: `"Trono"` ✓

**Problema de UX:** `selectedGame` es `null` por defecto en Flutter.

## Logs de Ejemplo

### Escaneo sin game="lairen" (falla):

```
[OCR] Top candidates: ['4', 'Reina de la infecci6n']
[OCR] Bottom candidates: ['cualquier cantidad de unidades objetivo.', 'Siempre que pongas un contador -l-l en una', 'unidad rival, crea una ficha insecto l/l con', '"Derrotado: Envenena la unidad objetivo."', 'Lairen2O24-O', 'Trono l5/l2l']
[OCR] Found potential collector numbers: ['l5', 'l2l']
[OCR] Found collector_number from 'l5' -> '15'
[OCR] Final set_info result: {'set_code': None, 'collector_number': '15', 'set_code_candidates': [], 'raw_text': '...'}
[OCR] Detected language: 'en' from text: 'Reina de la infecci6n'
```

### Escaneo con game="lairen" (mejor):

```
[OCR] Using Lairen TCG set detection mode
[OCR] Lairen set found via fuzzy match: 'trono' (ratio: 0.XX)
[OCR] Final Lairen set_info result: {'set_code': 'Trono', 'collector_number': None, ...}
```

## Código Relevante

### processor.py - Líneas clave:

- **Línea 22-27:** `_OCR_DIGIT_CORRECTIONS` - mapeo de caracteres a dígitos
- **Línea 365-392:** `_clean_text()` - limpia nombres de carta (NO corrige `6` → `ó`)
- **Línea 412-415:** `_normalize_collector_number()` - normaliza números
- **Línea 539-543:** Patrón slash para Lairen (solo captura primer número)
- **Línea 853-905:** `_detect_language()` - heurística Unicode

### Flutter:

- `mobile/lib/providers/scan_provider.dart:41` - `selectedGame` sin valor por defecto
- `mobile/lib/providers/scan_provider.dart:72` - pasa `game: state.selectedGame` al OCR

## Posibles Soluciones

### Corto Plazo (Post-procesamiento)

1. **Corrección de `6` → `ó` en contexto de palabra:**
   ```python
   # En texto con letras, si hay '6' entre vocales/consonantes, corregir
   # "infecci6n" → "infección"
   text = re.sub(r'([aeiouAEIOU])6([a-zA-Z])', r'\1ó\2', text)
   ```

2. **Normalizar ambos números del formato slash:**
   ```python
   # Actual: solo captura primer grupo
   # Mejor: capturar y normalizar ambos
   slash_pattern = r'\b([0-9OlI]{1,3})\s*/\s*([0-9OlI]{1,4})\b'
   ```

3. **Corrección `l/l` → `1/1` en texto de carta:**
   ```python
   text = re.sub(r'\bl/l\b', '1/1', text)
   ```

### Mediano Plazo (UX)

1. **Agregar selector de juego en UI de escaneo:**
   - Dropdown con "Magic: The Gathering" / "Lairen TCG"
   - Guardar preferencia en SharedPreferences

2. **Autodetección de juego:**
   - Si el texto contiene "Lairen" → asumir Lairen TCG
   - Si contiene símbolos de mana MTG → asumir MTG

### Largo Plazo (Modelo)

1. **Fine-tuning de RapidOCR para español:**
   - Entrenar con imágenes de cartas en español
   - Incluir caracteres acentuados en el vocabulario

2. **Modelo específico para cartas TCG:**
   - Entrenar con layout de cartas (nombre arriba, stats abajo)
   - Reconocer patrones específicos (collector numbers, stats X/Y)

## Related Docs

- [`docs/LAIREN_TCG_INTEGRATION.md`](./LAIREN_TCG_INTEGRATION.md)
- [`docs/OCR_MEJORAS_CONDICION_FOIL.md`](./OCR_MEJORAS_CONDICION_FOIL.md) (si existe)
