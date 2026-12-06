# Plan de Migración a Flutter

> **Fases 0-3 COMPLETADAS** — La app Flutter está funcional con: login/register, CRUD colección, escaneo OCR, contenedores, mazos, búsqueda semántica y drawer. Fases 4 (HarmonyOS) y 5 (stores) permanecen pendientes. Este documento es el más actualizado de los docs de frontend. Ver `mobile/lib/` para el código actual.

**Proyecto:** ProyectoMagicTCG | **Fecha:** 2026-02-18 | **Actualizado:** 2026-02-26 (Fase 2 completa, mejoras cámara) | **Autor:** Claude Code

---

## Estado actual

| Fase | Estado | Entregable |
|------|--------|------------|
| Fase 0 — Setup + auth | ✅ Completa | Login, register, JWT refresh, infinite scroll colección, APK debug |
| Fase 1 — CRUD Colección | ✅ Completa (2026-02-24) | CRUD completo, stats, filtros, detalle, form add/edit, haptics |
| Fase 2 — Escaneo OCR | ✅ Completa (2026-02-25) | ScanScreen + OCR pipeline + cámara optimizada + CardImageViewer |
| Fase 3 — Contenedores, Mazos, Búsqueda, Drawer | ✅ Completa (2026-02-24) | ABM Locations, ABM Decks, Búsqueda semántica, AppDrawer, Perfil |
| Fase 4 — HarmonyOS | ⏳ Pendiente | Build en HarmonyOS NEXT |
| Fase 5 — Polish y publicación | ⏳ Pendiente | Play Store, App Store, AppGallery |

---

## Visión general

La arquitectura objetivo es **dual-platform**:

| Plataforma | Stack | Propósito |
|---|---|---|
| **Web** | SvelteKit (actual) | Dashboard de cuenta, suscripciones, gestión avanzada |
| **Mobile** | Flutter | Android, iOS, HarmonyOS — experiencia nativa |

El backend **no cambia**. Toda la migración es exclusivamente de frontend móvil.

---

## Por qué Flutter para este proyecto

- Un solo codebase cubre Android, iOS y HarmonyOS (via flutter-ohos)
- Dart es tipado y estructuralmente similar a TypeScript — la curva es baja dado el stack actual
- El patrón de stores (Svelte) mapea directamente a Riverpod (Flutter)
- La API REST con JWT no requiere cambios — el contrato está bien definido
- Los plugins de cámara, haptics y OCR tienen equivalentes directos y maduros

---

## Qué NO cambia

- Toda la arquitectura de microservicios
- Los endpoints del BFF (`/api/v1/...`)
- El contrato de autenticación JWT (login, refresh, logout)
- El esquema de datos (tipos, condiciones, formatos de respuesta)
- La lógica del OCR backend
- La búsqueda semántica y full-text

---

## Stack tecnológico Flutter

### Lenguaje y plataformas objetivo

```
Dart 3.x
Flutter 3.x (stable channel)
├── Android (oficial)
├── iOS (oficial)
└── HarmonyOS NEXT (flutter-ohos — fork oficial de Huawei)
```

### Dependencias principales

| Categoría | Paquete | Equivalente actual |
|---|---|---|
| **HTTP client** | `dio` | `fetch` + `client.ts` |
| **State management** | `riverpod` + `flutter_riverpod` | Svelte stores |
| **Navegación** | `go_router` | SvelteKit file-based routing |
| **Almacenamiento seguro** | `flutter_secure_storage` | `localStorage` (tokens) |
| **Preferencias** | `shared_preferences` | `localStorage` (usuario cacheado) |
| **Cámara** | `camera` | `@capacitor/camera` + `@capgo/camera-preview` |
| **Recorte de imagen** | `flutter_image_cropper` | `image-crop.ts` |
| **Haptics** | `HapticFeedback` (built-in) | `@capacitor/haptics` |
| **Serialización JSON** | `json_serializable` + `freezed` | Interfaces TypeScript |
| **Íconos** | `lucide_flutter` o `material_symbols_icons` | `lucide-svelte` |
| **Infinite scroll** | `infinite_scroll_pagination` | IntersectionObserver manual |
| **Imágenes de red** | `cached_network_image` | `<img src={...}>` |
| **Debounce** | `rxdart` (o manual con `Timer`) | debounce en `SearchBar.svelte` |

### Para HarmonyOS específicamente

```yaml
# No hay paquetes extra — flutter-ohos es un fork del engine de Flutter
# El código Dart es idéntico en las tres plataformas
# Solo el toolchain de compilación difiere
```

---

## Estructura del proyecto Flutter

```
mobile/                              # Directorio raíz (paralelo a frontend/)
├── pubspec.yaml
├── lib/
│   ├── main.dart                    # ✅ Entry point + ProviderScope
│   ├── app.dart                     # ✅ MaterialApp + GoRouter
│   │
│   ├── core/
│   │   ├── api/
│   │   │   ├── client.dart          # ✅ Dio client con JWT + refresh
│   │   │   ├── auth_interceptor.dart # ✅ Maneja 401 + token refresh
│   │   │   └── api_error.dart       # ✅ ApiError model + parseDioError()
│   │   ├── auth/
│   │   │   └── token_storage.dart   # ✅ flutter_secure_storage wrapper
│   │   ├── config/
│   │   │   └── app_config.dart      # ✅ API_BASE_URL desde --dart-define
│   │   └── router/
│   │       └── app_router.dart      # ✅ GoRouter + auth guard + /collection/:id
│   │
│   ├── models/                      # ✅ Dart data classes con freezed
│   │   ├── auth.dart                # ✅ LoginRequest, TokenResponse, UserResponse
│   │   ├── library.dart             # ✅ LibraryItem, AddLibraryItemRequest,
│   │   │                            #    UpdateLibraryItemRequest, Location,
│   │   │                            #    LibraryStats, LocationType
│   │   ├── search.dart              # ✅ CardSearchResult, SemanticSearchResult,
│   │   │                            #    SemanticSearchResponse, CardVersion,
│   │   │                            #    CollectionPrinting, CollectionSearchResult,
│   │   │                            #    CollectionSearchResponse
│   │   ├── game.dart                # ✅ Game, GameFormat
│   │   ├── deck.dart                # ✅ Deck, CreateDeckRequest, UpdateDeckRequest,
│   │   │                            #    DeckStats
│   │   └── ocr.dart                 # ✅ OcrResponse, SetInfo, OcrCandidate (Fase 2)
│   │
│   ├── services/                    # ✅ Capa de red
│   │   ├── auth_service.dart        # ✅ login(), register(), refresh(), me()
│   │   ├── library_service.dart     # ✅ getItems(), addItem(), updateItem(),
│   │   │                            #    deleteItem(), getStats(), getLocations()
│   │   ├── location_service.dart    # ✅ CRUD locations + getLocationItems()
│   │   ├── deck_service.dart        # ✅ CRUD decks + getDeckItems() + getDeckStats()
│   │   ├── game_service.dart        # ✅ getGames(), getFormats()
│   │   ├── search_service.dart      # ✅ getCardNames(), getCardVersions(),
│   │   │                            #    searchCatalog(), searchCollection()
│   │   └── ocr_service.dart         # ✅ extractText() con data URL (Fase 2)
│   │
│   ├── providers/                   # ✅ Riverpod providers
│   │   ├── auth_provider.dart       # ✅ AuthNotifier + currentUserProvider
│   │   ├── library_provider.dart    # ✅ LibraryNotifier con filtros, stats,
│   │   │                            #    locations, addItem, applyFilters
│   │   ├── location_provider.dart   # ✅ LocationNotifier (CRUD)
│   │   ├── deck_provider.dart       # ✅ DeckNotifier (CRUD + toggleShowArchived)
│   │   └── search_provider.dart     # ✅ SearchNotifier (catalog/collection scope,
│   │                                #    game filter, debounce)
│   │
│   ├── features/
│   │   ├── auth/
│   │   │   ├── login_screen.dart    # ✅
│   │   │   └── register_screen.dart # ✅ con validación en tiempo real
│   │   ├── collection/
│   │   │   ├── collection_screen.dart       # ✅ FAB, filtros, stats, tap, drawer
│   │   │   ├── collection_item_screen.dart  # ✅ Detalle + editar + eliminar
│   │   │   └── widgets/
│   │   │       ├── item_card.dart           # ✅ Dismissible + InkWell onTap
│   │   │       ├── item_form_sheet.dart     # ✅ Add/edit con búsqueda debounced
│   │   │       │                            #    + selector de versiones + deck dropdown
│   │   │       ├── collection_filters_sheet.dart  # ✅ Condición, foil, ubicación
│   │   │       └── collection_stats_bar.dart      # ✅ ítems / cartas / foil chips
│   │   ├── decks/
│   │   │   ├── decks_screen.dart            # ✅ Lista + FAB + toggle archivados
│   │   │   ├── deck_detail_screen.dart      # ✅ Stats + items + archivar + eliminar
│   │   │   └── widgets/
│   │   │       ├── deck_card.dart           # ✅ Card con badge archivado + popup
│   │   │       └── deck_form_sheet.dart     # ✅ Add/edit: nombre, juego, formato,
│   │   │                                    #    descripción, ubicación
│   │   ├── locations/
│   │   │   ├── locations_screen.dart        # ✅ Lista + FAB + pull-to-refresh
│   │   │   ├── location_detail_screen.dart  # ✅ Header + items + editar + eliminar
│   │   │   └── widgets/
│   │   │       ├── location_card.dart       # ✅ Card con icono tipo + popup
│   │   │       └── location_form_sheet.dart # ✅ Add/edit: nombre, tipo, descripción
│   │   ├── profile/
│   │   │   └── profile_screen.dart          # ✅ Info usuario + logout con confirmación
│   │   ├── scan/                    # ✅ Fase 2 completa (2026-02-25)
│   │   │   ├── scan_screen.dart             # ✅ Camera + permiso + portrait lock
│   │   │   ├── utils/
│   │   │   │   └── image_crop.dart          # ✅ cropToCardRegion() 5:7
│   │   │   └── widgets/
│   │   │       ├── scan_overlay.dart        # ✅ CustomPainter marco 5:7
│   │   │       ├── scan_result_sheet.dart   # ✅ 3 vistas: search/versions/quickAdd
│   │   │       ├── card_match_list.dart     # ✅ Lista coincidencias OCR
│   │   │       └── quick_add_form.dart      # ✅ Formulario rápido
│   │   ├── search/
│   │   │   └── search_screen.dart   # ✅ Búsqueda semántica catálogo + colección,
│   │   │                            #    SegmentedButton scope, FilterChip juego,
│   │   │                            #    SimilarityBadge, debounce 400ms
│   │   └── shared/
│   │       └── widgets/
│   │           ├── app_scaffold.dart        # ✅ Wrapper de pantalla autenticada
│   │           ├── app_drawer.dart          # ✅ NavigationDrawer con todas las secciones
│   │           ├── splash_screen.dart       # ✅
│   │           ├── card_image_viewer.dart   # ✅ Modal zoom/pinch para ver cartas
│   │           └── error_snackbar.dart      # ✅ showErrorSnackBar + showSuccessSnackBar
│   │                                        #    con 12 traducciones de password
│
├── android/                         # ✅ Android project
├── ios/                             # ✅ iOS project
└── test/                            # ⏳ Pendiente
```

**Notas de implementación vs diseño original:**
- `quantity_selector.dart` y `condition_badge.dart` no se crearon como archivos separados — la lógica vive inline en `item_form_sheet.dart` e `item_card.dart` respectivamente (suficiente para la complejidad actual)
- `location.dart` no se creó separado — `Location`, `LibraryStats`, `LocationType` se agregaron a `library.dart`
- `collection_filters.dart` → implementado como `collection_filters_sheet.dart` (bottom sheet)
- `collection_stats.dart` → implementado como `collection_stats_bar.dart`

---

## Mapeo de conceptos Svelte → Flutter/Riverpod

### State management

```
Svelte writable store         →  Riverpod AsyncNotifier / Notifier
Svelte derived store          →  Riverpod Provider (computed)
$store (auto-subscribe)       →  ref.watch(provider) en ConsumerWidget
store.subscribe(fn)           →  ref.listen(provider, (prev, next) => ...)
get(store)                    →  ref.read(provider)
```

**Ejemplo concreto — authStore:**

```typescript
// Svelte (actual)
const store = writable<AuthState>(initial);
export const authStore = {
  subscribe: store.subscribe,
  async login(email, password) {
    const tokens = await loginApi(email, password);
    store.update(s => ({ ...s, ...tokens }));
  }
};
export const isAuthenticated = derived(store, s => !!s.accessToken && !!s.user);
```

```dart
// Flutter (equivalente)
@riverpod
class AuthNotifier extends _$AuthNotifier {
  @override
  AuthState build() => AuthState.initial();

  Future<void> login(String email, String password) async {
    state = state.copyWith(loading: true);
    final tokens = await ref.read(authServiceProvider).login(email, password);
    state = state.copyWith(tokens: tokens, loading: false);
  }
}

// Derived (computed):
@riverpod
bool isAuthenticated(Ref ref) {
  final auth = ref.watch(authNotifierProvider);
  return auth.accessToken != null && auth.user != null;
}
```

---

### HTTP client + JWT refresh

```typescript
// Svelte (actual) — client.ts
// Intercepta 401, hace refresh, reintenta la request original
// Deduplica refreshes concurrentes con refreshPromise
```

```dart
// Flutter — auth_interceptor.dart (Dio interceptor)
class AuthInterceptor extends QueuedInterceptorsWrapper {
  // QueuedInterceptorsWrapper serializa el refresh automáticamente
  // (no hace falta implementar deduplicación manualmente)

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401) {
      final newToken = await ___REDACTADO_REFRESH_TOKEN__();
      if (newToken != null) {
        // Reintentar request original con nuevo token
        final opts = err.requestOptions..headers['Authorization'] = 'Bearer $newToken';
        final response = await dio.fetch(opts);
        return handler.resolve(response);
      }
      // Refresh fallido → logout
      ref.read(authNotifierProvider.notifier).logout();
    }
    handler.next(err);
  }
}
```

La mecánica es equivalente pero más limpia: `QueuedInterceptorsWrapper` de Dio serializa los refreshes concurrentes automáticamente, sin necesidad del `refreshPromise` manual del `client.ts` actual.

---

### Almacenamiento de tokens

```typescript
// Svelte (actual)
localStorage.setItem('mtcg_access_token', token);
// Problema: localStorage en WebView no es seguro en Android
```

```dart
// Flutter
// flutter_secure_storage usa Android Keystore / iOS Keychain / OHOS KeyStore
final storage = FlutterSecureStorage();
await storage.write(key: 'access_token', value: token);
final token = await storage.read(key: 'access_token');
// Más seguro que localStorage
```

---

### Navegación

```
SvelteKit file-based routing   →  GoRouter
/collection                    →  GoRoute(path: '/collection', ...)
/collection/[id]               →  GoRoute(path: '/collection/:id', ...)
goto('/login')                 →  context.go('/login')
Layout groups (app)            →  ShellRoute (comparte BottomNav)
Auth guard (+layout.svelte)    →  GoRouter redirect callback
```

**Configuración de GoRouter:**

```dart
final router = GoRouter(
  redirect: (context, state) {
    final isAuth = ref.read(isAuthenticatedProvider);
    final isPublic = ['/login', '/register'].contains(state.uri.path);
    if (!isAuth && !isPublic) return '/login';
    if (isAuth && isPublic) return '/';
    return null;
  },
  routes: [
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),
    ShellRoute(               // Equivalente a (app) layout group
      builder: (_, __, child) => AppScaffold(child: child),
      routes: [
        GoRoute(path: '/', builder: (_, __) => const DashboardScreen()),
        GoRoute(
          path: '/collection',
          builder: (_, __) => const CollectionScreen(),
          routes: [
            GoRoute(path: ':id', builder: (_, state) =>
              CollectionItemScreen(id: state.pathParameters['id']!)),
          ],
        ),
        // ... resto de rutas
      ],
    ),
  ],
);
```

---

### Cámara y flujo de escaneo

El flujo es idéntico al actual, traducido a Flutter:

```
ScanScreen
  └─ ScannerView (usa plugin camera)
      └─ Usuario captura foto
          └─ ScanScreen.handleCapture(XFile)
              ├─ flutter_image_cropper → recorte 5:7
              ├─ OcrService.extractText(base64, 'auto') → BFF OCR
              └─ Abre ScanResultSheet (bottom sheet)
                  ├─ Exact match por set_code + collector_number
                  ├─ Fallback a búsqueda por nombre
                  ├─ Selector de versión
                  └─ QuickAddForm → LibraryService.addItem()
```

**Diferencia clave:** En lugar de `@capgo/camera-preview` (que renderiza detrás del WebView), Flutter usa el plugin `camera` nativo directamente con `CameraPreview` widget — más limpio, sin hacks de transparencia.

---

### Haptics

```typescript
// Svelte (actual)
Haptics.impact({ style: ImpactStyle.Light });
Haptics.notification({ type: NotificationType.Success });
```

```dart
// Flutter (built-in, sin paquete extra)
HapticFeedback.lightImpact();
HapticFeedback.mediumImpact();
HapticFeedback.heavyImpact();
HapticFeedback.vibrate();

// Para notification-style (no hay equivalente directo built-in)
// Opción: paquete vibration para patrones custom
```

HarmonyOS: `HapticFeedback` de Flutter funciona en flutter-ohos sin cambios de código.

---

## Mapeo completo de componentes

| Componente Svelte | Widget Flutter | Notas |
|---|---|---|
| `BottomNav.svelte` | `NavigationBar` + `ShellRoute` | Widget nativo de Material 3 |
| `Drawer.svelte` | `NavigationDrawer` | Widget nativo, swipe incluido |
| `TopBar.svelte` | `AppBar` | Nativo |
| `ItemCard.svelte` | `ItemCard` (custom widget) | Card con imagen, nombre, badges |
| `ItemFormModal.svelte` | `DraggableScrollableSheet` | Bottom sheet con scroll |
| `QuantitySelector.svelte` | `QuantitySelector` (custom) | Row con IconButtons |
| `ConditionBadge.svelte` | `Chip` o custom | Material 3 Chip |
| `SwipeableItem.svelte` | `Dismissible` | Built-in en Flutter |
| `Filters.svelte` | `FilterSheet` (custom) | Bottom sheet con FilterChips |
| `Toast.svelte` | `SnackBar` o custom overlay | SnackBar para mensajes simples |
| `LoadingState.svelte` | `LinearProgressIndicator` | Nativo |
| `Skeleton.svelte` | `Shimmer` (paquete shimmer) | Efecto shimmer estándar |
| `ErrorMessage.svelte` | Custom `ErrorWidget` | Con botón retry |
| `ConfirmModal.svelte` | `AlertDialog` | Built-in |
| `DeleteConfirmModal.svelte` | Custom `AlertDialog` con TextField | |
| `EmptyState.svelte` | Custom `EmptyState` | Column con icon + texto + CTA |
| `ScannerView.svelte` | `CameraPreview` | Plugin camera, nativo |
| `ScanOverlay.svelte` | `CustomPaint` o `Stack` + `ClipPath` | Overlay con recorte |
| `CaptureControls.svelte` | Row con `FloatingActionButton` | |
| `ScanResultModal.svelte` | `DraggableScrollableSheet` | Bottom sheet |
| `SimilarityBadge.svelte` | `Chip` con color condicional | |
| `CardSearchInput.svelte` | `SearchBar` + `Autocomplete` | Material 3 SearchBar |

---

## Modelos de datos (types.ts → Dart)

Los modelos TypeScript se convierten directamente con `freezed` + `json_serializable`:

```typescript
// TypeScript (actual)
interface LibraryItem {
  id: string;
  catalog_item_id: string;
  canonical_name: string;
  quantity: number;
  condition: CardCondition;
  foil: boolean;
  location_id: string | null;
  deck_id: string | null;
  image_uri: string | null;
}
```

```dart
// Dart (equivalente)
@freezed
class LibraryItem with _$LibraryItem {
  const factory LibraryItem({
    required String id,
    required String catalogItemId,
    required String canonicalName,
    required int quantity,
    required CardCondition condition,
    required bool foil,
    String? locationId,
    String? deckId,
    String? imageUri,
  }) = _LibraryItem;

  factory LibraryItem.fromJson(Map<String, dynamic> json) =>
      _$LibraryItemFromJson(json);
}

enum CardCondition {
  mint, nearMint, lightlyPlayed, moderatelyPlayed, heavilyPlayed, damaged
}
```

`freezed` genera automáticamente: `copyWith()`, `==`, `hashCode`, `toString()`. El equivalente directo al patrón de TypeScript readonly interfaces.

---

## Estrategia de migración por fases

### ✅ Fase 0 — Setup (sin tocar la app actual)
- ✅ Crear directorio `mobile/` en la raíz del repo
- ✅ Inicializar proyecto Flutter (Flutter 3.24, Dart 3.5)
- ✅ Configurar `pubspec.yaml` con todas las dependencias
- ✅ Implementar `core/api/client.dart` (Dio + interceptor JWT)
- ✅ Implementar modelos base (`auth.dart`, `library.dart`) + servicios
- ✅ Auth screens (Login, Register) con validación en tiempo real
- ✅ App shell (`app_scaffold.dart`, splash)
- ✅ `CollectionScreen` con paginación infinita y swipe-to-delete
- ✅ `ItemCard` con imagen (`CachedNetworkImage`)
- ✅ APK debug distribuible vía ngrok
- ⏳ CI: build Android + iOS en paralelo (pendiente)
- ⏳ flutter-ohos toolchain (pendiente, documentar en `docs/HARMONYOS_SETUP.md`)

**Entregable:** Un proyecto Flutter que puede hacer login y llamar a la API. ✅

---

### ✅ Fase 1 — Flujo de colección (feature crítica) — completada 2026-02-24
- ✅ Auth screens ya presentes desde Fase 0
- ✅ App shell funcional desde Fase 0
- ✅ `CollectionScreen` con paginación infinita (Fase 0) + FAB, filtros activos badge, tap en carta
- ✅ `ItemCard` con imagen + `InkWell` para tap
- ✅ `ItemFormSheet` (agregar con búsqueda debounced + selector de versiones / editar)
- ✅ `CollectionFiltersSheet` (condición, foil, ubicación)
- ✅ `SwipeToDelete` (Dismissible, Fase 0) con haptic `selectionClick`
- ✅ `CollectionStatsBar` (total ítems, total cartas, foil)
- ✅ `CollectionItemScreen` (detalle con imagen grande, info, editar, eliminar con confirmación)
- ✅ Modelos nuevos: `Location`, `LibraryStats`, `LocationType`, `CardVersion`
- ✅ Servicios nuevos/ampliados: `getStats()`, `getLocations()`, `search_service.dart`
- ✅ `LibraryNotifier` ampliado: `addItem()`, `loadStats()`, `loadLocations()`, `applyFilters()`, `clearFilters()`
- ✅ Router: ruta `/collection/:id` anidada en ShellRoute
- ✅ Haptics: `lightImpact` (abrir form), `mediumImpact` (eliminar)
- ✅ Success SnackBars: "✓ Carta agregada", "✓ Cambios guardados"
- ✅ `showSuccessSnackBar()` helper + 12 traducciones de errores de contraseña

**Entregable:** CRUD completo de la colección, usable en demo. ✅

---

### ✅ Fase 2 — Escaneo OCR (feature estrella) — completada 2026-02-25
- ✅ `models/ocr.dart`: `OcrResponse`, `SetInfo`, `OcrCandidate`
- ✅ `services/ocr_service.dart`: `extractText()` con data URL
- ✅ `providers/scan_provider.dart`: `ScanState`, `ScanNotifier` (session counters)
- ✅ `features/scan/scan_screen.dart`: CameraPreview con permiso runtime
- ✅ `features/scan/utils/image_crop.dart`: `cropToCardRegion()` ratio 5:7
- ✅ `features/scan/widgets/scan_overlay.dart`: CustomPainter con marco 5:7
- ✅ `features/scan/widgets/scan_result_sheet.dart`: 3 vistas (search/versions/quickAdd)
- ✅ `features/scan/widgets/card_match_list.dart`: Lista de coincidencias OCR
- ✅ `features/scan/widgets/quick_add_form.dart`: Formulario rápido post-escaneo
- ✅ Dependencias: `camera: ^0.11.0+2`, `image_picker`, `permission_handler`, `image`
- ✅ Exact match flow: `setCode + collectorNumber` → `GET /search/by-set`
- ✅ Tests: 21 nuevos (8 models + 5 services + 8 providers)

**Mejoras de cámara (2026-02-26):**
- ✅ `ResolutionPreset.max` para máxima calidad OCR
- ✅ Auto-focus con punto central + botón de refocus manual
- ✅ Heurística para seleccionar cámara principal (sensorOrientation=90, ID más bajo)
- ✅ Orientación portrait bloqueada durante escaneo
- ✅ Aspect ratio correcto sin estirar (LayoutBuilder + FittedBox)
- ⚠️ Issue conocido: Enfoque puede no ser óptimo en todos los dispositivos

**CardImageViewer (2026-02-26):**
- ✅ `features/shared/widgets/card_image_viewer.dart`: Modal con zoom/pinch
- ✅ Integrado en: search_screen, item_card, collection_item_screen, scan_result_sheet, quick_add_form, item_form_sheet

**Entregable:** Flujo completo de escaneo de cartas. ✅

---

### ✅ Fase 3 — Locations, Decks, Búsqueda Semántica + Drawer — completada 2026-02-24
- ✅ Bug fixes: `getLocations()` (array plano), `getCardVersions()` (key `versions`), `CardVersion` campos
- ✅ Bug fixes críticos de startup: Riverpod init race condition, GoRouter/Riverpod timing
- ✅ Bug fixes @JsonKey: todos los modelos (auth, library, game) con snake_case correcto
- ✅ `models/deck.dart`: `Deck`, `CreateDeckRequest`, `UpdateDeckRequest`, `DeckStats`
- ✅ `models/search.dart`: nuevos `CollectionPrinting`, `CollectionSearchResult`, `CollectionSearchResponse`
- ✅ `services/location_service.dart`: CRUD + `getLocationItems()`
- ✅ `services/deck_service.dart`: CRUD + `getDeckItems()` + `getDeckStats()`
- ✅ `services/game_service.dart`: `getGames()`, `getFormats()`
- ✅ `search_service.dart`: `searchCatalog()`, `searchCollection()`
- ✅ `providers/location_provider.dart`: `LocationNotifier`
- ✅ `providers/deck_provider.dart`: `DeckNotifier` con `toggleShowArchived()`
- ✅ `providers/search_provider.dart`: `SearchNotifier` (scope catálogo/colección, filtro por juego)
- ✅ `app_drawer.dart`: drawer con nav a todas las secciones
- ✅ `scan_placeholder_screen.dart`: placeholder "Próximamente"
- ✅ `profile_screen.dart`: info usuario + logout con confirmación
- ✅ Locations: `LocationsScreen`, `LocationDetailScreen`, `LocationCard`, `LocationFormSheet`
- ✅ Decks: `DecksScreen`, `DeckDetailScreen`, `DeckCard`, `DeckFormSheet`
- ✅ Search: `SearchScreen` con SegmentedButton, FilterChips, SimilarityBadge
- ✅ `collection_screen.dart`: drawer agregado
- ✅ `item_form_sheet.dart`: deck dropdown (mutuamente exclusivo con ubicación)

**Entregable:** Feature parity con la app Svelte actual. ✅

---

### Fase 4 — HarmonyOS
- Instalar flutter-ohos SDK
- Build de prueba en emulador HarmonyOS NEXT
- Verificar plugins (camera, haptics, secure storage) en HarmonyOS
- Ajustes específicos de plataforma si hacen falta
- Publicación en AppGallery

**Nota:** No hay código diferente por plataforma, salvo posibles ajustes de permisos en `ohos/entry/src/main/module.json5` (equivalente al `AndroidManifest.xml`).

---

### Fase 5 — Polish y publicación
- Deep linking
- Notificaciones push (si se requiere)
- Onboarding para nuevos usuarios
- App icons y splash screen para cada plataforma
- Publicación en Google Play, App Store, AppGallery

---

## Decisiones técnicas importantes

### ¿Por qué Riverpod y no Bloc/GetX?

- **Bloc**: Más verboso, diseñado para casos con muchos eventos explícitos. Los stores actuales son más simples (método → state update directo).
- **GetX**: Anti-pattern, muy mágico, difícil de testear.
- **Riverpod**: Mapea exactamente al patrón actual (store con métodos + derived state), tipado fuerte, excelente para testing, es el recomendado por la comunidad Flutter hoy.

### ¿Por qué GoRouter y no Navigator 2.0 directo?

- Navigator 2.0 puro es complejo y verboso.
- GoRouter es el router oficial mantenido por el Flutter team.
- Soporta deep linking, nested navigation (ShellRoute ≈ layout groups de SvelteKit) y redirect callbacks para auth guard.

### ¿Por qué Dio y no http?

- El `client.ts` actual tiene interceptores de JWT refresh con deduplicación. Dio soporta esto nativamente con `QueuedInterceptorsWrapper`.
- Con el paquete `http` básico hay que implementar todo manualmente.

### flutter_secure_storage vs SharedPreferences para tokens

Siempre `flutter_secure_storage` para tokens. Usa el keystore del sistema operativo (Android Keystore, iOS Keychain, HarmonyOS KeyStore) — no localStorage del WebView que es accesible en texto plano en algunos escenarios.

---

## División de responsabilidades entre plataformas

| Feature | SvelteKit Web | Flutter Mobile |
|---|---|---|
| Login / Register | ✅ | ✅ |
| Dashboard colección | ✅ | ✅ |
| Escaneo OCR | ❌ (limitado) | ✅ |
| Búsqueda semántica | ✅ | ✅ |
| **Gestión de cuenta** | ✅ (exclusivo) | ❌ o solo-lectura |
| **Suscripciones / Billing** | ✅ (exclusivo) | ❌ o link al web |
| **Admin / Analytics** | ✅ (futuro) | ❌ |
| Decks y Locations | ✅ | ✅ |
| Multi-TCG | ✅ | ✅ |

La razón de dejar gestión de cuenta y suscripciones en la web:
- Apple y Google cobran 30% de comisión en pagos in-app — integrar un sistema de billing nativo implica ese costo
- La web permite usar Stripe directamente sin comisión
- La gestión de cuenta tiene formularios complejos (datos de pago, historial de facturas) que son más cómodos en pantalla grande

---

## Consideraciones de HarmonyOS

### flutter-ohos — estado actual

- Repositorio: `https://gitee.com/openharmony-sig/flutter_samples`
- Engine fork: `https://gitee.com/openharmony-sig/flutter`
- Mantenido por Huawei + comunidad OpenHarmony
- Soporta HarmonyOS NEXT (sin compatibilidad Android)
- Requiere DevEco Studio (IDE de Huawei, basado en IntelliJ)

### Diferencias operativas

| Aspecto | Android/iOS | HarmonyOS |
|---|---|---|
| Toolchain | Flutter CLI estándar | `ohpm` + DevEco Studio |
| Package manager | pub.dev | pub.dev (mismo) |
| Permisos | AndroidManifest / Info.plist | module.json5 |
| Distribución | Play Store / App Store | AppGallery |
| Keystore | Android Keystore / Keychain | HarmonyOS KeyStore |

### Plugins con soporte HarmonyOS confirmado

- `camera`: ✅ (flutter-ohos mantiene fork)
- `flutter_secure_storage`: ✅ (soportado)
- `go_router`: ✅ (pure Dart, sin código nativo)
- `riverpod`: ✅ (pure Dart)
- `dio`: ✅ (pure Dart)
- `cached_network_image`: ✅ (pure Dart)

### Plugins a verificar

- `flutter_image_cropper`: Verificar compatibilidad — tiene código nativo
- `vibration`: Verificar si HapticFeedback built-in funciona en HarmonyOS

---

## Estructura de directorios final del repo

```
ProyectoMagicTCG/
├── frontend/          # SvelteKit — WEB (no tocar)
├── mobile/            # Flutter — Android + iOS + HarmonyOS (NUEVO)
├── microservices/     # Backend (no cambia)
├── packages/          # Paquetes compartidos backend (no cambia)
├── infra/             # Docker, NATS, PostgreSQL (no cambia)
└── docs/
    ├── FLUTTER_MIGRATION_PLAN.md   # Este archivo
    ├── HARMONYOS_SETUP.md          # Pendiente: setup de flutter-ohos
    └── ...
```

---

## Próximos pasos inmediatos

**Fase 4 — HarmonyOS** *(próxima)*:
1. Instalar flutter-ohos SDK
2. Build de prueba en emulador HarmonyOS NEXT
3. Verificar plugins (camera, haptics, secure storage)
4. Ajustes de permisos en `ohos/entry/src/main/module.json5`

**Mejoras pendientes de cámara:**
- Investigar `FocusMode.macro` o focus continuo para texto cercano
- Probar en más dispositivos para validar heurística de cámara principal
- Considerar exposición manual para condiciones de luz variables

**Pendiente técnico:**
- CI: build Android + iOS en paralelo (GitHub Actions)
- Documentar setup flutter-ohos en `docs/HARMONYOS_SETUP.md`
- Tests de integración (integration_test/)

---

## Referencias

- flutter-ohos engine: https://gitee.com/openharmony-sig/flutter
- GoRouter docs: https://pub.dev/packages/go_router
- Riverpod docs: https://riverpod.dev
- Dio interceptors: https://pub.dev/packages/dio
- flutter_secure_storage: https://pub.dev/packages/flutter_secure_storage
- freezed + json_serializable: https://pub.dev/packages/freezed
