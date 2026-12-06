# Vitriol TCG — Plan de Implementación del Diseño

> Referencia: `docs/DESIGN_HANDOFF_VITRIOL_TCG.md`
> Última actualización: 2026-04-13

---

## Contexto

La app era funcional pero usaba Material Design estándar con azul genérico (`#1565C0`).
Los Pasos 1 y 2 están completos. El sistema de tokens y componentes base están en producción.

---

## Pasos

### Paso 1 — Theme Foundation ✅
**Archivos modificados/creados:**
- `mobile/lib/core/theme/vitriol_theme.dart` ← nuevo
- `mobile/lib/app.dart` ← actualizado
- `mobile/pubspec.yaml` ← agregado `google_fonts: ^6.2.1`

**Qué se implementó:**

| Clase | Contenido |
|---|---|
| `VitrioleColors` | 17 tokens de color del handoff (fondos, acentos, texto) |
| `VitrioleSpacing` | Escala 4/8/16/24/32/48 px |
| `VitrioleRadius` | `sharp=2`, `card=4`, `physCard=8`, `chip=4`, `button=4`, `input=4` |
| `VitrioleFont` | Getters via `google_fonts`: display=Chakra Petch, body=IBM Plex Sans, mono=IBM Plex Mono |
| `_buildTextTheme()` | TextTheme completo: IBM Plex Sans base, Chakra Petch para display/headline/titleLarge |
| `VitrioleTheme.dark` | ThemeData con 14 sub-themes: AppBar, Card, Input, FilledButton, OutlinedButton, TextButton, NavigationBar, BottomSheet, Chip, Dialog, Divider, ListTile, ProgressIndicator, FAB, Switch, Drawer, SnackBar, PopupMenu |

`app.dart` fuerza `ThemeMode.dark` y usa `VitrioleTheme.dark` para ambos themes.

---

### Paso 2 — Componentes atómicos ✅
**Archivos modificados:**
- `mobile/lib/features/collection/widgets/condition_badge.dart`
- `mobile/lib/features/scan/widgets/scan_overlay.dart`
- `mobile/lib/features/shared/widgets/app_scaffold.dart`

**Qué se implementó:**

**`ConditionBadge`** — semáforo sobre paleta Vitriol:
- Mint / NM → `vitriolPrimary` (#00C9B0)
- LP → `brass` (#B87333)
- MP → `rustSoft` (#E8836A)
- HP / Damaged → `rustWarning` (#C84B31)
- Fallback → `ash` (antes: `Colors.grey`)

**`ScanOverlay`** — retícula industrial:
- Color fijo `VitrioleColors.vitriolPrimary` (desacoplado del theme)
- `StrokeCap.square` (antes: `StrokeCap.round`)
- Marco rectangular sin radio (antes: `Radius.circular(8)`)
- Fondo 55% opacidad (antes: 40%)
- Borde del marco con `vitriolDim` apagado — protagonismo solo en las esquinas
- Esquinas: 28px, strokeWidth 4px (antes: 24px, 3px)
- Texto guía en uppercase con `letterSpacing: 1.5` en color `ash`

**`AppScaffold`** — `DecoratedBox` con `BorderSide(color: borderDim)` en la parte superior de la NavigationBar.

---

### Paso 3 — Pantallas de autenticación ⬜
**Archivos a modificar:**
- `mobile/lib/features/auth/login_screen.dart`
- `mobile/lib/features/auth/register_screen.dart`
- `mobile/lib/features/auth/forgot_password_screen.dart`

**Qué cambiar:**

- **Logo:** El `Icons.style` (ícono de Material) se reemplaza con un widget `_VitrioleSymbol`
  que dibuja con `CustomPaint` un símbolo alquímico provisional hasta tener el SVG definitivo.
  No crear un archivo nuevo — widget privado dentro del screen.
- **Título "Vitriol TCG":** Aplicar `Theme.of(context).textTheme.headlineMedium`
  (ya usa Chakra Petch via el Paso 1). Agregar `letterSpacing: 3` y `color: textPrimary`.
- **Subtítulo:** Color `ash` explícito (`VitrioleColors.ash`).
- **Inputs:** Heredan `InputDecorationTheme` del Paso 1 automáticamente (sin cambio de código).
- **Botones:** Heredan `FilledButtonTheme` y `TextButtonTheme` automáticamente.
- **Scaffold body:** El fondo ya es `surfaceDeepest` vía `scaffoldBackgroundColor` del theme.
  Solo verificar que no haya `color:` hardcodeado.
- **Padding superior:** Reemplazar `SizedBox(height: 48)` fijo por un espaciado proporcional
  que posicione el logo en el tercio superior de la pantalla.

---

### Paso 4 — Collection screen + ItemCard ⬜
**Archivos a modificar:**
- `mobile/lib/features/collection/widgets/item_card.dart`
- `mobile/lib/features/collection/widgets/collection_stats_bar.dart`
- `mobile/lib/features/collection/collection_screen.dart`

**Qué cambiar:**

**`ItemCard`:**
- `borderRadius: 12` → `VitrioleRadius.physCard` (8px) — imita esquina carta física
- El gradient del bottom de la imagen debe apuntar a `VitrioleColors.surfaceBase` explícito
  (actualmente usa `scheme.surface.withOpacity(0.9)` — el nuevo theme lo resuelve bien,
  pero hacer explícito es más robusto)
- Badge de variantes (contador): `vitriolPrimary` con `surfaceDeepest` como color de texto
- Foil badge: `brass` con `opacity(0.15)` de fondo, `brass` como color de texto/ícono
  (antes: `Colors.amber`)
- Ícono de placeholder (sin imagen): `Icons.style_outlined` → considerar ícono más
  neutral, mismo color `ash`

**`CollectionStatsBar`:** Aplicar `VitrioleFont.display` en los números grandes si no lo hace
ya vía el theme (usar `textTheme.headlineSmall`).

**`CollectionScreen`:** Verificar que el `AppBar` no tenga colores hardcodeados.
El theme ya lo cubre.

---

### Paso 5 — Scan screen completo ✅
**Archivos modificados:**
- `mobile/lib/features/shared/widgets/scan_placeholder_screen.dart`
- `mobile/lib/features/scan/widgets/scan_result_sheet.dart`
- `mobile/lib/features/scan/widgets/batch_config_sheet.dart`
- `mobile/lib/features/scan/widgets/quick_add_form.dart`
- `mobile/lib/features/scan/scan_screen.dart`

Rationale y permiso denegado con diseño alquímico custom (`_CameraRationaleSheet`).
Todos los colores usan tokens Vitriol — sin `Colors.*` raw.

---

### Paso 6 — Home/Dashboard "El Athanor" ✅
**Archivos creados/modificados:**
- `mobile/lib/features/home/home_screen.dart` ← creado
- `mobile/lib/core/router/app_router.dart` ← ruta `/` actualizada
- `mobile/lib/features/shared/widgets/kpi_card.dart` ← creado

KPICards con Chakra Petch, mazos recientes con `DeckChip`, actividad reciente
vía audit log (`GET /library/audit`). FAB persistente de escaneo.

---

### Paso 7 — Pulido restante ✅
**Archivos revisados/modificados:**
- `mobile/lib/features/profile/profile_screen.dart`
- `mobile/lib/features/decks/widgets/deck_card.dart`
- `mobile/lib/features/decks/widgets/legality_badge.dart`
- `mobile/lib/features/shared/widgets/app_drawer.dart`
- `mobile/lib/features/shared/widgets/similarity_badge.dart`
- `mobile/lib/core/theme/vitriol_theme.dart` — `MtgManaColors` centralizados
- `mobile/lib/features/search/search_screen.dart` — tokens `MtgManaColors.*`

Codebase 100% libre de raw `Colors.*` y `Color(0x...)` fuera del theme.

---

### Pasos adicionales completados (post-plan original)
- Onboarding (3 pasos) con `CustomPainter` e ilustraciones por paso ✅
- Splash screen animada con `VitrioleSymbol` ✅
- `SkeletonBox` con shimmer animado ✅
- `EmptyState` con variante `searchPrompt` ✅
- `VitrioleSymbol` extraído a widget compartido ✅
- `AlchemicalAvatar` + `AlchemicalTitle` en perfil ✅
- La Bodega (`LocationCard`, `LocationsScreen`) — toggle lista/grilla ✅
- `CollectionItemScreen` — hero layout con `SliverAppBar` ✅
- Drawer con nombres alquímicos (Materia Prima, El Crisol…) ✅
- Migración completa `Colors.*` → tokens Vitriol en todo el codebase ✅
- El Crisol (`DeckDetailScreen`) — split view 60/40, `AnimatedContainer` 40%, tabs Main/Side/Commander ✅
- Perfil/Stats — gráficos de breakdown color/tipo/set con `fl_chart` (`_StatsChartsCard`) ✅
- Search (El Ojo) — UI filtro Formato implementada (`_buildFormatWrap`, `setFormatFilter`) ✅
- Perfil — evolución temporal: `_TimelineSection` con `LineChart`, `CollectionTimelinePoint` en modelo, query `GROUP BY DATE_TRUNC('month', ...)` en repository ✅

---

### Pendiente (al 2026-04-25)

| Ítem | Área bloqueante | Detalle |
|---|---|---|
| Search — filtro Formato con datos reales | **Backend/datos** | UI lista. Requiere `POST /catalog/import` + re-indexar vectores para poblar `legality` en catálogo |

---

## Assets pendientes

| Asset | Uso | Estado |
|---|---|---|
| Logo / símbolo alquímico SVG | Login, splash, AppBar home | ⏳ Pendiente diseñadora |
| Íconos SVG custom (scan, deck, collection) | NavigationBar + acciones | ⏳ Pendiente diseñadora |
| Logo PNG 1024×1024 | App icon (stores) | ⏳ Pendiente diseñadora |

> **Tipografía resuelta:** `google_fonts ^6.2.1` instalado. Chakra Petch + IBM Plex Sans + IBM Plex Mono activos sin bundlear archivos.

---

## Progreso

| Paso | Estado | Archivos |
|---|---|---|
| 1 — Theme Foundation | ✅ | `core/theme/vitriol_theme.dart`, `app.dart`, `pubspec.yaml` |
| 2 — Componentes atómicos | ✅ | `condition_badge.dart`, `scan_overlay.dart`, `app_scaffold.dart` |
| 3 — Auth screens | ✅ | `login_screen.dart`, `register_screen.dart`, `forgot_password_screen.dart` |
| 4 — Collection + ItemCard | ✅ | `item_card.dart`, `collection_stats_bar.dart`, `collection_screen.dart` |
| 5 — Scan screen | ✅ | `scan_placeholder_screen.dart`, `scan_result_sheet.dart`, `scan_screen.dart` |
| 6 — Home/Dashboard | ✅ | `home_screen.dart`, `app_router.dart`, `kpi_card.dart` |
| 7 — Pulido | ✅ | `deck_card.dart`, `legality_badge.dart`, `app_drawer.dart`, `similarity_badge.dart`, `MtgManaColors` |
