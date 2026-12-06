# OCR Service — Documentación de Implementación

**Servicio:** `microservices/ocr/` | **Puerto:** 8005 | **Tests:** 166/166 (100%)

---

## Resumen Ejecutivo

El servicio OCR usa **RapidOCR + ONNX Runtime** para extraer texto de imágenes de cartas. El pipeline incluye:

1. **Captura** (Frontend): Capacitor Camera → Base64 DataURL
2. **Proxy** (BFF): JWT auth + forwarding transparente
3. **Procesamiento** (OCR): Multi-región + OpenCV preprocessing
4. **Matching**: Búsqueda exacta por set + número, o semántica por nombre

### Estado Actual

| Componente | Estado | Notas |
|------------|--------|-------|
| OCR Processor | ✅ Funcional | Multi-región (top 25% + bottom 35%) |
| API Routes | ✅ Funcional | POST `/ocr/extract` |
| Tests | ✅ 166/166 (100%) | Unit + integration + real photos |
| Docker | ✅ Saludable | Contenedor `mtcg-ocr` |
| BFF Proxy | ✅ Funcional | `/api/v1/ocr/extract` con JWT |
| Multilingüe | ✅ Implementado | Detección de idioma + resolución de nombres |

---

## Arquitectura del Flujo

```
┌─────────────────────────────────────────────────────────────────────────┐
│                           FLUJO DE ESCANEO                               │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                          │
│  1. CAPTURA (Frontend - Capacitor Camera)                               │
│     ├─ Config: quality=90, correctOrientation=true                      │
│     └─ Output: "data:image/jpeg;base64,..."                             │
│                                                                          │
│  2. ENVÍO AL BFF (puerto 8000)                                          │
│     ├─ POST /api/v1/ocr/extract                                         │
│     ├─ Body: { image: dataUrl, region: "auto" }                         │
│     └─ Auth: Bearer JWT                                                 │
│                                                                          │
│  3. OCR SERVICE (puerto 8005)                                           │
│     ├─ Validar formato Data URL                                         │
│     ├─ Decode base64 → bytes                                            │
│     ├─ Validar tamaño (max 10MB)                                        │
│     ├─ OpenCV preprocessing:                                            │
│     │  ├─ Resize si > 2048px                                            │
│     │  ├─ Crop TOP (0-25%): nombre                                      │
│     │  ├─ Crop BOTTOM (65-100%): set info                               │
│     │  ├─ Grayscale + CLAHE                                             │
│     │  └─ RapidOCR extraction                                           │
│     └─ Response: {text, confidence, set_info, detected_language}        │
│                                                                          │
│  4. MATCHING (BFF)                                                      │
│     ├─ Fase 1: set_code + collector_number exactos → by-set lookup      │
│     ├─ Fase 2: Nombre no-inglés → by-translated-name                    │
│     ├─ Fase 2b: Fallback all-languages → by-any-translated-name         │
│     └─ Fase 3: Semantic fallback → Vector search                        │
│                                                                          │
└─────────────────────────────────────────────────────────────────────────┘
```

---

## Preprocessing Pipeline

### Configuración de Regiones

| Región | Rango | Propósito |
|--------|-------|-----------|
| `top` | 0-25% altura | Nombre de la carta |
| `bottom` | 65-100% altura | Set code + collector number |
| `auto` | Ambas | Una sola pasada con ambos crops |

### Código de Preprocessing

```python
def _preprocess(self, image: np.ndarray, region: str) -> np.ndarray:
    # 1. Resize si > 2048px
    if max(width, height) > 2048:
        scale = 2048 / max(width, height)
        image = cv2.resize(image, (new_width, new_height))

    # 2. Crop region
    if region == "top":
        crop_height = int(image.shape[0] * 0.25)
        image = image[:crop_height, :]
    elif region == "bottom":
        crop_start = int(image.shape[0] * 0.65)
        image = image[crop_start:, :]

    # 3. Grayscale + CLAHE
    gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)

    # 4. Convert back to BGR for RapidOCR
    return cv2.cvtColor(enhanced, cv2.COLOR_GRAY2BGR)
```

---

## Detección de Set Info

### Patterns Soportados

| Pattern | Ejemplo | Regex |
|---------|---------|-------|
| MTG dot | `ONE·317` | `\b([A-Z]{2,4})[\s·\-–—]*([0-9O][0-9O]{1,3})\b` |
| MTG EN | `ONE·EN IUNGSHAN` | `\b([A-Z]{3})·EN\b` |
| Standalone | `M21`, `2XM` | `\b([A-Z0-9]{2,4})\b` |

### Normalización de Collector Number

```python
OCR_DIGIT_CORRECTIONS = {
    'O': '0', 'o': '0',
    'l': '1', 'I': '1', '|': '1',
    'Z': '2', 'z': '2',
    'S': '5', 's': '5',
}

def normalize_collector_number(text: str) -> str:
    result = ""
    for char in text:
        result += OCR_DIGIT_CORRECTIONS.get(char, char)
    return result.lstrip('0') or '0'
```

### Validación Cruzada

El BFF valida que el collector number detectado corresponda al nombre:

```python
async def _validate_collector_number(card_name, set_info, ...):
    # 1. Buscar carta por set_code + collector_number
    found_card = await search_client.find_by_set_and_number(...)

    if found_card:
        # 2. Fuzzy match de nombres (70% threshold)
        similarity = fuzz.token_sort_ratio(card_name, found_card["name"])

        if similarity < 70:
            # 3. Nombres no coinciden → buscar carta correcta
            correct_card = await search_client.search(
                query=card_name,
                set_code=set_code,
            )
            # 4. Corregir collector_number
            set_info["collector_number"] = correct_card["collector_number"]
            set_info["collector_number_corrected"] = True
```

---

## Soporte Multilingüe

### Detección de Idioma

El OCR detecta automáticamente el idioma del texto usando heurística Unicode:

```python
def _detect_language(text: str) -> str:
    """Detecta idioma por caracteres Unicode."""
    # Latín extendido (acentos)
    if any(c in text for c in 'áéíóúñÁÉÍÓÚÑ'):
        return 'es'
    if any(c in text for c in 'àâçéèêëîïôùûü'):
        return 'fr'
    # ... otros idiomas

    # CJK
    if any('\u4e00' <= c <= '\u9fff' for c in text):
        return 'zh'

    return 'en'
```

### Resolución de Nombres Traducidos

El BFF implementa un pipeline de 3 fases para cartas no-inglesas:

**Fase 2:** Resolución por idioma específico
```python
# Para es/fr/it/pt/de → busca en printed_name_{lang}
canonical_name = await _resolve_canonical_name(ocr_name, detected_language)
```

**Fase 2b:** Fallback all-languages
```python
# Si Phase 2 no encontró → busca en todos los idiomas
canonical_name = await _resolve_canonical_name_any(ocr_name)
```

**Fase 3:** Semantic fallback
```python
# Si no hay set_code (cartas Pre-Modern) → Vector search
semantic_candidates = await _semantic_fallback(card_name)
```

### Idiomas Soportados

| Código | Idioma | Cartas en DB |
|--------|--------|--------------|
| `en` | English | 112,145 |
| `es` | Spanish | 98,399 |
| `fr` | French | 100,105 |
| `it` | Italian | 99,126 |
| `pt` | Portuguese | 90,752 |
| `de` | German | 100,112 |

---

## API Endpoints

### POST /ocr/extract

**Request:**
```json
{
  "image": "data:image/jpeg;base64,...",
  "region": "auto"
}
```

**Response:**
```json
{
  "text": "Ezuri, Stalker of Spheres",
  "confidence": 0.92,
  "set_info": {
    "set_code": "ONE",
    "collector_number": "317",
    "set_name": "Phyrexia: All Will Be One",
    "collector_number_corrected": false
  },
  "detected_language": "en",
  "canonical_name": "Ezuri, Stalker of Spheres",
  "candidates": [...],
  "dimensions": { "width": 1920, "height": 1080 }
}
```

### Campos Especiales

| Campo | Descripción |
|-------|-------------|
| `detected_language` | Idioma detectado del texto OCR |
| `canonical_name` | Nombre en inglés (tras resolución) |
| `collector_number_corrected` | `true` si se auto-corrigió |
| `semantic_candidates` | Presente si se usó fallback semántico |

---

## Problemas Conocidos

### Cartas Pre-Modern (1993-1997)

- **Problema:** No tienen formato `SET·EN` visible
- **Solución:** `set_code = None`, usar búsqueda semántica

### Cartas Foil

- **Problema:** Reflejos pueden afectar OCR
- **Workaround:** Usar flash, evitar luz directa

### Lairen TCG

- **Problema:** Formato diferente (nombres de set completos)
- **Workaround:** Solo búsqueda por nombre, sin set_info

---

## Mejoras Futuras

### Detección de Condición (Pendiente)

Ver `docs/OCR_MEJORAS_CONDICION_FOIL.md` para investigación sobre:
- Detección de esquinas blancas (desgaste)
- Análisis de pliegues y rayaduras
- Diferenciación borde negro vs blanco

### Detección de Foil (Pendiente)

Investigación pendiente para detectar automáticamente si una carta es foil.

---

## Comandos Útiles

```bash
# Ver logs del OCR
docker logs mtcg-ocr -f 2>&1 | grep -E "\[OCR\]"

# Test directo del OCR
curl -X POST http://localhost:8005/ocr/extract \
  -H "Content-Type: application/json" \
  -d '{"image": "data:image/jpeg;base64,...", "region": "auto"}'

# Correr tests
cd microservices/ocr && source .venv/bin/activate && pytest tests/ -v

# Test con fotos reales
cd microservices/ocr && pytest tests/test_ocr_real_photos.py -v
```

---

## Referencias

- **Código:** `microservices/ocr/src/ocr_service/core/processor.py`
- **BFF OCR Routes:** `microservices/bff/src/bff_service/api/routes/ocr.py`
- **Search API:** `microservices/search/src/search_service/api/routes.py`
- **Vector Search:** `docs/VECTOR_INDEXER.md`
