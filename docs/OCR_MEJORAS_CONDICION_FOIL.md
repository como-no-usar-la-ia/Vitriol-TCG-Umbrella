# Mejoras OCR — Detección de Condición y Foil

> **PENDIENTE DE IMPLEMENTACIÓN** — Ninguna de las funciones descritas existe en el código actual. Ver `microservices/ocr/src/ocr_service/core/processor.py` para el estado actual del OCR.

**Fecha:** 2026-02-18 | **Última revisión:** 2026-02-19 | **Estado:** Investigación / Ideas | **Prioridad:** Post-demo

---

## Contexto

El OCR actual (`microservices/ocr/`) extrae texto de la carta (nombre, set code, collector number) usando RapidOCR + OpenCV. Este documento explora cómo extender el pipeline para inferir automáticamente:

1. **Condición de la carta** (Mint, Near Mint, Lightly Played, Moderately Played, Heavily Played, Damaged)
2. **Si la carta es foil o no**
3. **Tipo de foil** (Regular, Foil-Etched, Textured) — limitado, ver notas

---

## Parte 1 — Detección de condición

### Señales visuales que indican deterioro

El deterioro de una carta sigue un patrón predecible basado en la estructura física del cartón (capas: frente negro/azul + papel blanco interior):

| Señal | Indicador | Detectable con |
|---|---|---|
| **Esquinas blancas** | El interior blanco asoma por desgaste | CV clásico (análisis de píxeles) — solo cartas borde negro |
| **Bordes despintados** | Similar a esquinas, lineal | CV clásico — solo cartas borde negro |
| **Pliegues / creases** | Crean sombras lineales en superficie | Laplacian / Sobel sobre zonas homogéneas |
| **Rayaduras finas** | Discontinuidades en el glossy | Análisis de textura |
| **Opacidad de superficie** | Pérdida de brillo en cartas no-foil | Varianza de canal V (HSV) |

### Prerequisito: detectar el color del borde

**⚠️ El análisis de esquinas blancas solo es válido para cartas de borde negro.**

Muchas cartas MTG pre-2003 tienen borde blanco por diseño (Revised, 4th Edition, Mirage, Tempest, y decenas de sets más). Aplicar el detector de píxeles blancos sobre estas cartas las clasificaría siempre como Heavily Played/Damaged aunque sean Mint.

Antes de analizar condición, detectar el color del borde tomando una franja de 2-3px del contorno interior detectado por Canny:

```python
def detect_border_color(card_crop: np.ndarray) -> str:
    """
    Detecta si la carta tiene borde negro o blanco.
    Toma una franja del borde interior de la carta (excluyendo
    el área de arte) para determinar el color de base.
    """
    h, w = card_crop.shape[:2]
    margin = int(min(h, w) * 0.05)

    # Franja del borde izquierdo (zona más representativa)
    border_strip = card_crop[margin:-margin, margin:margin+8]
    hsv = cv2.cvtColor(border_strip, cv2.COLOR_BGR2HSV)

    # Borde negro: V (brillo) promedio bajo
    # Borde blanco: V promedio alto + S (saturación) baja
    avg_v = hsv[:, :, 2].mean()
    avg_s = hsv[:, :, 1].mean()

    if avg_v > 180 and avg_s < 40:
        return "white"
    return "black"
```

El resultado condiciona todo el análisis de esquinas:
- `border_color == "black"` → análisis de blancos aplica normalmente
- `border_color == "white"` → omitir análisis de esquinas; usar solo crease score

### Approach A — CV clásico (sin ML, implementable hoy)

Extensión directa del pipeline existente. Ya se detectan bordes de la carta con Canny + contornos; el siguiente paso es analizar las zonas de desgaste típicas.

#### Prerequisito: corrección de perspectiva

El análisis de esquinas requiere que la carta esté **correctamente recortada y alineada**. Si la carta está inclinada en la imagen, el crop del 8% de cada esquina incluirá área fuera de la carta. El pipeline OCR ya calcula el bounding box — asegurarse de aplicar una transformación de perspectiva (homografía) para obtener un rectángulo normalizado antes de este análisis.

#### Análisis de esquinas (solo borde negro)

Después de recortar la carta al bounding box perspectiva-corregido, recortar las 4 esquinas (aprox. 8% de cada lado) y analizar el ratio de píxeles blancos sobre el color esperado del borde:

```
┌──────────────────────────┐
│████░░              ░░████│
│████░░   ZONA ARTE  ░░████│
│                          │
│████░░              ░░████│
└──────────────────────────┘
   ↑ zonas de análisis (8% de cada lado)
```

**Algoritmo:**
```python
def score_corner(corner_crop: np.ndarray) -> float:
    """
    Retorna score 0.0 (perfecto) a 1.0 (muy desgastado).
    Detecta píxeles blancos que indican el interior del cartón expuesto.
    Solo válido para cartas de borde negro.
    """
    hsv = cv2.cvtColor(corner_crop, cv2.COLOR_BGR2HSV)
    # Máscara de píxeles "blancos" (S < 30, V > 200)
    mask = cv2.inRange(hsv, (0, 0, 200), (180, 30, 255))
    white_ratio = np.sum(mask > 0) / mask.size
    return white_ratio
```

Score promedio de las 4 esquinas → condición estimada:

| Score promedio | Condición sugerida |
|---|---|
| 0.00 – 0.02 | Mint / Near Mint |
| 0.02 – 0.05 | Lightly Played |
| 0.05 – 0.12 | Moderately Played |
| 0.12 – 0.25 | Heavily Played |
| > 0.25 | Damaged |

*Nota: Mint y Near Mint quedan en el mismo rango. El CV clásico no puede distinguirlos — incluso los humanos lo hacen con dificultad. Ambos se reportan como "Near Mint" en el output.*

*Los umbrales son estimaciones iniciales — calibrar con fotos reales.*

#### Análisis de pliegues (creases)

Aplicar Laplacian para detectar discontinuidades bruscas de nivel de gris. **El frente de la carta no es apto para Laplacian global** — el arte introduce varianza natural que es indistinguible de pliegues. Aplicar solo sobre zonas predeciblemente homogéneas:

- **Text box** (~30% inferior de la carta): zona con texto sobre fondo sólido
- **Franja de borde** lateral (excluyendo el arte)
- **Dorso de la carta** (si el usuario lo escanea): es la opción más limpia porque es completamente homogéneo — cualquier varianza es deterioro real

```python
def detect_creases(card_crop: np.ndarray) -> float:
    """
    Retorna 0.0 (sin pliegues) a 1.0 (pliegues severos).
    Aplica sobre el text box (30% inferior) para evitar
    que el arte introduzca falsos positivos.
    """
    h, w = card_crop.shape[:2]
    # Solo el text box: zona inferior de la carta
    text_box = card_crop[int(h * 0.70):, int(w * 0.05):int(w * 0.95)]

    gray = cv2.cvtColor(text_box, cv2.COLOR_BGR2GRAY)
    lap = cv2.Laplacian(gray, cv2.CV_64F)
    variance = lap.var()
    # Normalizar contra baseline de text box limpio (calibrar empíricamente)
    # El text box tiene Laplacian bajo y predecible en cartas limpias
    return min(variance / CREASE_BASELINE_TEXTBOX, 1.0)
```

#### Score compuesto y confianza

```python
def estimate_condition(card_crop: np.ndarray) -> dict:
    border = detect_border_color(card_crop)
    crease_score = detect_creases(card_crop)

    if border == "black":
        corners = [score_corner(crop) for crop in extract_corners(card_crop)]
        corner_avg = sum(corners) / len(corners)
        combined = 0.7 * corner_avg + 0.3 * crease_score
    else:
        # Borde blanco: no se puede analizar esquinas, solo creases
        corners = [None, None, None, None]
        corner_avg = None
        combined = crease_score

    condition = map_score_to_condition(combined)

    # Confianza: refleja consistencia entre señales, no solo el score
    confidence = compute_confidence(corners, crease_score, border)

    return {
        "condition": condition,        # "near_mint", "lightly_played", etc.
        "confidence": confidence,      # 0.0 – 1.0
        "corner_scores": corners,      # [tl, tr, bl, br] o [None×4] si borde blanco
        "crease_score": crease_score,
        "raw_score": combined,
        "border_color": border
    }
```

**Spec de `compute_confidence`:**

La confianza no es el score normalizado — refleja cuánto se puede confiar en la estimación:

```python
def compute_confidence(corners, crease_score, border_color) -> float:
    """
    Alta confianza = señales consistentes entre sí.
    Baja confianza = señales contradictorias o análisis parcial.
    """
    scores = []

    if border_color == "black" and corners[0] is not None:
        corner_values = corners
        # Consistencia entre esquinas: baja dispersión = alta confianza
        corner_std = np.std(corner_values)
        corner_consistency = max(0.0, 1.0 - corner_std * 10)
        scores.append(corner_consistency)

        # Acuerdo entre esquinas y creases
        # Si corners dicen NM pero crease dice HP → señal contradictoria → baja confianza
        corner_avg = sum(corner_values) / len(corner_values)
        agreement = 1.0 - abs(corner_avg - crease_score)
        scores.append(max(0.0, agreement))
    else:
        # Borde blanco: solo tenemos crease_score → confianza reducida de base
        scores.append(0.5)

    return sum(scores) / len(scores) if scores else 0.3
```

---

### Approach B — ML con transfer learning (mayor precisión)

Para distinguir condiciones sutiles (NM vs LP es notoriamente difícil), un clasificador entrenado supera al CV clásico.

#### Arquitectura sugerida

- **Base model:** MobileNetV3-Small o EfficientNet-Lite0 (livianos, corren on-device)
- **Fine-tuning:** Última capa reemplazada por clasificador de 6 clases (una por condición)
- **Input:** Imagen de la carta recortada, 224×224
- **Output:** Softmax de 6 clases + confianza

#### El problema: dataset

El mayor obstáculo es conseguir imágenes etiquetadas. Opciones:

1. **TCGPlayer / CardMarket scraping:** Millones de fotos de cartas listadas a la venta con condición declarada por el vendedor. Dataset ruidoso (etiquetas subjetivas) pero masivo. La condición es auto-reportada, no verificada.

2. **Dataset propio:** Fotografiar cartas conocidas bajo condiciones controladas de iluminación. Pequeño pero limpio. Útil para calibración.

3. **Dataset sintético + augmentation:** Tomar fotos de cartas NM y simular desgaste digitalmente (añadir ruido en esquinas, simular pliegues con transformaciones de perspectiva). Complementa datos reales.

**Nota:** El dataset debe recolectarse **en paralelo con las fases previas de CV clásico**, no al final. Las fotos que el sistema capture en producción (con condición confirmada por el usuario) son el dataset más valioso.

#### Consideraciones de deployment

- Modelo liviano (~5-10MB) puede correr **on-device** en el microservicio OCR (ya usa ONNX Runtime)
- Alternativa: endpoint dedicado en el OCR service (`POST /ocr/condition`)
- En Flutter: TFLite o ONNX Runtime for Mobile

---

### El problema de la iluminación

El mayor enemigo de la detección de condición. La misma carta puede verse diferente bajo:
- Luz directa lateral → resalta rayaduras (parece peor)
- Luz difusa cenital → suaviza defectos (parece mejor)
- Flash directo → sobreexpone el centro, oscurece bordes

**Solución: ráfaga multi-ángulo**

En lugar de una foto estática, capturar 3-5 fotos mientras el usuario gira levemente la carta (con guía en pantalla). La condición se estima sobre el promedio de los frames:

- Las señales de desgaste real (esquinas blancas, pliegues) son **consistentes** en todos los ángulos
- Las variaciones de luz son **inconsistentes** entre frames

Esto aplica tanto a condición como a detección de foil (ver Parte 2).

**UX propuesta:**
```
[Cámara activa]
"Mantené la carta dentro del marco y girala levemente →"
[Barra de progreso: capturando 1... 2... 3... frames]
[Resultado: Condición estimada: Lightly Played (72% confianza)]
```

---

## Parte 2 — Detección de foil

### Por qué la iluminación estática no alcanza

Bajo luz estática, una carta foil y una no-foil se ven similares. El foil se manifiesta como **color shifting** — los colores cambian según el ángulo de incidencia de la luz. Esto requiere movimiento o múltiples fuentes de luz.

### Paso 0 — Verificar catálogo antes de analizar imagen

Antes de cualquier análisis visual, verificar en el catálogo si la carta identificada tiene restricciones de foil conocidas. Scryfall devuelve el campo `finishes` por collector number:

- `finishes: ["foil"]` → la carta **solo existe en foil** (promos, ciertos collector boosters, Secret Lair) → foil = true sin necesidad de análisis visual
- `finishes: ["nonfoil"]` → la carta **no existe en foil** → foil = false
- `finishes: ["foil", "nonfoil"]` → puede ser cualquiera → continuar con análisis visual

Este dato ya está disponible en el pipeline existente (OCR extrae set_code + collector_number, BFF consulta catálogo). Evita falsos negativos en promos y reduce el trabajo de análisis.

### Paso 1 — Check preliminar con imagen estática

Antes de pedir la ráfaga (que requiere interacción del usuario), hacer un análisis rápido de imagen única. Las cartas foil tienen una distribución de saturación diferente:

```python
def foil_hint_single_frame(card_crop: np.ndarray) -> dict:
    """
    Check preliminar de foil con un solo frame.
    No reemplaza la ráfaga, pero permite decidir si pedirla.
    Cartas foil tienen distribución de saturación bimodal:
    zonas muy saturadas (reflejo metálico) y muy desaturadas coexistiendo.
    """
    hsv = cv2.cvtColor(card_crop, cv2.COLOR_BGR2HSV)
    saturation = hsv[:, :, 1].flatten().astype(float)

    # Bimodalidad en saturación: alta proporción de píxeles en extremos
    very_saturated = np.sum(saturation > 200) / len(saturation)
    very_desaturated = np.sum(saturation < 30) / len(saturation)
    bimodal_score = very_saturated + very_desaturated

    # Score alto → probablemente foil; bajo → probablemente no-foil
    # Resultado ambiguo → solicitar ráfaga
    if bimodal_score > FOIL_BIMODAL_HIGH:
        return {"hint": "foil", "confidence": 0.6, "needs_burst": False}
    elif bimodal_score < FOIL_BIMODAL_LOW:
        return {"hint": "nonfoil", "confidence": 0.6, "needs_burst": False}
    else:
        return {"hint": "ambiguous", "confidence": 0.0, "needs_burst": True}
```

Si el resultado es ambiguo, el frontend solicita la ráfaga. Si es claro, puede saltearla.

### Paso 2 — Detección de foil por ráfaga con alineamiento

**⚠️ No es optical flow directo — requiere alineamiento de frames previo.**

El error más común al implementar esto: aplicar `cv2.absdiff` entre frames consecutivos sin alinearlos. Cualquier movimiento de la carta o la cámara (incluso 3px) genera diferencias de color en toda la superficie aunque la carta no sea foil. El `FOIL_HUE_THRESHOLD` sería imposible de calibrar porque el "ruido" de movimiento domina la señal.

**Flujo correcto:**

```python
def align_frame_to_reference(reference: np.ndarray,
                               frame: np.ndarray) -> np.ndarray:
    """
    Alinea `frame` a `reference` usando la homografía de los corners
    de la carta detectados por Canny en ambos frames.
    """
    ref_corners = detect_card_corners(reference)   # 4 puntos
    frame_corners = detect_card_corners(frame)

    if ref_corners is None or frame_corners is None:
        return None

    H, _ = cv2.findHomography(frame_corners, ref_corners, cv2.RANSAC)
    h, w = reference.shape[:2]
    return cv2.warpPerspective(frame, H, (w, h))


def detect_foil_from_burst(frames: list[np.ndarray]) -> dict:
    """
    Detecta foil analizando el color shift entre frames de una ráfaga.
    Requiere alineamiento previo de frames para eliminar el ruido
    de movimiento de la cámara/carta.
    """
    reference = frames[0]
    hue_variances = []

    for frame in frames[1:]:
        aligned = align_frame_to_reference(reference, frame)
        if aligned is None:
            continue   # Frame descartado si no se pudo alinear

        hsv_ref = cv2.cvtColor(reference, cv2.COLOR_BGR2HSV)
        hsv_aligned = cv2.cvtColor(aligned, cv2.COLOR_BGR2HSV)

        # Diferencia de canal H (matiz) sobre la zona del arte
        # (zona central, excluyendo bordes para evitar artefactos del warp)
        h, w = reference.shape[:2]
        center = (slice(int(h*0.1), int(h*0.8)), slice(int(w*0.1), int(w*0.9)))
        hue_diff = cv2.absdiff(hsv_ref[center][..., 0],
                               hsv_aligned[center][..., 0])
        hue_variances.append(hue_diff.mean())

    if not hue_variances:
        return {"foil": None, "confidence": 0.0, "error": "alignment_failed"}

    avg_hue_shift = sum(hue_variances) / len(hue_variances)
    is_foil = avg_hue_shift > FOIL_HUE_THRESHOLD

    if is_foil:
        confidence = min(avg_hue_shift / (FOIL_HUE_THRESHOLD * 2), 1.0)
    else:
        confidence = max(1.0 - avg_hue_shift / FOIL_HUE_THRESHOLD, 0.0)

    return {
        "foil": is_foil,
        "confidence": confidence,
        "hue_shift_avg": avg_hue_shift,
        "frames_used": len(hue_variances)
    }
```

### UX de la ráfaga: qué eje de rotación y cómo pedirlo

El eje de rotación importa para la efectividad del color shift:
- **Eje vertical** (inclinar carta izquierda-derecha): más efectivo, el reflejo iridiscente del foil cambia más con este movimiento
- **Eje horizontal** (inclinar arriba-abajo): menos efectivo

**Problema con "girá la carta"**: el usuario puede sacarla del bounding box fácilmente. Alternativa más robusta: **carta apoyada en mesa, mover el teléfono en arco** — el teléfono siempre está en mano y es más fácil de controlar con precisión.

```
UX opción 1 (carta en mano):
"Incliná la carta levemente de izquierda a derecha →←"

UX opción 2 (carta en mesa — más precisa):
"Apoyá la carta y mové el teléfono lentamente en arco sobre ella"
[Flecha curva en el overlay]
```

### Tipos de foil especiales

| Tipo | Característica visual | Detectable con imagen |
|---|---|---|
| **Regular foil** | Brillo metálico uniforme en toda la carta | Sí (ráfaga con alineamiento) |
| **Foil-Etched** | Solo el marco/texto tiene brillo, el arte no (o viceversa) | Parcialmente (análisis de zonas separadas) |
| **Textured foil** | Superficie con micro-relieve, reflejo granular/disperso | Difícil (necesitaría luz rasante) |
| **Galaxy foil** | Efecto de estrellas/galaxia en el arte | Potencialmente (análisis de puntos brillantes) |

**Nota importante:** Como la distinción entre tipos de foil se puede resolver consultando el catálogo (Scryfall devuelve `finishes: ["foil_etched"]` por collector number), **no tiene sentido gastar complejidad en detectarlo visualmente**. La imagen confirma "foil sí/no"; el tipo lo da el catálogo.

### Trick experimental — pantalla como fuente de luz

Los teléfonos emiten luz polarizada desde la pantalla. Si la cámara trasera captura la carta mientras la pantalla frontal ilumina desde un ángulo, la superficie foil reacciona diferente a la luz polarizada. Esta técnica es análoga a la microscopía de luz polarizada usada en grading profesional.

Requeriría usar la pantalla como linterna blanca con la cámara activa — factible en Flutter con `FlutterView` + `CameraController` en simultáneo. Es experimental pero potencialmente muy distinguible visualmente con una sola foto.

---

## Parte 3 — UX de detección integrada

### Flujo propuesto en el scanner

El análisis de condición y de foil tienen necesidades distintas:
- **Condición:** basta un frame bien iluminado (la ráfaga mejora la robustez pero no es estrictamente necesaria)
- **Foil:** requiere la ráfaga con movimiento (si el check de catálogo y el hint estático son ambiguos)

El flujo los separa para evitar forzar la ráfaga cuando no es necesaria:

```
1. Usuario abre scanner
2. Cámara detecta carta (bounding box actual) → captura frame único
3. Backend procesa en paralelo (respuesta rápida):
   - OCR nombre + set code (ya implementado)
   - Check de foil en catálogo (finishes field)
   - Hint de foil estático (bimodal score)
   - Análisis de condición con frame único (esquinas + text box)

4. Si foil es ambiguo:
   [NUEVO] Overlay dice: "Incliná levemente la carta →←"
   App captura ráfaga de 4 frames automáticamente
   Backend procesa ráfaga con alineamiento → resultado foil definitivo

5. Resultado en ScanResultModal:
   - Nombre: "Lightning Bolt"
   - Set: ONE · 317
   - Condición sugerida: Near Mint ● (con esquinas resaltadas en verde)
   - Foil: No
6. Usuario confirma o ajusta manualmente (siempre override disponible)
```

### Visualización de diagnóstico (debug/educativo)

Para la demo y para ayudar al usuario a entender la estimación, mostrar las esquinas analizadas con overlay de color:

```
┌──────────────────────────┐
│🟢░░              ░░🟢│  ← Verde: esquina OK
│                          │
│🟡░░              ░░🔴│  ← Amarillo: leve desgaste / Rojo: desgaste
└──────────────────────────┘
Condición estimada: Lightly Played
(Esquina inferior derecha con desgaste visible)
```

Para cartas de borde blanco donde el análisis de esquinas no aplica, el overlay podría mostrar el área del text box analizada en cambio.

Esto es visualmente muy potente para una demo.

---

## Parte 4 — Arquitectura de implementación

### Opción A — Extender el OCR service actual

Agregar endpoint nuevo al OCR service existente:

```
POST /ocr/analyze-condition
Body: {
  image_base64: string,
  frames?: string[]      # frames para ráfaga (opcional, solo si foil es ambiguo)
}
Response: {
  condition: "near_mint" | "lightly_played" | ...,
  condition_confidence: float,
  border_color: "black" | "white",
  foil: boolean | null,         # null si no se pudo determinar
  foil_confidence: float,
  foil_source: "catalog" | "static_hint" | "burst" | "unknown",
  corner_scores: [float, float, float, float] | null,
  crease_score: float,
  debug_image?: string          # solo si debug=true en query param, imagen comprimida
}
```

El BFF (`/ocr/extract`) puede extender la respuesta con estos campos opcionales.

**Performance estimada:**
- Frame único (condición + hint foil): ~300-600ms sobre el OCR actual
- Ráfaga con alineamiento (4 frames): +400-800ms adicionales
- El `debug_image` se comprime a JPEG 60% antes de base64 y solo se envía si se solicita explícitamente

Si la latencia de la ráfaga es problemática, el frontend puede hacer dos requests: uno rápido con el frame único para OCR y condición, y un segundo asíncrono con la ráfaga para foil.

### Opción B — Microservicio dedicado de grading

Si el ML se vuelve complejo (modelo pesado, GPU requerida), separar en un servicio `grading-service` independiente. Por ahora, Opción A es suficiente.

### Cambios en el frontend

En `ScanResultModal.svelte` / Flutter equivalente:
- Mostrar `condition_confidence` junto a la condición sugerida
- Resaltar en rojo/verde las esquinas en la preview de la imagen capturada (omitir si `border_color == "white"`)
- Checkbox "Foil" pre-marcado según detección (siempre editable)
- Indicar la fuente de la detección foil (`foil_source`) con un tooltip discreto

---

## Hoja de ruta sugerida

| Fase | Feature | Complejidad | Impacto | Notas |
|---|---|---|---|---|
| **1** | Detección de color de borde (negro/blanco) | Baja | Crítico | Prerequisito para todo lo demás |
| **1** | Análisis de esquinas (CV clásico, borde negro) | Baja | Alto | |
| **1** | Análisis de pliegues en text box (Laplacian) | Baja | Medio | Restringido a text box |
| **1** | Check foil desde catálogo (finishes field) | Baja | Alto | Ya disponible en pipeline |
| **2** | Hint foil estático (bimodal saturation) | Baja | Medio | Evita ráfaga en casos claros |
| **2** | UX de ráfaga + alineamiento de frames | Media | Alto | Necesario para foil confiable |
| **2** | Detección de foil por ráfaga (con alineamiento) | Media | Medio | |
| **2** | **Inicio recolección de dataset** de fotos etiquetadas | Media | Alto | En paralelo — no al final |
| **3** | Visualización de diagnóstico en app | Media | Alto | Muy impactante en demo |
| **4** | Clasificador ML NM vs LP | Alta | Alto | Requiere dataset de Fase 2 |

---

## Limitaciones conocidas y honestidad técnica

- **NM vs LP** es la distinción más difícil incluso para humanos. Con CV clásico la precisión será baja. ML la mejora pero no la resuelve completamente. El sistema reportará ambos en el rango "Near Mint" con baja confianza.
- **Cartas de borde blanco** no soportan análisis de esquinas — la condición se estima solo por creases con menor confianza.
- **Cartas con arte oscuro** tienen menos contraste en las esquinas — el análisis de blancos puede ser menos efectivo incluso en borde negro.
- **Foil sin movimiento** no es confiablemente detectable con una foto estática. El check de catálogo y el hint estático reducen la necesidad de ráfaga, pero no la eliminan para casos ambiguos.
- **Iluminación del usuario** es no controlada. El sistema siempre debe mostrar confianza y permitir override manual.
- **Proxies / alteraciones** pueden confundir el detector de condición.
- **Movimiento excesivo en la ráfaga** puede causar que el alineamiento de frames falle — el sistema debe reportar `"error": "alignment_failed"` y pedir al usuario repetir con menos movimiento.
- El sistema debe siempre **sugerir, nunca imponer** — el usuario tiene la última palabra.

---

## Referencias técnicas

- OpenCV homografía para alineamiento: `cv2.findHomography`, `cv2.warpPerspective`
- Laplacian para detección de blur/creases: `cv2.Laplacian`
- CLAHE (ya usado en OCR): extender a análisis de condición
- MobileNetV3 para clasificación on-device: https://arxiv.org/abs/1905.02244
- ONNX Runtime (ya usado en OCR service): reutilizar para modelo de condición
- Scryfall API `finishes` field: confirmar tipo de foil y si es foil-only por collector number
- Polarized light para detección de foil: análogo a `cv2.polarLight` en OpenCV contrib
