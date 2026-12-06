# Deuda Técnica — Flutter Mobile (`mobile/lib/`)

**Fecha:** 2026-04-08
**Alcance:** Análisis completo de `mobile/lib/` (~60 archivos .dart, ~13.500 líneas)

---

## Crítico

### C1 — Header debug en producción ✅ RESUELTO

`ngrok-skip-browser-warning` eliminado de `core/api/client.dart` y `core/api/auth_interceptor.dart`.

### C2 — God classes ✅ RESUELTO

- `deck_detail_screen.dart`: **1352 → 130 líneas** (9 clases extraídas)
- `deck_analysis_screen.dart`: **1086 → 175 líneas** (11 clases extraídas)

Nuevos widgets en `features/decks/widgets/`:
`deck_stats_header.dart`, `deck_cards_list.dart`, `add_card_sheet.dart`, `legality_badge.dart`, `basic_lands_sheet.dart`, `commander_section.dart`, `analysis_tab.dart`, `validation_tab.dart`, `suggestions_tab.dart`

### C3 — Violaciones de capa (widget → service directo) ✅ RESUELTO

33 llamadas directas a servicios eliminadas de 14 widgets. Todas las llamadas pasan ahora por providers.

**Providers extendidos:**

| Provider | Métodos agregados |
|----------|------------------|
| `deckNotifierProvider` | 12: `loadDeckCards`, `addDeckCard`, `updateDeckCard`, `deleteDeckCard`, `getDeckStats`, `analyzeDeck`, `validateDeck`, `getDeckSuggestions`, `downloadProxyPdf`, `getCardLegality`, `getDecksForLocation` |
| `searchNotifierProvider` | 4: `getCardNames`, `getCardVersions`, `getCardBySet` |
| `authNotifierProvider` | 5: `updateProfile`, `changePassword`, `forgotPassword`, `getDevices`, `revokeDevice` |
| `locationNotifierProvider` | 1: `getLocationItems` |

**Nuevo provider:**

| Provider | Métodos |
|----------|---------|
| `gameNotifierProvider` (`providers/game_provider.dart`) | `loadGames`, `loadFormats` |

**Widgets migrados:** `add_card_sheet`, `deck_cards_list`, `basic_lands_sheet`, `deck_analysis_screen`, `deck_stats_header`, `proxy_pdf_sheet`, `item_form_sheet`, `scan_result_sheet`, `profile_screen`, `devices_screen`, `change_password_screen`, `forgot_password_screen`, `location_detail_screen`, `deck_form_sheet`.

---

## Alto

### A1 — Código duplicado ✅ RESUELTO

10 patrones de duplicación eliminados. Nuevos archivos compartidos:

| Archivo | Contenido | Reemplaza |
|---------|-----------|-----------|
| `core/validators/validators.dart` | `PasswordValidator`, `EmailValidator` | 5 duplicaciones de regex/lógica |
| `core/constants/card_constants.dart` | `cardConditions`, `cardConditionsForFilter`, `cardLanguages` | 5 listas duplicadas |
| `features/shared/widgets/password_checklist.dart` | `PasswordChecklist` + `_RequirementRow` | 2× ~65 líneas |
| `features/shared/widgets/similarity_badge.dart` | `SimilarityBadge` | 2× ~35 líneas |

Consumidores actualizados: `register_screen`, `change_password_screen`, `login_screen`, `forgot_password_screen`, `collection_filters_sheet`, `item_form_sheet`, `quick_add_form`, `card_image_viewer`, `search_screen`.

### A2 — Errores silenciados ✅ RESUELTO

**40 bloques `catch (_)` → `catch (e)` + `debugPrint('[Contexto] ...')`.** Quedan 0 catch silenciosos en `lib/`.

Archivos modificados: `token_storage.dart`, `auth_interceptor.dart`, `client.dart`, `auth_provider.dart`, `library_provider.dart`, `search_provider.dart`, `import_provider.dart`, `library_cache_service.dart`, `ocr_service.dart`, `basic_lands_sheet.dart`, `add_card_sheet.dart`, `deck_stats_header.dart`, `deck_form_sheet.dart`, `deck_analysis_screen.dart`, `scan_result_sheet.dart`, `scan_screen.dart`, `collection_item_screen.dart`, `devices_screen.dart`, `item_form_sheet.dart`.

### A3 — Force-unwrap `response.data!` ✅ RESUELTO

**39 `response.data!` eliminados** de 8 servicios. Reemplazados con:
```dart
response.data ?? (throw const ApiError(message: 'Respuesta vacía del servidor', statusCode: 0))
```

Servicios modificados: `auth_service` (6), `deck_service` (14), `game_service` (2), `library_service` (4), `location_service` (3), `search_service` (6), `ocr_service` (1), `import_service` (3).

---

## Medio

### M1 — `ref.watch` en servicios

`auth_service.dart` y `library_service.dart` usan `ref.watch(dioProvider)` cuando debería ser `ref.read`. Los servicios no se reconstruyen cuando Dio cambia.

### M2 — StateNotifier legacy

Todos los providers usan `StateNotifierProvider` (patrón Riverpod 1.x). Riverpod 2.x+ recomienda `AsyncNotifier`/`Notifier`. No es bug, pero limita features como auto-dispose granular.

### M3 — Estado dividido (widget + provider)

`collection_screen.dart` mezcla `_isOfflineSearch`, `_lastQuery`, `_offlineItems` (local) con estado de `libraryProvider`. `deck_detail_screen.dart` gestiona `_cards`, `_loading`, `_error` localmente en vez de usar un provider.

### M4 — Colores hardcoded

Colores MTG (`0xFFFFD700`, `0xFF0E68AB`...), condition badges, avatar palette, y colores de estadísticas no usan el theme de Material. Cambiar tema requiere editar archivos sueltos.

### M5 — `import_provider.dart` — TokenStorage instanciado directamente

Crea `TokenStorage()` con constructor directo en vez de usar provider, rompiendo la inyección de dependencias.

---

## Cobertura de Tests

### Con tests (19 archivos)

**Models:** auth, deck, game, library, ocr, search
**Providers:** auth, deck, library, location, scan, search
**Services:** auth, deck, game, library_cache, library, location, ocr, search
**Widgets:** login_screen, collection_screen, search_screen

### Sin tests (~40 archivos)

**Core (5):** `app_config.dart`, `client.dart`, `auth_interceptor.dart`, `token_storage.dart`, `app_router.dart`
**Providers (2):** `import_provider.dart`, `profile_stats_provider.dart`
**Services (1):** `import_service.dart`
**Models (5):** `cached_library_item.dart`, `import.dart`, `deck_card.dart`, `deck_analysis.dart`, `deck_suggestions.dart`, `deck_validation.dart`
**Features (20+):** Todas las pantallas excepto login, collection y search
**Widgets (10+):** `item_form_sheet`, `item_card`, `deck_card`, `deck_form_sheet`, `proxy_pdf_sheet`, `scan_overlay`, `scan_result_sheet`, `quick_add_form`, `batch_config_sheet`, `card_image_viewer`

---

## Estado

| Prioridad | Item | Estado |
|-----------|------|--------|
| P0 | C1 — Eliminar ngrok headers | ✅ Resuelto |
| P0 | C2 — Extraer god classes | ✅ Resuelto |
| P0 | C3 — Eliminar violaciones de capa | ✅ Resuelto |
| P1 | A1 — Extraer código duplicado | ✅ Resuelto |
| P1 | A2 — Logging de errores silenciados | ✅ Resuelto |
| P1 | A3 — Eliminar force-unwrap | ✅ Resuelto |
| P2 | M1-M5 — Issues medios | 🔄 Pendiente |
| P2 | Tests para core/features críticos | 🔄 Pendiente |
