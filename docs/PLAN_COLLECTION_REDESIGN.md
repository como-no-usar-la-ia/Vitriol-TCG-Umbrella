# Plan: Rediseño de Colección + Caché Hive

**Fecha:** 2026-02-27
**Estado:** ✅ Completado

## Implementación real

### Archivos creados
| Archivo | Descripción |
|---------|-------------|
| `lib/models/cached_library_item.dart` | Modelo Hive (typeId: 0) con todos los campos de LibraryItem + metadata de paginación |
| `lib/services/library_cache_service.dart` | Servicio de caché con `getPage`, `storePage`, `updateItem`, `invalidateItem`, `clearForFilter` |
| `lib/features/collection/widgets/quantity_selector.dart` | Widget +/- para cantidad |
| `lib/features/collection/widgets/condition_badge.dart` | Badge con colores por condición (M, NM, LP, MP, HP, D) |

### Archivos modificados
| Archivo | Cambios |
|---------|---------|
| `pubspec.yaml` | Agregado: hive ^2.2.3, hive_flutter ^1.1.0, path_provider ^2.1.1, hive_generator ^2.0.1 |
| `lib/main.dart` | Inicialización de Hive + provider override para LibraryCacheService |
| `lib/providers/library_provider.dart` | Cache-first loading, sliding window (3 páginas RAM), `updateItemQuantity()`, campo `updatingItemId` |
| `lib/features/collection/collection_screen.dart` | CustomScrollView + SliverGrid responsive (1/2/3 cols), `mainAxisExtent` fijo |
| `lib/features/collection/widgets/item_card.dart` | Diseño vertical: imagen 150px + info 80px, BackdropFilter blur, altura fija 230px |
| `lib/features/collection/widgets/collection_stats_bar.dart` | Cards horizontales con iconos grandes |

### Tests
| Test file | Cantidad |
|-----------|----------|
| `test/services/library_cache_service_test.dart` | 13 tests |
| `test/providers/library_provider_test.dart` | 17 tests |
| `test/widgets/collection/collection_screen_test.dart` | 5 tests |

### Diseño final de ItemCard
- **Altura fija:** 230px (150px imagen + 80px info)
- **Imagen:** `Alignment(0, -0.5)` para mostrar artwork superior
- **Gradient fade:** en bottom de imagen hacia `surface.withOpacity(0.9)`
- **Foil badge:** `Colors.amber.withOpacity(0.2)` esquina superior derecha
- **Info section:** `BackdropFilter` blur + fondo translúcido `surface.withOpacity(0.85)`
- **Contenido:** nombre (12px) + xN + condición + icon foil + ubicación (10-11px)

### Caché Hive
- **Cache-first:** Intenta caché antes de API
- **Ventana deslizante:** Max 3 páginas en RAM (~60 items)
- **Background refresh:** Actualiza caché silenciosamente
- **filterHash:** Separa caché por combinación de filtros
- **Max disco:** 50 páginas (~1000 items)

---

Rediseñar la pantalla de colección en Flutter para:
1. **UI moderna** similar a Svelte (grid responsive, tarjetas visuales)
2. **Caché con Hive** para persistencia offline y control de memoria
3. **Ventana deslizante** para no saturar RAM en colecciones grandes

---

## Fase 1: Dependencias y modelos Hive

### 1.1 Agregar dependencias
```yaml
# pubspec.yaml
dependencies:
  hive_flutter: ^1.1.0
  hive: ^2.2.3

dev_dependencies:
  hive_generator: ^2.0.1
  build_runner: ^2.4.0
```

### 1.2 Modelo Hive para LibraryItem
Nuevo archivo: `lib/models/cached_library_item.dart`

```dart
@HiveType(typeId: 0)
class CachedLibraryItem extends HiveObject {
  @HiveField(0) late String id;
  @HiveField(1) late String catalogCardId;
  @HiveField(2) late String cardName;
  @HiveField(3) String? imageUri;
  @HiveField(4) late int quantity;
  @HiveField(5) String? condition;
  @HiveField(6) String? language;
  @HiveField(7) late bool isFoil;
  @HiveField(8) String? locationId;
  @HiveField(9) String? locationName;
  @HiveField(10) String? deckId;
  @HiveField(11) String? deckName;
  @HiveField(12) late String createdAt;
  @HiveField(13) late String updatedAt;
  @HiveField(14) late int pageNumber;      // Para paginación
  @HiveField(15) late int positionInPage;  // Orden dentro de página
  @HiveField(16) late String filterHash;   // Hash de filtros activos

  // Conversión desde/hacia modelo API
  factory CachedLibraryItem.fromApi(LibraryItem item, int page, int pos, String hash);
  LibraryItem toLibraryItem();
}
```

### 1.3 Servicio de caché
Nuevo archivo: `lib/services/library_cache_service.dart`

```dart
class LibraryCacheService {
  static const String _boxName = 'library_cache';
  static const int _maxCachedPages = 50;  // ~1000 items max en disco
  HiveBox<CachedLibraryItem>? _box;

  Future<void> init() async;
  Future<void> cachePage(List<LibraryItem> items, int page, String filterHash);
  Future<List<LibraryItem>> getPage(int page, String filterHash);
  Future<void> clearCache();
  Future<void> invalidateItem(String itemId);
  String generateFilterHash(String? condition, bool? foil, String? locationId, String? search);
}
```

---

## Fase 2: Provider refactorizado con caché

### 2.1 Nuevo estado con ventana deslizante
Modificar: `lib/providers/library_provider.dart`

```dart
@freezed
class LibraryState with _$LibraryState {
  const factory LibraryState({
    @Default([]) List<LibraryItem> visibleItems,   // Solo items en viewport
    @Default(0) int total,
    @Default(1) int currentPage,
    @Default(false) bool isLoading,
    @Default(false) bool hasMore,
    String? error,
    @Default([]) List<Location> locations,
    LibraryStats? stats,
    @Default('') String searchQuery,
    String? filterCondition,
    bool? filterFoil,
    String? filterLocationId,

    // Nuevos campos para ventana deslizante
    @Default(1) int firstVisiblePage,   // Primera página cargada en RAM
    @Default(1) int lastVisiblePage,    // Última página cargada en RAM
    @Default(3) int maxPagesInRam,      // ~60 items en RAM máximo
  }) = _LibraryState;
}
```

### 2.2 Notifier con lógica de caché

```dart
class LibraryNotifier extends StateNotifier<LibraryState> {
  final LibraryService _service;
  final LibraryCacheService _cache;
  static const _pageSize = 20;

  LibraryNotifier(this._service, this._cache) : super(const LibraryState());

  /// Carga desde caché primero, luego API si es necesario
  Future<void> loadFirstPage({String? search}) async {
    final filterHash = _cache.generateFilterHash(...);

    // Intentar cargar de caché
    final cached = await _cache.getPage(1, filterHash);
    if (cached.isNotEmpty) {
      state = state.copyWith(
        visibleItems: cached,
        currentPage: 1,
        firstVisiblePage: 1,
        lastVisiblePage: 1,
        isLoading: false,
      );
      // Background refresh para actualizar datos
      _backgroundRefresh(1, filterHash);
      return;
    }

    // Sin caché, ir a API
    await _fetchFromApi(1, filterHash);
  }

  /// Carga siguiente página (con verificación de límite RAM)
  Future<void> loadNextPage() async {
    if (state.isLoading || !state.hasMore) return;

    final nextPage = state.currentPage + 1;
    final filterHash = _cache.generateFilterHash(...);

    // Si excede límite de páginas en RAM, descartar las más antiguas
    if (nextPage - state.firstVisiblePage >= state.maxPagesInRam) {
      _evictOldestPage();
    }

    // Intentar caché primero
    final cached = await _cache.getPage(nextPage, filterHash);
    if (cached.isNotEmpty) {
      state = state.copyWith(
        visibleItems: [...state.visibleItems, ...cached],
        currentPage: nextPage,
        lastVisiblePage: nextPage,
      );
      _backgroundRefresh(nextPage, filterHash);
      return;
    }

    await _fetchFromApi(nextPage, filterHash);
  }

  /// Scroll hacia arriba - recupera páginas anteriores desde caché
  Future<void> loadPreviousPage() async {
    if (state.firstVisiblePage <= 1) return;

    final prevPage = state.firstVisiblePage - 1;
    final filterHash = _cache.generateFilterHash(...);

    final cached = await _cache.getPage(prevPage, filterHash);
    if (cached.isNotEmpty) {
      // Si excede límite, descartar página más reciente
      if (state.lastVisiblePage - prevPage >= state.maxPagesInRam) {
        _evictNewestPage();
      }

      state = state.copyWith(
        visibleItems: [...cached, ...state.visibleItems],
        firstVisiblePage: prevPage,
      );
    }
  }

  void _evictOldestPage() {
    final itemsToKeep = state.visibleItems.skip(_pageSize).toList();
    state = state.copyWith(
      visibleItems: itemsToKeep,
      firstVisiblePage: state.firstVisiblePage + 1,
    );
  }

  void _evictNewestPage() {
    final itemsToKeep = state.visibleItems.take(
      state.visibleItems.length - _pageSize
    ).toList();
    state = state.copyWith(
      visibleItems: itemsToKeep,
      lastVisiblePage: state.lastVisiblePage - 1,
    );
  }

  Future<void> _backgroundRefresh(int page, String filterHash) async {
    // Refresh silencioso sin mostrar loading
    try {
      final result = await _service.getItems(page: page, ...);
      await _cache.cachePage(result.items, page, filterHash);
      // Actualizar solo si los datos son diferentes
    } catch (_) {
      // Ignorar errores en background refresh
    }
  }
}
```

---

## Fase 3: Rediseño de UI (estilo Svelte)

### 3.1 Nuevo layout de colección
Modificar: `lib/features/collection/collection_screen.dart`

**Cambios principales:**
- Grid responsive (1-2-3 columnas según ancho)
- Stats como cards horizontales arriba (similar a Svelte)
- Search bar prominente con botón "Agregar" integrado
- Filtros como chips colapsables
- Swipe-to-delete en tarjetas

```dart
Widget _buildBody(LibraryState state) {
  return RefreshIndicator(
    onRefresh: _onRefresh,
    child: CustomScrollView(
      controller: _scrollController,
      slivers: [
        // Stats en horizontal scroll
        SliverToBoxAdapter(
          child: _buildStatsSection(state.stats),
        ),

        // Search + Add button
        SliverToBoxAdapter(
          child: _buildSearchBar(),
        ),

        // Filter chips
        SliverToBoxAdapter(
          child: _buildFilterChips(),
        ),

        // Grid de cartas
        SliverPadding(
          padding: const EdgeInsets.all(8),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildItemCard(state.visibleItems[index]),
              childCount: state.visibleItems.length,
            ),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 200,  // Ancho máximo por card
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.65,   // Proporción carta MTG
            ),
          ),
        ),

        // Loading indicator al final
        if (state.hasMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    ),
  );
}
```

### 3.2 Nueva tarjeta visual (ItemCard rediseñado)
Modificar: `lib/features/collection/widgets/item_card.dart`

**Diseño estilo Svelte:**
- Imagen ocupa ~60% de la tarjeta
- Info compacta abajo con badges
- Quantity selector inline (+/-)
- Badge foil con icono de estrella
- Condición con color coding
- Ubicación con icono

```dart
Widget build(BuildContext context) {
  return Dismissible(
    key: Key(item.id),
    direction: DismissDirection.endToStart,
    background: _buildDeleteBackground(),
    confirmDismiss: (_) => _confirmDelete(),
    onDismissed: (_) => onDelete(),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Imagen (60% altura)
          Expanded(
            flex: 6,
            child: Stack(
              children: [
                CachedNetworkImage(
                  imageUrl: item.imageUri ?? '',
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _buildSkeleton(),
                ),
                // Foil badge
                if (item.isFoil)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: _buildFoilBadge(),
                  ),
              ],
            ),
          ),

          // Info (40% altura)
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nombre (max 2 líneas)
                  Text(
                    item.cardName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),

                  // Quantity + Condition row
                  Row(
                    children: [
                      _buildQuantitySelector(),
                      const SizedBox(width: 8),
                      _buildConditionBadge(),
                    ],
                  ),

                  const Spacer(),

                  // Ubicación
                  if (item.locationName != null)
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined, size: 14, color: colors.onSurfaceVariant),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            item.locationName!,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
```

### 3.3 Stats section horizontal
Nuevo archivo: `lib/features/collection/widgets/collection_stats_row.dart`

```dart
Widget _buildStatsSection(LibraryStats? stats) {
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        _StatCard(
          icon: Icons.style,
          label: 'Cartas',
          value: stats?.totalCards.toString() ?? '0',
          color: colors.primary,
        ),
        const SizedBox(width: 12),
        _StatCard(
          icon: Icons.inventory_2,
          label: 'Items',
          value: stats?.totalItems.toString() ?? '0',
          color: colors.secondary,
        ),
        const SizedBox(width: 12),
        _StatCard(
          icon: Icons.star,
          label: 'Foils',
          value: stats?.foilItems.toString() ?? '0',
          color: Colors.amber,
        ),
      ],
    ),
  );
}
```

### 3.4 Search bar integrada
```dart
Widget _buildSearchBar() {
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Buscar carta...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onSubmitted: (value) => _search(value),
          ),
        ),
        const SizedBox(width: 8),
        FloatingActionButton.small(
          onPressed: _openAddSheet,
          child: const Icon(Icons.add),
        ),
      ],
    ),
  );
}
```

---

## Fase 4: Inicialización de Hive

### 4.1 Main.dart
Modificar: `lib/main.dart`

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializar Hive
  await Hive.initFlutter();
  Hive.registerAdapter(CachedLibraryItemAdapter());
  // Otros adapters...

  final cacheService = LibraryCacheService();
  await cacheService.init();

  runApp(ProviderScope(
    overrides: [
      libraryCacheProvider.overrideWithValue(cacheService),
    ],
    child: const MyApp(),
  ));
}
```

---

## Archivos nuevos/modificados

| Archivo | Acción | Descripción |
|---------|--------|-------------|
| `pubspec.yaml` | Modificar | Agregar hive_flutter, hive_generator |
| `lib/models/cached_library_item.dart` | Nuevo | Modelo Hive para caché |
| `lib/services/library_cache_service.dart` | Nuevo | Lógica de caché |
| `lib/providers/library_provider.dart` | Refactor | Ventana deslizante + caché |
| `lib/features/collection/collection_screen.dart` | Refactor | Grid layout, nueva UI |
| `lib/features/collection/widgets/item_card.dart` | Refactor | Diseño estilo Svelte |
| `lib/features/collection/widgets/collection_stats_row.dart` | Nuevo | Stats horizontales |
| `lib/main.dart` | Modificar | Init Hive |

---

## Estimación

| Fase | Tiempo | Complejidad |
|------|--------|-------------|
| Fase 1: Hive setup | 2-3h | Media |
| Fase 2: Provider refactor | 3-4h | Media-Alta |
| Fase 3: UI redesign | 4-5h | Media |
| Fase 4: Integración | 1-2h | Baja |
| **Total** | **10-14h** | |

---

## Riesgos y mitigaciones

| Riesgo | Mitigación |
|--------|------------|
| Hive genera código lento | Usar `build_runner` con `--delete-conflicting-outputs` |
| Scroll up no carga página anterior | Implementar listener bidireccional |
| Caché desactualizado | Background refresh + invalidación en mutations |
| Grid performance con muchas imágenes | `CachedNetworkImage` + `ListView.builder` ya virtualiza |

---

## Checklist de aceptación

- [x] Grid responsive 1-2-3 columnas
- [x] Stats visibles como cards horizontales
- [x] Search bar prominente
- [x] Tarjetas con imagen grande + info compacta
- [x] Swipe-to-delete funcional
- [ ] Quantity selector inline (widget creado, no integrado en ItemCard final)
- [x] Filtros como chips (ya existía)
- [x] Caché Hive persiste entre sesiones
- [x] Ventana deslizante limita RAM
- [x] Scroll infinito funciona con caché
- [x] Offline: muestra datos cacheados

## Pendientes / Mejoras futuras

- [ ] Integrar QuantitySelector en ItemCard para edición rápida de cantidad
- [ ] Bidirectional scroll (cargar páginas anteriores al scrollear hacia arriba)
- [ ] Indicador visual de datos desde caché vs API
