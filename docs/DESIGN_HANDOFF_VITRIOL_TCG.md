# Vitriol TCG — Design Handoff para Diseñadora

> **ESTADO DE IMPLEMENTACIÓN — Abril 2026**
>
> | Área | Estado |
> |------|--------|
> | Tokens de color, espaciado, radius, tipografía | ✅ `core/theme/vitriol_theme.dart` |
> | `ThemeData` M3 completo (AppBar, Cards, Inputs, Buttons, Nav, Sheets, Chips) | ✅ Implementado |
> | Fuentes Chakra Petch / IBM Plex Sans / IBM Plex Mono | ✅ via `google_fonts` |
> | Home "El Athanor" (dashboard KPIs + mazos + actividad reciente) | ✅ `features/home/home_screen.dart` |
> | `KpiCard`, `RarityBadge`, `LanguageBadge`, `EmptyState`, `DeckChip` | ✅ `features/shared/widgets/` |
> | `ScanOverlay` alquímico (retícula angular, esquinas `StrokeCap.square`) | ✅ Implementado |
> | Scan — todos los colores usan tokens Vitriol (sin `Colors.*` raw) | ✅ Implementado |
> | Login con símbolo alquímico custom (`CustomPainter`) | ✅ Implementado |
> | Drawer con nombres alquímicos (Materia Prima, El Crisol, El Ojo de Vitriol…) | ✅ Implementado |
> | `AlchemicalAvatar` + `AlchemicalTitle` en perfil | ✅ Implementado |
> | `ConditionBadge`, `LegalityBadge`, `SimilarityBadge` | ✅ Implementado |
> | `VitrioleSymbol` extraído a widget compartido (`features/shared/widgets/vitriol_symbol.dart`) | ✅ Implementado |
> | Scan — pantalla pre-permiso (rationale) con diseño custom (`_CameraRationaleSheet`) | ✅ `features/scan/scan_screen.dart` |
> | Scan — pantalla permiso denegado permanentemente (diseño alquímico) | ✅ `features/scan/scan_screen.dart` |
> | Empty states integrados en Collection, Search, Decks | ✅ Implementado — variante `searchPrompt` agregada a `EmptyState` |
> | Register screen con branding completo (símbolo + VITRIOL TCG + latín) | ✅ `features/auth/register_screen.dart` |
> | Onboarding (3 pasos) — ilustraciones `CustomPainter`, dots animados, persistencia via `AppPrefs` | ✅ `features/onboarding/onboarding_screen.dart` |
> | Splash screen animada (`FadeTransition`) con `VitrioleSymbol` + latín | ✅ `features/shared/widgets/splash_screen.dart` |
> | Migración `Colors.*` → tokens Vitriol (analysis_tab, validation_tab, badges, viewer, import) | ✅ 6 archivos — sin raw colors en UI |
> | `SkeletonBox` — loading placeholder con shimmer animado (fade 0.3→0.7, 900ms) | ✅ `features/shared/widgets/skeleton_box.dart` |
> | Migración `Colors.*` → tokens Vitriol (`search_screen` `_SourceBadge`, `collection_item_screen` zoom overlay) | ✅ 2 archivos — codebase 100% libre de raw colors |
> | La Bodega (`LocationCard`) — rediseño angular: `_TypeBadge` por tipo, color semántico, cantidad con fuente mono | ✅ `features/locations/widgets/location_card.dart` |
> | La Bodega (`LocationsScreen`) — toggle lista/grilla, AppBar con identidad alquímica, skeletons diferenciados | ✅ `features/locations/locations_screen.dart` |
> | Search (El Ojo) — filtros avanzados COLOR / RAREZA / TIPO / CMC (pills 0-6 + 7+, filtrado client-side) | ✅ `features/search/search_screen.dart` |
> | Search (El Ojo) — filtro Formato: UI implementada (`_buildFormatWrap`, `setFormatFilter`, `formatName` en `SearchState`) | ✅ `features/search/search_screen.dart` — datos bloqueados por re-index catálogo |
> | El Crisol (`DeckDetailScreen`) — split view 60%/40%, `AnimatedContainer` para panel búsqueda, tabs Main/Side/Commander | ✅ `features/decks/deck_detail_screen.dart` |
> | Perfil/Stats — gráficos breakdown color (`MtgManaColors`), tipo y set con `fl_chart` (`_StatsChartsCard`) | ✅ `features/profile/profile_screen.dart` |
> | Perfil/Stats — evolución temporal (`_TimelineSection`): `LineChart` mensual con tooltip, dots, área degradada; `CollectionTimelinePoint` en `models/auth.dart`; query `DATE_TRUNC` en library `repository.py`; campo `collection_timeline` en BFF `LibraryStatsResponse` | ✅ `features/profile/profile_screen.dart`, `models/auth.dart`, `library/db/repository.py`, `bff/api/routes/library.py` |
> | `CollectionItemScreen` — hero layout: `SliverAppBar` con imagen grande, badges condición/idioma/foil/cantidad, sección de datos/fechas, CTA "Agregar otra copia" | ✅ `features/collection/collection_item_screen.dart` |
> | `CollectionItemScreen` — set/artista en sección de datos (`set_name`, `artist` en `LibraryItemResponse`) | ✅ Library Service + BFF — `GET /library/items` devuelve `set_name` y `artist` desde `CatalogItem` |
> | Actividad reciente — endpoint audit log (`GET /library/audit`) | ✅ Library Service + BFF — entradas paginadas con filtro por acción (added/updated/removed) |
>
> **Pendiente de implementación** *(actualizado 2026-04-25)*
>
> | Área | Prioridad | Bloqueante |
> |------|-----------|------------|
> | Search (El Ojo) — filtro Formato: UI ✅ implementada, **falta datos** (re-importar catálogo + re-indexar vectores para poblar `legality`) | 🟡 Media | `POST /catalog/import` + re-index vectores |

> **Destinatario:** Diseñadora UI/UX
> **Plataforma principal:** Mobile (Flutter / Android + iOS)
> **Fecha:** Marzo 2026
> **Estado del proyecto:** App funcional en producción, necesita maquetado profesional

---

## 1. El Concepto y la Estética (El "Vibe")

### Nombre y Origen

**Vitriol TCG.** El vitriol en alquimia es la sustancia más corrosiva: el sulfato de cobre (vitriolo azul) y el ácido sulfúrico (aceite de vitriolo). No es accidental. Esta app es para coleccionistas serios, no para casual players. El nombre comunica precisión, profundidad y un cierto peligro.

Acrónimo alquímico: **V.I.T.R.I.O.L.** — *Visita Interiora Terrae Rectificando Invenies Occultum Lapidem* ("Visita el interior de la Tierra, y rectificando encontrarás la Piedra Oculta"). La app es el athanor: el horno donde la colección se transforma.

### Personalidad Visual

| Dimensión | Dirección |
|---|---|
| **Tono** | Oscuro, preciso, ceremonial sin ser kitsch |
| **Temperatura** | Fría con destellos de calor oxidado |
| **Textura** | Metal, vidrio, papel ennegrecido — nada de flat puro |
| **Referentes** | Darkroom fotográfico, laboratorio victoriano, cartelería industrial alemana, interfaz de un Bladerunner sin neones rosas |
| **Anti-referentes** | Fantasy heroica brillante, glassmorphism blanco, paletas pastel, gradientes suaves de Instagram |

### Paleta Propuesta

La paleta gira alrededor del vitriolo azul (sulfato de cobre) como color de acción, sobre un fondo de hierro frío.

#### Fondos (Bases)

| Rol | Hex | Descripción |
|---|---|---|
| `surface-deepest` | `#0A0A0C` | Negro casi absoluto con tinte acerado. Fondo de pantallas principales. |
| `surface-base` | `#111115` | Hierro oscuro. Cards, panels principales. |
| `surface-elevated` | `#1C1C22` | Superficie elevada (modales, sheets). |
| `surface-overlay` | `#25252D` | Inputs, dropdowns, elementos interactivos. |
| `border-dim` | `#2E2E38` | Bordes sutiles entre secciones. |
| `border-bright` | `#4A4A5A` | Bordes activos, separadores con peso. |

#### Acentos (Señales de vida)

| Rol | Hex | Descripción |
|---|---|---|
| `vitriol-primary` | `#00C9B0` | Vitriolo azul-verde. Color de acción principal: CTAs, selecciones, estados activos. |
| `vitriol-glow` | `#00FFD9` | Variante más brillante para hover/focus. Usar con moderación. |
| `vitriol-dim` | `#007A6C` | Tono apagado para chips inactivos, placeholders. |
| `rust-warning` | `#C84B31` | Óxido. Errores, estados destructivos, alertas críticas. |
| `rust-soft` | `#E8836A` | Advertencias menores, foil indicator. |
| `brass` | `#B87333` | Latón oxidado. Rarity especial (mythic, foil). Detalles ornamentales. |
| `ash` | `#8C8C9A` | Ceniza. Texto secundario, subtítulos, labels desactivados. |

#### Tipografía (sugerencia para exploración)

No prescribir font definitiva — la diseñadora debe proponer — pero el tono que busco:

- **Display / Titulares:** Una tipografía con personalidad industrial o con serifas lapidarias. Candidatas para explorar: *Chakra Petch*, *Bebas Neue*, *Orbitron*, *Cinzel* (para momentos más alquímicos), *Jost*.
- **Body / UI:** Sin serifa legible en tamaños pequeños. Candidatas: *Inter*, *IBM Plex Sans*, *Space Grotesk*.
- **Monoespaciada (códigos de carta, números de set):** *IBM Plex Mono*, *Fira Code*.

> **Regla tipográfica:** Nunca más de 2 families activas en pantalla. Display para nombres de cartas y títulos grandes. Body para todo lo demás.

### Lenguaje Visual

- **Bordes:** Duros, angulares. Sin border-radius mayor a 4px en containers principales. En cards de Magic se puede usar 8-10px para imitar la carta física.
- **Sombras:** No hay sombras suaves tipo Material Design. Si hay elevación, es mediante `border + background offset` o un sutil glow del color vitriol.
- **Íconos:** Lineales, peso medio, no rounded. Paquete sugerido: Phosphor Icons o iconos custom SVG con estética grabado/cincel.
- **Ornamentación:** Mínima y funcional. Donde aparezca un elemento decorativo (separador, esquina de panel), que evoque equipo de laboratorio o circuito arcano, nunca que sea gratuito.
- **Imágenes de cartas:** Son el único elemento colorido de la UI. La interfaz existe para enmarcar las cartas, no competir con ellas.

---

## 2. Flujos de Pantalla para Flutter (Mobile First)

> **Nota técnica para la diseñadora:** La app vive en Flutter. Pensar en **componentes reutilizables** desde el principio ahorra semanas. Cada pantalla es un ensamblaje de piezas, no un diseño único. Los breakpoints principales son 360px (Android compact) y 390px (iPhone 14 Pro).

---

### 2.1 Home — El Athanor

**Propósito:** Dashboard de estado de la colección. La primera pantalla que ves al entrar.

**Elementos clave:**
- **Header compacto:** Logo/nombre + avatar del usuario + ícono de notificaciones (futuro).
- **KPI Cards (fila horizontal scrolleable):**
  - Total de cartas en colección
  - Cartas únicas
  - Mazos activos
  - Valor estimado de colección (placeholder si no está disponible aún)
- **Acceso rápido a últimos mazos modificados:** Chips o cards pequeñas con nombre del mazo + cantidad de cartas + fecha de última edición. Tap → va directo al mazo.
- **Actividad reciente:** Lista corta (3-5 items) de últimas cartas agregadas con thumbnail + nombre + set.
- **FAB (Floating Action Button) persistente:** Botón de escanear (ícono de cámara). El gesto principal de la app.

**Tono:** Dense information, no vacía. Que se vea que hay datos.

---

### 2.2 El Escáner OCR — La Lupa del Alquimista

**Pantalla más crítica de la app. Es el diferencial.**

**Estado: Pre-permiso (Rationale) — diseño custom completo**
- Pantalla o modal que aparece la primera vez que el usuario intenta abrir el escáner.
- Debe explicar *por qué* se necesita la cámara, con personalidad: no el texto genérico de sistema.
- Elemento visual central: ilustración o ícono alquímico relacionado (lupa, ojo, retícula).
- CTA claro: "Activar cámara" → dispara el diálogo del sistema.
- Nota técnica: este estado es 100% diseño propio. El cuadro del sistema que aparece después (el "*¿Permitir acceso a la cámara?*" de Android/iOS) **no es personalizable** — es renderizado por el OS.

**Estado: Permiso denegado permanentemente**
- Si el usuario negó el permiso dos veces (Android) o fue a Configuración y lo desactivó, el sistema bloquea la solicitud. La app no puede volver a pedir permiso.
- Pantalla de bloqueo que reemplaza la vista de cámara: ícono de cámara bloqueada + mensaje explicativo + botón "Ir a Configuración del sistema".
- El botón lleva directo a la pantalla de permisos de la app en Configuración (esto sí es posible programáticamente).
- Tono: no culpar al usuario. Algo como "La cámara está desactivada para Vitriol. Activala desde Configuración para escanear cartas."

---

**Estado: Cámara activa**
- Vista de cámara **full-screen** sin chrome de sistema visible.
- **Overlay de enfoque:** Marco central que indica dónde apuntar. Estética de retícula/crosshair industrial, no el marco redondeado genérico de iOS. Sugerencia: esquinas en ángulo recto con engrosamiento, como una mira telescópica o un rectángulo grabado.
- Indicador de estado en la parte superior: "Apuntá al nombre de la carta" (texto mínimo, no intrusivo).
- Botón de captura manual en la parte inferior (además del auto-disparo).
- **Chip de Batch activo** (si está configurado): pequeño, pegado al borde superior-derecho, con el nombre del contenedor/mazo destino y un ícono para cambiarlo.

**Estado: Captura en proceso**
- Flash de pantalla sutil + vibración háptica al capturar.
- Mensaje overlay transitorio: "¡Capturado! Podés mover la cámara" — cámara sigue activa mientras el OCR procesa en el fondo.
- Spinner o barra de progreso discreta en el borde inferior.

**Estado: Resultado — Bottom Sheet**
- Sube desde abajo, ocupa ~85% de la pantalla.
- **Si la carta fue identificada automáticamente:** Muestra directo la vista "Agregar a colección" con la imagen de la carta, datos (set, número, rareza) y controles de cantidad/condición/foil/idioma.
- **Si hay múltiples coincidencias:** Lista de resultados de búsqueda con thumbnails.
- **Campo de búsqueda manual** siempre disponible (pre-rellenado con lo que detectó el OCR).
- Botón "Otra carta" visible para continuar escaneando sin cerrar.

---

### 2.3 Gestor de Contenedores — La Bodega

**Propósito:** Ver y navegar los contenedores físicos (cajas, carpetas, binders) donde se guardan las cartas.

**Vista lista de contenedores:**
- Cards con silueta de caja/carpeta (según tipo de contenedor). Formas duras, angulares.
- Nombre del contenedor + cantidad de cartas + ícono del tipo (binder, caja, sobre, etc.).
- Opción de grilla o lista.

**Vista detalle de contenedor:**
- Header con nombre + stats del contenedor.
- Lista/grilla de cartas en ese contenedor.
- Cada carta: thumbnail de imagen + nombre + set/número + cantidad.
- Acciones por carta: tap para ver detalles, swipe para editar.
- FAB para agregar carta manualmente o escanear directo a este contenedor.

**Navegación:** La app permite tener una carta en múltiples mazos y también en un contenedor físico. Un mismo item puede mostrar "Hay 2 en Contenedor A" y "Hay 1 en Mazo Commander". La vista debe comunicar esto sin confusión.

---

### 2.4 Mi Colección — El Grimorio

**Propósito:** Vista completa de todas las cartas del usuario, independientemente de dónde estén.

**Filtros y búsqueda:**
- Barra de búsqueda full-width arriba.
- Filtros rápidos en chips horizontales: Por contenedor / Por mazo / Foil only / Por idioma.
- Filtros avanzados colapsables: Color, Tipo, Set/Edición, Rareza, Condición.

**Lista de cartas:**
- Item por agrupación (misma carta, mismo set = 1 item aunque haya múltiples copias).
- Thumbnail + nombre + set + total de copias.
- Sub-texto con ubicación: "3 en Mazo Commander · 1 en Caja A" (puede ser multi-línea).
- Indicadores de estado: foil ✦, idioma, condición.

---

### 2.5 Buscador Semántico — El Ojo

**Propósito:** Buscar cartas en el catálogo completo (~112K cartas MTG) por texto libre o filtros. Tiene búsqueda semántica: "cartas que destruyan permanentes" funciona.

**Layout:**
- Barra de búsqueda prominente, full-width, con ícono que evoque "ojo" o "lupa alquímica".
- Texto placeholder: "Buscá por nombre, efecto, tipo..."
- Debajo: filtros visuales colapsables.

**Filtros visuales:**
- **Colores MTG:** Los 5 colores + incoloro, representados por sus símbolos (estos SVGs ya existen en el ecosistema MTG, son estándar). Multiple selección.
- **Tipo:** Criatura / Instant / Sorcery / Encantamiento / Artefacto / Tierra / Planeswalker — Chips seleccionables.
- **Rareza:** Íconos de rareza MTG (C/U/R/M) con color correspondiente.
- **Formato:** Chips de formato (Standard, Modern, Commander, etc.).
- **CMC (coste de maná):** Slider o pills numéricas 0-10+.

**Resultados:**
- Lista densa con thumbnail pequeño + nombre + tipo + rareza.
- Al tocar una carta: panel de detalle con imagen grande, texto de reglas, historial de precios (futuro), botón "Agregar a colección".

---

### 2.6 Deckbuilder — El Crisol

**Pantalla más compleja. Dividida en dos zonas.**

**Vista principal — Layout dividido (Split View):**

*Zona superior (60% de pantalla): El mazo actual*
- Nombre del mazo editable.
- Indicadores: total de cartas, legal en formato X / ilegal (con detalles).
- Lista del mazo agrupada por tipo: Criaturas / Hechizos / Tierras / Otros.
- Cada carta: cantidad (editable inline) + nombre + botón "−".
- Tabs: Main Deck / Sideboard / Comandante (si aplica).
- Análisis de mana curve: gráfico de barras compacto integrado (no tab separada), visible al hacer scroll.

*Zona inferior (40% de pantalla): El buscador*
- Campo de búsqueda + recomendaciones semánticas contextuales.
- Cards de resultado con acción rápida "+" para agregar al mazo.
- Filtros rápidos de color/tipo inline.

**Módulo de Exportación / Proxies (Transmutación):**
- Accesible desde el mazo (botón en header o menú de acciones).
- Opción 1: Exportar lista en texto (formato estándar para importar en Moxfield/Archidekt).
- Opción 2: Generar PDF de proxies para imprimir (ya existe en el backend).
- El ícono de este módulo debe evocar alquimia: un alambique, un símbolo de transmutación.

---

### 2.7 Pantallas de Soporte (no hero, pero necesarias)

| Pantalla | Notas |
|---|---|
| **Login / Registro** | Minimal. Email + contraseña. El branding hace el trabajo. |
| **Onboarding (3 pasos)** | Explicar los 3 gestos principales: escanear, organizar, construir mazos. Estilo diapositivas. |
| **Importar Colección** | Wizard de 3 pasos (ya implementado): subir CSV/XLSX → mapear columnas → elegir destino. Progress bar en tiempo real. |
| **Detalle de carta** | Imagen grande, datos técnicos, tus copias, precio de mercado (futuro). |
| **Configuración** | Cuenta, tema (modo oscuro es el default, ¿existe modo claro?), gestión de contenedores. |
| **Perfil / Stats** | Estadísticas de la colección: evolución temporal, breakdown por color/tipo/set. |

---

## 3. Sistema de Componentes — Piezas del Laboratorio

> Esto es lo que se traduce directamente a código Flutter. Cada componente necesita diseño completo.

### Componentes Primarios

| Componente | Descripción |
|---|---|
| **CardTile** | Item de carta en lista. Variantes: compact (solo nombre+qty), standard (con thumbnail), expanded (con sub-info de ubicación). |
| **DeckChip** | Chip pequeño con nombre de mazo/contenedor. Variantes: active (vitriol color), inactive (gris), batch (verde = batch activo). |
| **ScanOverlay** | El marco de la cámara con la retícula alquímica. Variantes: idle, scanning, success, error. |
| **BottomSheet de carta** | El sheet de resultado del OCR y de detalle de carta. |
| **FilterChip** | Chips de filtro multi-selección. Para colores MTG usa sus SVG canónicos. |
| **KPICard** | Card de dashboard con número grande + label + ícono. |
| **ManaCurveChart** | Gráfico de barras verticales para distribución de CMC. |
| **RarityBadge** | Indicador visual de rareza: C (gris) / U (azul acero) / R (brass) / M (rust-warning). |
| **LanguageBadge** | Pill con código de idioma: EN / ES / FR / JP / etc. |
| **ConditionBadge** | Pill con condición: NM / LP / MP / HP / DMG. Colores de semáforo. |
| **FAB Principal** | El botón de escanear. Prominente, siempre visible. Con estado de loading. |
| **EmptyState** | Pantalla vacía cuando no hay datos. Con mensaje y CTA. Debe tener personalidad — no el generic empty state. |

### Componentes de Formulario

| Componente | Variantes necesarias |
|---|---|
| **Input de texto** | Default / Focus / Error / Disabled |
| **Dropdown / Select** | Default / Open / Selected / Disabled |
| **Stepper de cantidad** | `[−] 3 [+]` — con límites visuales |
| **Switch / Toggle** | On / Off / Disabled (para Foil, Sideboard) |
| **Botón primario (FilledButton)** | Default / Hover / Pressed / Loading / Disabled |
| **Botón secundario (OutlinedButton)** | Default / Hover / Pressed / Disabled |
| **Botón destructivo** | Default / Pressed (para "Eliminar") |
| **TextButton / Link** | Default / Pressed |

---

## 4. Entregables Técnicos

> Lo que necesito para integrar el diseño en Flutter sin pérdidas de fidelidad.

### Formato de archivos

| Asset | Formato __REDACTADO_AUTH__ | Notas |
|---|---|---|
| **Todos los íconos** | SVG | Vectoriales, path limpio, sin efectos de capa. Nombrado semántico: `icon_scan.svg`, `icon_deck.svg`. |
| **Logo / Símbolo de app** | SVG + PNG 1024×1024 | El PNG es solo para el ícono de la app en stores. |
| **Ilustraciones / Ornamentación** | SVG | Si hay elementos decorativos vectoriales. |
| **Imágenes de fondo / texturas** | PNG o WebP | Máximo 200kb comprimido. |
| **Fuentes** | TTF o OTF | Incluir todos los weights usados. |

### Guía de Estilos (Design Tokens)

Necesito un documento (Figma, PDF o MD) con:

- **Paleta completa:** Nombre semántico + Hex + uso. Ej: `vitriol-primary: #00C9B0 — CTAs, selecciones activas`.
- **Tipografía:** Family + weight + size + line-height para cada rol (Display XL, Display L, Title M, Body M, Body S, Label, Caption, Monospace).
- **Espaciado:** Sistema de 4px o 8px base. Definir la escala: `space-xs: 4px`, `space-sm: 8px`, `space-md: 16px`, etc.
- **Border radius:** Por tipo de componente.
- **Sombras y elevación:** Especificar si se usan y cómo.

### Estados de componentes (obligatorio)

**Por cada componente interactivo, entregar:**

1. **Default** — estado normal en reposo
2. **Hover / Focus** — cuando el dedo está sobre él (en mobile, es el estado de "pressed" visual)
3. **Pressed / Active** — al toque
4. **Loading** — cuando ejecuta una acción asíncrona (spinner embebido o skeleton)
5. **Disabled** — no disponible
6. **Error** — cuando la acción falló o el input es inválido
7. **Success** — confirmación de acción exitosa (especialmente importante en el flujo de escaneo)

> **Por qué importa:** En Flutter, los widgets tienen `MaterialState` que mapea exactamente a estos estados. Si el diseño no los define, el resultado final parece incompleto o usa los defaults del sistema.

### Especificaciones de animaciones

No hace falta un prototipo interactivo completo, pero sí:

- **Transiciones entre pantallas:** ¿Slide? ¿Fade? ¿Un emerge desde el FAB?
- **El Bottom Sheet del escáner:** Velocidad de apertura, easing. Debe sentirse como una placa de metal que se levanta, no una sábana flotando.
- **Feedback de escaneo exitoso:** ¿Flash? ¿Cambio de color del overlay? ¿Animación del marco?
- **Loading states:** ¿Skeleton screens (preferible) o spinner genérico?

### Entrega en Figma (recomendado)

Si la entrega es en Figma:

- Usar **variables de Figma** (no estilos legacy) para los tokens de color y tipografía.
- Organizar frames por pantalla con nombre descriptivo.
- Usar **componentes con variants** para los estados (Default/Hover/Loading/etc.).
- Una página de **Component Library** separada de las pantallas.
- Una página de **Design Tokens** con la paleta y escala tipográfica.

---

## Apéndice: Contexto Técnico de la App

> Para que entiendas las limitaciones y posibilidades antes de diseñar.

### Qué ya está implementado (funcional, sin diseño final)

- Escaneo OCR de cartas (cámara en tiempo real, detección automática)
- Colección CRUD completa
- Contenedores físicos (cajas, binders)
- Deckbuilder con validación de formatos
- Búsqueda semántica (IA) y por texto
- Importación CSV/XLSX de colecciones existentes
- Generación de PDFs de proxies
- Auth completo (login, registro, JWT)
- Soporte multi-idioma en cartas: EN, ES, FR, DE, IT, PT, JP, RU, KO

### Plataformas objetivo

- **Android** (prioridad 1): API 24+ (Android 7.0+)
- **iOS** (prioridad 2): iOS 14+
- **Web** (ya existe en SvelteKit, no es foco del handoff)

### Restricciones técnicas relevantes

- **Modo oscuro es el modo principal.** Si se propone modo claro, no es prioritario.
- **Las imágenes de cartas son externas** (Scryfall CDN). El diseño debe contemplar estados de carga (placeholder) y error.
- **El escaneo requiere permiso de cámara.** El flujo de pedir permiso necesita diseño.
- **Sin internet, la app funciona parcialmente** (datos en caché). No es foco inicial pero a tener en cuenta para estados offline.

---

*Documento preparado por el equipo de desarrollo — Vitriol TCG — Marzo 2026*
