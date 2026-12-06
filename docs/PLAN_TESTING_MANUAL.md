# Plan de Testing Manual — MagicTCG App

---

## Cómo redactar un bug report

Usá siempre este formato:

```
**Pantalla:** [nombre de la pantalla donde pasó]
**Acción:** [qué hiciste exactamente, paso a paso]
**Esperaba:** [qué debería haber pasado]
**Pasó:** [qué pasó en realidad]
**Datos:** [carta/mazo/ubicación involucrada, si aplica]
**Frecuencia:** [siempre / a veces / una sola vez]
**Screenshot/video:** [si podés adjuntarlo, mejor]
```

Si la app crashea (se cierra sola), agregar:
```
**Crash:** sí
**Momento exacto:** [justo cuando toqué X / mientras cargaba / al volver de Y]
```

---

## Áreas a testear

### 1. Autenticación
**Qué testear:**
- Login con credenciales correctas → debe entrar a la app
- Login con contraseña incorrecta → debe mostrar error, no crashear
- Cerrar sesión → debe volver al login sin datos residuales
- Abrir la app sin internet → debe mostrar error amigable, no pantalla en blanco

**Cómo hacerlo fallar:**
- Poner el teléfono en modo avión antes de loguear
- Escribir caracteres especiales en el campo email: `test@"evil".com`
- Escribir una contraseña de 1000 caracteres

---

### 2. Colección — Lista y filtros
**Qué testear:**
- Lista carga con todas las cartas
- Scroll hasta el fondo (¿carga más o se congela?)
- Filtrar por condición → resultado cambia
- Buscar por nombre parcial: "bolt" → aparece Lightning Bolt
- Buscar algo que no existe → muestra "sin resultados", no error

**Cómo hacerlo fallar:**
- Buscar con caracteres especiales: `%`, `'`, `<script>`, emojis 🃏
- Filtrar con todos los filtros activos al mismo tiempo
- Girar el teléfono mientras carga la lista

---

### 3. Colección — CRUD de items
**Qué testear:**
- Agregar una carta manualmente (sin escanear): nombre, cantidad, condición, idioma, foil
- Editar cantidad de una carta existente
- Cambiar la condición de Near Mint a Damaged
- Mover una carta a una ubicación
- Eliminar una carta → desaparece de la lista
- Tocar la miniatura de una carta → abre modal con imagen grande, pinch/zoom funciona

**Cómo hacerlo fallar:**
- Editar una carta y poner cantidad = 0
- Editar y poner cantidad = 9999
- Tocar editar y cerrar el sheet sin guardar → los datos no deben cambiar
- Eliminar una carta que está en un mazo → ¿qué pasa?

---

### 4. Ubicaciones (Contenedores)
**Qué testear:**
- Crear una ubicación nueva (nombre + tipo)
- Ver las cartas dentro de una ubicación
- Mover una carta de una ubicación a otra
- Eliminar una ubicación vacía → debe funcionar
- Intentar eliminar una ubicación con cartas → debe mostrar error

**Cómo hacerlo fallar:**
- Crear dos ubicaciones con el mismo nombre
- Crear una ubicación con nombre de 1 carácter
- Crear una ubicación con nombre de 300 caracteres

---

### 5. Mazos — General
**Qué testear:**
- Crear un mazo (nombre + juego + formato)
- Editar nombre del mazo
- Archivar un mazo → aparece tachado o en sección archivados
- Desarchivar → vuelve a la lista normal
- Eliminar un mazo → las cartas vuelven a la colección (sin mazo asignado)

**Cómo hacerlo fallar:**
- Crear dos mazos con el mismo nombre
- Editar el mazo y limpiar el nombre → ¿bloquea o guarda sin nombre?

---

### 6. Mazos — Vista de detalle
**Qué testear:**
- La lista de cartas muestra TODAS (no solo las primeras 20)
- Las miniaturas aparecen y al tocarlas abre el modal de imagen
- El separador Main Deck / Sideboard es correcto
- El contador "Cartas: X" refleja el total real incluyendo tierras

**Cómo hacerlo fallar:**
- Agregar 60+ cartas al mazo y verificar que aparecen todas
- Tocar la miniatura de una carta sin imagen (placeholder) → no debe crashear

---

### 7. Mazos — Selección de Comandante
**Qué testear:**
- Tocar la sección Comandante → abre el diálogo con todas las cartas del mazo
- Seleccionar una carta → aparece en la sección con su imagen
- Quitar el comandante → vuelve a "Tocá para seleccionar"
- Long press en la imagen del comandante → abre modal de imagen grande

**Cómo hacerlo fallar:**
- Intentar seleccionar comandante con el mazo vacío
- Seleccionar comandante, cerrar la app, volver → ¿se guardó?

---

### 8. Mazos — Agregar carta (botón ⊕)
**Qué testear:**
- Buscar "Lightning Bolt" → aparece en resultados
- Tocar un nombre → muestra versiones con miniatura y set
- Tocar una versión → pide cantidad → agregar → aparece en la lista del mazo
- Botón ← vuelve a la búsqueda sin cerrar el sheet
- Buscar algo inexistente → lista vacía, no error

**Cómo hacerlo fallar:**
- Buscar con 1 solo carácter → no debería buscar (mínimo 2)
- Buscar, seleccionar nombre, volver, buscar de nuevo → estado limpio
- Agregar 99 copias de una carta → ¿acepta? ¿da error?
- Buscar con el teclado en español con tildes: "Relámpago"

---

### 9. Mazos — Tierras básicas (FAB)
**Qué testear:**
- Al abrir el sheet, las tierras que ya están en el mazo muestran "En el mazo: X"
- Poner +5 Pantanos → confirmar → aparecen en la lista
- El total en el header se actualiza al volver
- Si ya tenés 10 Llanuras escaneadas (arte específica) → muestra "En el mazo: 10" y el contador arranca en 0

**Cómo hacerlo fallar:**
- Abrir el sheet, no agregar nada, cerrar → nada debe cambiar
- Agregar 100 de una tierra → ¿acepta?
- Abrir el sheet con el mazo vacío → debe cargar (existentes = 0) sin error

---

### 10. Escaneo OCR — Modo individual
**Qué testear:**
- Escanear una carta en buen estado, bien iluminada → detecta nombre y set
- El resultado muestra la carta correcta con imagen
- Tocar "Agregar a colección" → aparece en la lista
- Tocar "Ver versiones" → muestra todas las impresiones disponibles
- Escanear en condiciones malas (poca luz, ángulo) → debe mostrar candidatos o pedir reintento, no crashear

**Cómo hacerlo fallar:**
- Escanear una carta boca abajo
- Escanear una carta muy vieja (pre-2003, borde negro)
- Apuntar a algo que no es una carta (mesa, mano, pared)
- Escanear una carta con mucho brillo/reflejo (sleeve brillante)
- Moverse muy rápido mientras procesa

---

### 11. Escaneo OCR — Modo batch
**Qué testear:**
- Configurar lote con mazo destino
- Escanear 5 cartas seguidas → todas se agregan al mazo sin tener que re-seleccionar el destino
- El chip de lote activo muestra el nombre del mazo
- Quitar el lote → el chip desaparece

**Cómo hacerlo fallar:**
- Configurar lote con un mazo, escanear, eliminar ese mazo desde otra pantalla, volver a escanear
- Escanear muy rápido (antes de que termine de procesar la anterior)

---

### 12. Importación CSV/XLSX
**Qué testear:**
- Subir un CSV con columnas Name, Quantity → preview muestra las columnas detectadas
- Subir un XLSX → funciona igual que CSV
- Mapear columnas manualmente cuando no se detectan
- Iniciar importación → barra de progreso avanza → resumen final
- El WebSocket de progreso funciona (la barra avanza en tiempo real, no al final)

**Archivos de prueba para preparar:**
```csv
Name,Quantity,Condition
Lightning Bolt,4,near_mint
Swamp,20,near_mint
Black Lotus,1,mint
CartaQueNoExiste,2,near_mint
```

**Cómo hacerlo fallar:**
- CSV con 0 filas de datos (solo header)
- CSV con tildes y caracteres especiales en los nombres
- Cerrar la app durante la importación → ¿el job sigue? ¿qué pasa al volver?
- Subir un archivo .txt renombrado como .csv
- Subir un archivo de 900 filas (cerca del límite de 1000)
- Importar sin columna "name" mapeada → debe bloquear con error

---

### 13. Búsqueda semántica
**Qué testear:**
- Buscar "destroy all creatures" → muestra cartas de daño masivo (Wrath of God, etc.)
- Buscar en español "destruir todas las criaturas" → mismo resultado
- Buscar "criatura voladora azul" → muestra criaturas azules con vuelo
- Buscar "Serra Angel" → aparece exacta + similares

**Cómo hacerlo fallar:**
- Buscar una query muy larga (200+ caracteres)
- Buscar solo emojis: 🐲🔥
- Buscar y filtrar por colores + tipo al mismo tiempo

---

## Prioridad de testeo

| Prioridad | Área | Por qué |
|-----------|------|---------|
| 🔴 Alta | OCR batch + agregar al mazo | Flujo principal de uso |
| 🔴 Alta | Tierras básicas (sheet) | Recién implementado |
| 🔴 Alta | ⊕ Agregar carta al mazo | Recién implementado |
| 🟡 Media | Importación CSV | Flujo complejo, muchos edge cases |
| 🟡 Media | Lista del mazo completa | Fix de paginación reciente |
| 🟢 Baja | Auth, CRUD básico | Ya estable desde antes |

---

## Tips generales

- **Siempre probar con internet y sin internet** — muchos bugs aparecen offline
- **Girar el teléfono** durante cargas pesadas — causa crashes por estado perdido
- **Forzar cierre de la app** (swipe up en el task switcher) a la mitad de un flujo → al volver, ¿está el estado correcto?
- **Probar en el Motorola Edge 50 Pro** (3 cámaras) y en el GX290 — el OCR puede comportarse diferente
- Si algo falla **una sola vez**, anotarlo igual con "Frecuencia: una sola vez" — es info útil
