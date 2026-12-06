# Plan de Desarrollo - Frontend Mobile

**Fecha:** 2026-02-07
**Plataforma:** Android (primero), iOS (despues)
**Stack:** SvelteKit + Capacitor + TailwindCSS
**Backend:** BFF API Gateway (http://localhost:8000/api/v1)

---

## Tabla de Contenidos

1. [Stack Tecnologico](#stack-tecnologico)
2. [Arquitectura de la App](#arquitectura-de-la-app)
3. [Pantallas y Navegacion](#pantallas-y-navegacion)
4. [Modelo de Datos del Cliente](#modelo-de-datos-del-cliente)
5. [Integracion con API](#integracion-con-api)
6. [Fases de Desarrollo](#fases-de-desarrollo)
7. [Estructura del Proyecto](#estructura-del-proyecto)
8. [Guia de Setup Inicial](#guia-de-setup-inicial)
9. [Patrones y Convenciones](#patrones-y-convenciones)
10. [Referencia de API del BFF](#referencia-de-api-del-bff)

---

## Stack Tecnologico

### Por que SvelteKit + Capacitor

| Criterio | SvelteKit + Capacitor | React Native | Flutter |
|----------|:---:|:---:|:---:|
| Curva de aprendizaje (con Svelte) | Minima | Media (aprender React) | Alta (aprender Dart) |
| Rendimiento mobile | Muy bueno | Excelente | Excelente |
| Acceso a camara (futuro escaneo) | Si (via Capacitor) | Si | Si |
| Reutilizar como web app | Si (mismo codigo) | No | Parcial |
| Tamano de bundle | Muy pequeno | Medio | Grande |
| Ecosistema de UI | TailwindCSS | React Native Paper | Material Flutter |
| Hot reload | Si | Si | Si |

### Stack Completo

| Capa | Tecnologia | Proposito |
|------|-----------|-----------|
| **Framework** | SvelteKit 2.x | Routing, SSR/SPA, estructura de app |
| **UI** | TailwindCSS 3.x | Estilos utility-first, responsive |
| **Componentes** | Skeleton UI o DaisyUI | Componentes pre-hechos para Tailwind |
| **Mobile wrapper** | Capacitor 6.x | Empaqueta web app como Android/iOS nativa |
| **Estado** | Svelte stores | Estado global reactivo (built-in) |
| **HTTP** | fetch nativo + wrapper | Llamadas al BFF API |
| **Iconos** | Lucide Svelte | Iconos SVG consistentes |
| **Formularios** | Superforms + Zod | Validacion de formularios |
| **Testing** | Vitest + Playwright | Unit y E2E tests del frontend |

### Capacitor Plugins (a medida que se necesiten)

| Plugin | Uso | Fase |
|--------|-----|------|
| `@capacitor/app` | Lifecycle de la app | Fase 1 |
| `@capacitor/haptics` | Feedback tactil | Fase 2 |
| `@capacitor/camera` | Escaneo de cartas (futuro) | Fase 4 |
| `@capacitor/filesystem` | Cache de imagenes | Fase 3 |
| `@capacitor/network` | Detectar online/offline | Fase 3 |
| `@capacitor/splash-screen` | Splash screen nativa | Fase 2 |
| `@capacitor/status-bar` | Control de status bar | Fase 2 |

---

## Arquitectura de la App

```
┌─────────────────────────────────────────────┐
│              Mobile App (Capacitor)          │
│  ┌───────────────────────────────────────┐   │
│  │          SvelteKit SPA                │   │
│  │                                       │   │
│  │  ┌─────────┐  ┌─────────────────────┐│   │
│  │  │ Svelte  │  │     Pages           ││   │
│  │  │ Stores  │  │  /login             ││   │
│  │  │         │  │  /collection        ││   │
│  │  │ - auth  │  │  /search            ││   │
│  │  │ - lib   │  │  /card/:id          ││   │
│  │  │ - ui    │  │  /locations         ││   │
│  │  └────┬────┘  │  /settings          ││   │
│  │       │       └─────────────────────┘│   │
│  │       │                               │   │
│  │  ┌────▼──────────────────────────────┐│   │
│  │  │         API Client Layer          ││   │
│  │  │  auth.ts | library.ts | search.ts ││   │
│  │  │  catalog.ts | ingest.ts           ││   │
│  │  └────────────────┬──────────────────┘│   │
│  └───────────────────┼──────────────────┘│   │
│                      │                    │   │
└──────────────────────┼────────────────────┘
                       │ HTTP/WS
                       ▼
              ┌────────────────┐
              │  BFF Gateway   │
              │  :8000/api/v1  │
              └────────────────┘
```

### Flujo de Autenticacion

```
App inicia
  │
  ▼
¿Token en storage?  ──No──▶  Pantalla Login
  │                              │
  Si                         Register/Login
  │                              │
  ▼                              ▼
Validar token              POST /auth/login
  │                              │
  ▼                              ▼
¿Expirado?  ──Si──▶  POST /auth/refresh
  │                       │
  No                   ¿Fallo?  ──Si──▶  Pantalla Login
  │                       │
  ▼                      No
Pantalla Home  ◀──────────┘
```

---

## Pantallas y Navegacion

### Mapa de Navegacion

```
Login ──▶ Register
  │
  ▼
Home (Dashboard)
  │
  ├──▶ Mi Coleccion (lista de cartas)
  │       ├──▶ Detalle de Carta (ver/editar/mover)
  │       ├──▶ Agregar Carta (buscar → agregar)
  │       └──▶ Filtros (set, color, rareza, precio)
  │
  ├──▶ Buscar Catalogo (buscar cartas MTG)
  │       ├──▶ Detalle de Carta del Catalogo
  │       └──▶ Agregar a Coleccion
  │
  ├──▶ Mis Ubicaciones (binders, cajas, etc.)
  │       ├──▶ Detalle de Ubicacion (cartas dentro)
  │       └──▶ Crear/Editar Ubicacion
  │
  └──▶ Perfil / Settings
          ├──▶ Cambiar Password
          └──▶ Logout
```

### Detalle de Pantallas

#### 1. Login / Register
- **Ruta:** `/login`, `/register`
- **API:** `POST /auth/login`, `POST /auth/register`
- **Elementos:**
  - Input email + password
  - Boton login/register
  - Link "No tenes cuenta? Registrate" / "Ya tenes cuenta? Ingresa"
  - Manejo de errores (credenciales invalidas, rate limit)

#### 2. Home / Dashboard
- **Ruta:** `/` (requiere auth)
- **API:** `GET /dashboard`
- **Elementos:**
  - Stats resumen: total cartas, cartas unicas, foils
  - Lista de cartas recientes (ultimas agregadas)
  - Lista de ubicaciones con conteo
  - Barra de busqueda rapida

#### 3. Mi Coleccion
- **Ruta:** `/collection`
- **API:** `GET /library/items`
- **Elementos:**
  - Lista de cartas con imagen, nombre, cantidad, condicion
  - Barra de busqueda
  - Filtros: set, colores, rareza, precio, condicion, foil
  - Paginacion infinita (scroll)
  - Boton FAB "+" para agregar carta
  - Swipe left para eliminar

#### 4. Detalle de Carta (en coleccion)
- **Ruta:** `/collection/:id`
- **API:** `GET /library/items/:id`, `PATCH /library/items/:id`
- **Elementos:**
  - Imagen de la carta (grande)
  - Nombre, set, rareza, tipo, texto
  - Editar: cantidad, condicion, foil, idioma
  - Mover a ubicacion (selector)
  - Boton eliminar

#### 5. Buscar en Catalogo
- **Ruta:** `/search`
- **API:** `POST /search`, `POST /search/suggest`
- **Elementos:**
  - Input de busqueda con autocomplete
  - Filtros: set, colores, rareza, CMC, precio, tipo
  - Grilla de resultados con imagen y nombre
  - Al tocar carta: ver detalle + opcion "Agregar a coleccion"

#### 6. Detalle de Carta (catalogo)
- **Ruta:** `/catalog/:id`
- **API:** `GET /cards/:id` (aggregation endpoint)
- **Elementos:**
  - Imagen de la carta
  - Nombre, set, rareza, tipo, oracle text, precio
  - Cuantas copias tengo (si tengo alguna)
  - Boton "Agregar a coleccion"
  - Selector: cantidad, condicion, ubicacion

#### 7. Mis Ubicaciones
- **Ruta:** `/locations`
- **API:** `GET /library/locations`
- **Elementos:**
  - Lista de ubicaciones con icono de tipo, nombre, conteo de cartas
  - Boton crear nueva ubicacion
  - Al tocar: ver cartas dentro

#### 8. Detalle de Ubicacion
- **Ruta:** `/locations/:id`
- **API:** `GET /library/locations/:id/items`, `GET /library/locations/:id/stats`
- **Elementos:**
  - Nombre y tipo de ubicacion (editable)
  - Stats: total cartas, valor estimado
  - Lista de cartas en esta ubicacion
  - Boton editar / eliminar ubicacion

#### 9. Perfil / Settings
- **Ruta:** `/settings`
- **API:** `GET /auth/me`, `POST /auth/change-password`, `POST /auth/logout`
- **Elementos:**
  - Info del usuario (email, nombre)
  - Cambiar password
  - Boton logout
  - Info de la app (version)

### Bottom Navigation (3 tabs + Drawer lateral)

**Navegación Híbrida (implementada 2026-02-12):**

```
┌──────────────┬──────────────┬──────────────┐
│  Coleccion   │    Scan      │    Perfil    │
│     📚       │     📷       │      👤      │
└──────────────┴──────────────┴──────────────┘
```

**Drawer Lateral** (abrir con hamburger menu ☰ o swipe desde borde izquierdo):
- 🏠 Inicio (Dashboard)
- 📚 Colección
- 📦 Mazos
- 📍 Contenedores
- 🔍 Buscar
- ⚙️ Perfil

**Gestos soportados:**
- Swipe desde borde izquierdo → Abre drawer
- Swipe hacia izquierda sobre drawer → Cierra drawer
- Tap fuera del drawer → Cierra drawer

---

## Modelo de Datos del Cliente

### Svelte Stores

```typescript
// stores/auth.ts
interface AuthState {
  user: User | null;
  accessToken: string | null;
  __REDACTADO_REFRESH_TOKEN__: string | null;
  isAuthenticated: boolean;
  isLoading: boolean;
}

interface User {
  id: string;
  email: string;
  fullName: string | null;
  role: string;
  tenantId: string;
}

// stores/library.ts
interface LibraryState {
  items: LibraryItem[];
  total: number;
  page: number;
  isLoading: boolean;
  filters: LibraryFilters;
}

interface LibraryItem {
  id: string;
  catalogCardId: string;
  cardName: string;
  quantity: number;
  condition: CardCondition;
  language: string;
  isFoil: boolean;
  locationId: string | null;
  locationName: string | null;
  imageUri?: string;
  createdAt: string;
  updatedAt: string;
}

interface LibraryFilters {
  search?: string;
  setCode?: string;
  colors?: string[];
  condition?: CardCondition;
  isFoil?: boolean;
  minPrice?: number;
  maxPrice?: number;
  locationId?: string;
}

type CardCondition =
  | 'mint'
  | 'near_mint'
  | 'lightly_played'
  | 'moderately_played'
  | 'heavily_played'
  | 'damaged';

// stores/search.ts
interface SearchState {
  query: string;
  results: CatalogCard[];
  suggestions: Suggestion[];
  total: number;
  hasNext: boolean;
  isLoading: boolean;
  filters: SearchFilters;
}

interface CatalogCard {
  id: string;
  canonicalName: string;
  setCode: string;
  collectorNumber: string;
  rarity: string;
  typeLine: string;
  imageUri: string | null;
}

interface SearchFilters {
  setCode?: string;
  rarity?: string;
  colors?: string[];
  colorMode?: 'exact' | 'include' | 'any';
  minCmc?: number;
  maxCmc?: number;
  minPrice?: number;
  maxPrice?: number;
  cardType?: string;
}

// stores/locations.ts
interface LocationsState {
  locations: Location[];
  isLoading: boolean;
}

interface Location {
  id: string;
  name: string;
  locationType: string;
  description: string | null;
  itemCount: number;
  createdAt: string;
  updatedAt: string;
}

// stores/dashboard.ts
interface DashboardState {
  stats: LibraryStats | null;
  recentItems: LibraryItem[];
  locations: Location[];
  isLoading: boolean;
}

interface LibraryStats {
  totalItems: number;
  totalCards: number;
  foilItems: number;
}
```

---

## Integracion con API

### API Client Base

```typescript
// lib/api/client.ts

const API_BASE = 'http://localhost:8000/api/v1';

interface ApiError {
  status: number;
  message: string;
  code?: string;
}

async function request<T>(
  path: string,
  options: RequestInit = {}
): Promise<T> {
  const token = get(authStore).accessToken;

  const response = await fetch(`${API_BASE}${path}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...options.headers,
    },
  });

  // Token expirado → refresh automatico
  if (response.status === 401 && token) {
    const refreshed = await __REDACTADO_REFRESH_TOKEN__();
    if (refreshed) {
      // Reintentar con nuevo token
      return request(path, options);
    }
    // Refresh fallo → logout
    goto('/login');
    throw { status: 401, message: 'Session expired' };
  }

  if (!response.ok) {
    const error = await response.json().catch(() => ({}));
    throw {
      status: response.status,
      message: error.detail || error.error || 'Request failed',
      code: error.code,
    } as ApiError;
  }

  if (response.status === 204) return undefined as T;
  return response.json();
}

// Helpers
export const api = {
  get: <T>(path: string, params?: Record<string, any>) => {
    const url = params
      ? `${path}?${new URLSearchParams(params).toString()}`
      : path;
    return request<T>(url);
  },
  post: <T>(path: string, data?: any) =>
    request<T>(path, { method: 'POST', body: JSON.stringify(data) }),
  put: <T>(path: string, data?: any) =>
    request<T>(path, { method: 'PUT', body: JSON.stringify(data) }),
  patch: <T>(path: string, data?: any) =>
    request<T>(path, { method: 'PATCH', body: JSON.stringify(data) }),
  delete: <T>(path: string) =>
    request<T>(path, { method: 'DELETE' }),
};
```

### API Modules

```typescript
// lib/api/auth.ts
export const authApi = {
  register: (data: { email: string; password: string; full_name?: string }) =>
    api.post<UserResponse>('/auth/register', data),

  login: (data: { email: string; password: string }) =>
    api.post<TokenResponse>('/auth/login', data),

  refresh: (__REDACTADO_REFRESH_TOKEN__: string) =>
    api.post<TokenResponse>('/auth/refresh', { refresh_token: __REDACTADO_REFRESH_TOKEN__ }),

  logout: (__REDACTADO_REFRESH_TOKEN__: string) =>
    api.post('/auth/logout', { refresh_token: __REDACTADO_REFRESH_TOKEN__ }),

  me: () => api.get<UserResponse>('/auth/me'),

  changePassword: (data: { current_password: string; new_password: string }) =>
    api.post('/auth/change-password', data),
};

// lib/api/library.ts
export const libraryApi = {
  listItems: (params?: LibraryFilters & { page?: number; limit?: number }) =>
    api.get<LibraryItemListResponse>('/library/items', params),

  getItem: (id: string) =>
    api.get<LibraryItemResponse>(`/library/items/${id}`),

  addItem: (data: AddLibraryItemRequest) =>
    api.post<LibraryItemResponse>('/library/items', data),

  updateItem: (id: string, data: Partial<UpdateLibraryItemRequest>) =>
    api.patch<LibraryItemResponse>(`/library/items/${id}`, data),

  deleteItem: (id: string) =>
    api.delete(`/library/items/${id}`),

  moveItem: (id: string, locationId: string | null) =>
    api.put<LibraryItemResponse>(`/library/items/${id}/location`, {
      location_id: locationId,
    }),

  getStats: () => api.get<LibraryStats>('/library/stats'),
};

// lib/api/locations.ts
export const locationsApi = {
  list: () => api.get<{ locations: Location[] }>('/library/locations'),

  get: (id: string) => api.get<Location>(`/library/locations/${id}`),

  create: (data: CreateLocationRequest) =>
    api.post<Location>('/library/locations', data),

  update: (id: string, data: Partial<UpdateLocationRequest>) =>
    api.put<Location>(`/library/locations/${id}`, data),

  delete: (id: string) => api.delete(`/library/locations/${id}`),

  getItems: (id: string, params?: { page?: number; limit?: number }) =>
    api.get<LibraryItemListResponse>(`/library/locations/${id}/items`, params),

  getStats: (id: string) =>
    api.get(`/library/locations/${id}/stats`),
};

// lib/api/search.ts
export const searchApi = {
  search: (data: SearchRequest) =>
    api.post<SearchResponse>('/search', data),

  suggest: (query: string, limit = 10) =>
    api.post<SuggestResponse>('/search/suggest', { query, limit }),

  getSets: () => api.get<{ sets: string[] }>('/search/sets'),

  getRarities: () => api.get<{ rarities: string[] }>('/search/rarities'),

  getTypes: () => api.get<{ types: string[] }>('/search/types'),
};

// lib/api/catalog.ts
export const catalogApi = {
  searchCards: (params: { name?: string; set_code?: string; limit?: number }) =>
    api.get<CatalogCard[]>('/catalog/cards', params),

  getCard: (id: string) => api.get<CatalogCard>(`/catalog/cards/${id}`),

  resolve: (rawText: string, setCode?: string) =>
    api.post('/catalog/resolve', { raw_text: rawText, set_code: setCode }),
};

// lib/api/dashboard.ts
export const dashboardApi = {
  get: (params?: { recent_items_limit?: number }) =>
    api.get<DashboardResponse>('/dashboard', params),

  getCardWithInventory: (cardId: string) =>
    api.get<CardWithInventoryResponse>(`/cards/${cardId}`),
};
```

---

## Fases de Desarrollo

### Fase 0: Setup del Proyecto (1 sesion)

**Objetivo:** Proyecto SvelteKit funcionando con Capacitor configurado para Android.

**Tareas:**
1. Crear proyecto SvelteKit con TypeScript
2. Configurar TailwindCSS
3. Instalar y configurar Capacitor para Android
4. Crear estructura de carpetas
5. Crear API client base (`lib/api/client.ts`)
6. Configurar Svelte stores basicos
7. Verificar build y preview en Android emulator o dispositivo

**Entregable:** App que abre en Android con una pantalla "Hello World" y puede hacer fetch al BFF `/health`.

**Comandos de referencia:**
```bash
# Crear proyecto
npm create svelte@latest mtcg-app
cd mtcg-app
npm install

# Agregar TailwindCSS
npx svelte-add@latest tailwindcss

# Agregar Capacitor
npm install @capacitor/core @capacitor/cli
npx cap init "MTCG Collection" com.mtcg.app
npm install @capacitor/android
npx cap add android

# Build y correr en Android
npm run build
npx cap sync
npx cap open android  # Abre Android Studio
```

### Fase 1: Auth + Layout Base (1-2 sesiones)

**Objetivo:** Login, registro, layout con bottom navigation, y proteccion de rutas.

**Pantallas:**
- `/login` - Formulario de login
- `/register` - Formulario de registro
- Layout con bottom navigation (5 tabs)
- Guard de autenticacion (redirigir a login si no autenticado)

**Store:**
- `authStore` con login, register, logout, refresh, persistencia de tokens

**API:**
- `POST /auth/register`
- `POST /auth/login`
- `POST /auth/refresh`
- `POST /auth/logout`
- `GET /auth/me`

**Entregable:** Poder registrarse, loguearse, ver bottom navigation, y hacer logout.

**Estado:** ✅ COMPLETADO (2026-02-08)

### Fase 2: Dashboard + Busqueda en Catalogo ✅ COMPLETADO (2026-02-08)

**Objetivo:** Pantalla home con stats y busqueda en el catalogo de cartas.

**Pantallas:**
- `/` (Home/Dashboard) - Stats + recientes
- `/search` - Busqueda con autocomplete y filtros
- `/catalog/:id` - Detalle de carta del catalogo

**Stores:**
- `dashboardStore` con fetch del dashboard
- `searchStore` con busqueda, filtros, suggestions

**API:**
- `GET /dashboard`
- `POST /search`
- `POST /search/suggest`
- `GET /search/sets`, `/search/rarities`, `/search/types`
- `GET /cards/:id`

**UI especifica:**
- Barra de busqueda con debounce (300ms)
- Dropdown de autocomplete
- Grilla de resultados con imagenes de cartas
- Panel de filtros (colapsable)
- Card detail con imagen grande

**Entregable:** Poder buscar cartas de MTG, ver detalles, y ver el dashboard.

### Fase 3: Mi Coleccion - CRUD Completo (2-3 sesiones)

**Objetivo:** Gestionar la coleccion personal de cartas.

**Pantallas:**
- `/collection` - Lista con filtros y busqueda
- `/collection/:id` - Detalle de carta en coleccion
- Modal "Agregar a coleccion" (desde catalogo o coleccion)

**Stores:**
- `libraryStore` con CRUD, filtros, paginacion

**API:**
- `GET /library/items` (con filtros y paginacion)
- `GET /library/items/:id`
- `POST /library/items`
- `PATCH /library/items/:id`
- `DELETE /library/items/:id`
- `GET /library/stats`

**UI especifica:**
- Infinite scroll (cargar mas al llegar al fondo)
- Pull-to-refresh
- Swipe-to-delete con confirmacion
- Modal para agregar: selector de cantidad, condicion, ubicacion
- Edicion inline de cantidad (+ / -)
- Badge de condicion con colores (mint=verde, damaged=rojo)

**Entregable:** CRUD completo de cartas en la coleccion con UX fluida.

**Estado:** ✅ COMPLETADO (2026-02-09)

**Componentes implementados:**
- ✅ `ConditionBadge.svelte` - Badge de condición con colores
- ✅ `QuantitySelector.svelte` - Edición inline de cantidad (+/-)
- ✅ `SwipeableItem.svelte` - Swipe-to-delete con confirmación
- ✅ `ItemFormModal.svelte` - Modal para agregar/editar items
- ✅ `CollectionStats.svelte` - Stats de la colección
- ✅ `Filters.svelte` - Panel de filtros (condición, foil, ubicación)
- ✅ `SearchBar.svelte` - Barra de búsqueda con debounce
- ✅ `ItemCard.svelte` - Tarjeta de item con acciones
- ✅ `EmptyState.svelte` - Estado vacío
- ✅ `LoadingSpinner.svelte` - Spinner de carga

**Funcionalidades implementadas:**
- ✅ Infinite scroll con IntersectionObserver
- ✅ Filtros por condición, foil, ubicación
- ✅ Búsqueda con debounce (300ms)
- ✅ CRUD completo (crear, leer, actualizar, eliminar)
- ✅ Edición inline de cantidad con +/-
- ✅ Swipe-to-delete en móvil
- ✅ Badge de condición con código de colores
- ✅ Actualización automática de stats después de cambios

**Notas de implementación:**
- El servicio library ahora acepta PUT y PATCH para actualizar items
- `location_id` y `location_name` se incluyen en todas las respuestas de items
- Los listados usan bulk queries para optimizar performance

### Fase 4: Ubicaciones (1-2 sesiones)

**Objetivo:** Organizar cartas en binders, cajas, etc.

**Pantallas:**
- `/locations` - Lista de ubicaciones
- `/locations/:id` - Detalle con cartas dentro
- Modal crear/editar ubicacion

**Stores:**
- `locationsStore` con CRUD

**API:**
- `GET /library/locations`
- `POST /library/locations`
- `PUT /library/locations/:id`
- `DELETE /library/locations/:id`
- `GET /library/locations/:id/items`
- `GET /library/locations/:id/stats`
- `PUT /library/items/:id/location` (mover carta)

**UI especifica:**
- Iconos por tipo de ubicacion (binder, box, sleeve, deck)
- **Selector de ubicación en formulario** (más __REDACTADO_PASSWORDS__ que drag-and-drop)
- Stats por ubicacion (cantidad, valor)

**Estado:** ✅ COMPLETADO (2026-02-09)

**Componentes implementados:**
- ✅ `LocationCard.svelte` - Tarjeta de ubicación con icono por tipo
- ✅ `LocationFormModal.svelte` - Modal para crear/editar ubicaciones
- ✅ CRUD completo de ubicaciones (crear, editar, eliminar)
- ✅ Vista de detalle con items dentro del contenedor
- ✅ Filtro de items por ubicación en la colección

**Funcionalidades implementadas:**
- ✅ Crear contenedores con nombre, tipo y descripción
- ✅ Editar contenedores existentes
- ✅ Eliminar contenedores con confirmación
- ✅ Ver items dentro de cada contenedor
- ✅ Asignar items a contenedores (desde formulario de item)
- ✅ Cambiar ubicación de un item (editando el item)
- ✅ Iconos diferenciados por tipo: 📁 Binder, 📦 Caja, 🃏 Sleeve, 🎴 Deck, 📂 Otro

---

## Drag-and-Drop para Mover Cartas (NO IMPLEMENTADO)

**Estado:** ❌ NO IMPLEMENTADO (Considerado "nice-to-have", no crítico)

**Nota actual:** El movimiento de cartas entre contenedores funciona mediante **selector** en el formulario del item, no mediante drag-and-drop. Esta es una solución más __REDACTADO_PASSWORDS__ y móvil-friendly.

### Cómo funcionaría el Drag-and-Drop (si se quisiera implementar)

#### Opción 1: HTML5 Drag & Drop (Web)

```svelte
<script lang="ts">
let draggedItem: LibraryItem | null = null;
let draggedOverLocation: Location | null = null;

function handleDragStart(item: LibraryItem) {
  draggedItem = item;
}

function handleDragOver(location: Location) {
  draggedOverLocation = location;
}

async function handleDrop() {
  if (!draggedItem || !draggedOverLocation) return;

  // Mover item a la nueva ubicación
  await libraryStore.updateItem(draggedItem.id, {
    location_id: draggedOverLocation.id
  });

  // Limpiar
  draggedItem = null;
  draggedOverLocation = null;
}
</script>

<!-- Item draggable -->
<div
  draggable="true"
  ondragstart={() => handleDragStart(item)}
  class="cursor-move"
>
  {item.card_name}
</div>

<!-- Location drop zone -->
<div
  ondragover={(e) => { e.preventDefault(); handleDragOver(location); }}
  ondrop={handleDrop}
  class="drop-zone"
>
  {location.name}
</div>
```

#### Opción 2: Touch Gestures para Móvil (más complejo)

```svelte
<script lang="ts">
let touchStartX = 0;
let touchStartY = 0;
let isDragging = false;
let draggedElement: HTMLElement | null = null;

function handleTouchStart(e: TouchEvent, item: LibraryItem) {
  touchStartX = e.touches[0].clientX;
  touchStartY = e.touches[0].clientY;
  draggedElement = e.currentTarget as HTMLElement;
}

function handleTouchMove(e: TouchEvent) {
  if (!isDragging || !draggedElement) return;

  const deltaX = e.touches[0].clientX - touchStartX;
  const deltaY = e.touches[0].clientY - touchStartY;

  draggedElement.style.transform = `translate(${deltaX}px, ${deltaY}px)`;
}

function handleTouchEnd() {
  // Detectar si está sobre una zona de drop
  const elementBelow = document.elementFromPoint(
    touchStartX + deltaX,
    touchStartY + deltaY
  );

  // Lógica de drop...
}
</script>

<div
  ontouchstart={(e) => handleTouchStart(e, item)}
  ontouchmove={handleTouchMove}
  ontouchend={handleTouchEnd}
>
  {item.card_name}
</div>
```

#### Librerías recomendadas

1. **dnd-kit** (React - no compatible con Svelte)
2. **svelte-dnd-action** (Svelte - básico pero funcional)
3. **@neodrag/svelte** (Svelte - más completo)

**Ejemplo con @neodrag/svelte:**

```bash
npm install @neodrag/svelte
```

```svelte
<script>
import { draggable } from '@neodrag/svelte';

let containers = [
  { id: '1', name: 'Binder Rojo', items: [...] },
  { id: '2', name: 'Caja Azul', items: [...] }
];
</script>

{#each containers as container}
  <div
    use:draggable={{
      dropTargetData: container,
      onDrop: (e) => {
        // Manejar drop
      }
    }}
  >
    {#each container.items as item}
      <div
        use:draggable={{
          id: item.id,
          type: 'item',
          onDragStart: (e) => { /*...*/ }
        }}
      >
        {item.name}
      </div>
    {/each}
  </div>
{/each}
```

### Por qué NO está implementado

1. **Complejidad móvil**: El drag-and-drop nativo no funciona en móviles touch sin una librería específica
2. **UX móvil**: En pantallas pequeñas, el drag-and-drop puede ser incómodo y propenso a errores accidentales
3. **Alternativa __REDACTADO_PASSWORDS__**: El selector de ubicación en el formulario es más claro y menos propenso a errores
4. **Escase de tiempo**: La funcionalidad actual (selector) cumple el requisito principal: organizar cartas en contenedores

### Cómo mover cartas entre contenedores (Método actual implementado)

1. Desde la colección: Editar item → Cambiar "Ubicación"
2. Desde detalle de item: Editar → Cambiar "Ubicación"
3. Desde detalle de contenedor: Ver items → Click en item → Editar → Cambiar ubicación

---

### Fase 5: Polish y Features Secundarios (1-2 sesiones)

**Objetivo:** Pulir UX, agregar features menores, preparar para uso real.

**Estado:** ✅ **COMPLETADO** (4/4 componentes críticos - 2026-02-12)

> **📋 Plan detallado:** Ver [`docs/FASE_5_POLISH_CRITICO.md`](./FASE_5_POLISH_CRITICO.md) para el plan de implementación y documentación completa.

**Estrategia implementada:** Solo los items críticos necesarios para una buena UX de escaneo.

**Items Críticos Completados (Pre-Escaneo):**
1. ✅ **Toast Notification System** - Feedback instantáneo con iconos y animaciones
2. ✅ **Error Handling Visual** - ErrorMessage component con 6 tipos de error
3. ✅ **Loading States Mejorados** - Progress bars, spinners y skeleton screens
4. ✅ **Haptic Feedback** - Vibración automática en toasts, patterns para escaneo

**Items Pospuestos (Post-Escaneo):**
- Settings / Perfil (cambiar password, info del usuario)
- Splash screen y app icon personalizados
- Empty states mejorados (ya existe básico)
- Cache básico de imágenes de cartas
- Offline indicator
- Dark mode (opcional)

**Entregable:** Componentes de UX listos para implementar el escaneo de cartas (Fase 6).

**Tiempo estimado:** 2 horas para items críticos.

### Fase 6: Escaneo de Cartas (EN PROGRESO)

**Objetivo:** Escanear cartas con cámara, OCR del nombre, matching contra catálogo.

**Tecnologías:**
- `@capacitor/camera` - Captura de imágenes
- OCR: Tesseract.js o API externa (Google Vision, AWS Textract)
- Matching: Búsqueda fuzzy contra catálogo existente

**Pantallas:**
- `/scan` - Cámara con overlay de carta
- Confirmación de carta detectada
- Flujo: Scan → OCR → Match → Agregar a colección

**UI:**
- Cámara fullscreen con guía de encuadre
- Detección automática o botón de captura
- Feedback haptic durante el proceso
- Loading states específicos para escaneo

**Estado:** ⏳ **LISTO PARA EMPEZAR**

#### ⚠️ UX Improvements Needed (Fase 6 - Escaneo)

**Current Issues (2026-02-14):**

1. **Scanner UI**
   - ❌ No visual feedback while processing
   - ❌ No progress indicator (OCR + search + match)
   - ❌ Error recovery is unclear
   - ❌ Camera permissions don't auto-prompt (manual: Settings → Apps → Perms)

2. **Card Match Flow**
   - ❌ When multiple versions exist, selector is basic
   - ❌ No indication of WHY a card was matched (confidence score hidden)
   - ❌ No easy way to retry with different framing
   - ❌ No manual override when OCR fails completely

3. **Quick Add Form**
   - ❌ No smart defaults (remembers last used condition/location?)
   - ❌ No quantity buttons (+/-) visible
   - ❌ No confirmation animation after adding

4. **General Scan UX**
   - ❌ No batch scanning mode (add multiple cards in sequence)
   - ❌ No sound effects for capture
   - ❌ No visual confirmation of successful capture
   - ❌ No guidance for optimal card positioning

**Proposed Improvements:**

| Area | Improvement | Priority |
|------|-------------|----------|
| **Processing Feedback** | Add step-by-step progress: "Detecting..." → "Reading text..." → "Searching..." → "Match found!" | HIGH |
| **Confidence Display** | Show OCR confidence (e.g., "95% sure this is Lightning Bolt") | MEDIUM |
| **Retry UX** | Large "Retake" button, auto-retry on low confidence | HIGH |
| **Manual Override** | Fallback text input when OCR fails completely | HIGH |
| **Smart Defaults** | Remember last condition, location, language used | MEDIUM |
| **Batch Mode** | "Add another" button after successful add, running count | LOW |
| **Sound Effects** | Shutter sound on capture, success/fail sounds | LOW |
| **Visual Confirmation** | Checkmark animation, confetti on successful add | LOW |
| **Card Positioning** | Animated overlay showing "move closer" / "rotate" | MEDIUM |
| **Set Identification** | Use bottom OCR region to pre-select version | HIGH (requires backend) |

**Implementation Notes:**

```svelte
<!-- Improved Scan Progress UI -->
{#if scanState === 'processing'}
  <div class="scan-progress">
    <div class="progress-step {step >= 1 ? 'active' : ''}">
      <Scan /> Detecting card...
    </div>
    <div class="progress-step {step >= 2 ? 'active' : ''}">
      <Type /> Reading text...
    </div>
    <div class="progress-step {step >= 3 ? 'active' : ''}">
      <Search /> Searching catalog...
    </div>
  </div>
{/if}

<!-- Confidence Badge -->
{#if matchedCard}
  <div class="confidence-badge" class:high={confidence > 0.8}>
    {Math.round(confidence * 100)}% match
  </div>
{/if}

<!-- Manual Override Fallback -->
{#if ocrFailed}
  <div class="manual-override">
    <p>Couldn't read card name. Type it manually:</p>
    <input type="text" placeholder="Card name..." bind:value={manualInput} />
  </div>
{/if}
```

---

## Estructura del Proyecto

```
mtcg-app/
├── android/                    # Capacitor Android project
├── src/
│   ├── app.html                # HTML base
│   ├── app.css                 # Estilos globales + Tailwind
│   │
│   ├── lib/
│   │   ├── api/                # API client layer
│   │   │   ├── client.ts       # Fetch wrapper con auth
│   │   │   ├── auth.ts         # Auth endpoints
│   │   │   ├── library.ts      # Library endpoints
│   │   │   ├── search.ts       # Search endpoints
│   │   │   ├── catalog.ts      # Catalog endpoints
│   │   │   ├── locations.ts    # Locations endpoints
│   │   │   └── dashboard.ts    # Dashboard/aggregation endpoints
│   │   │
│   │   ├── stores/             # Svelte stores (estado global)
│   │   │   ├── auth.ts         # Auth state + tokens
│   │   │   ├── library.ts      # Collection state
│   │   │   ├── search.ts       # Search state
│   │   │   ├── locations.ts    # Locations state
│   │   │   ├── dashboard.ts    # Dashboard state
│   │   │   └── ui.ts           # UI state (toasts, loading, modals)
│   │   │
│   │   ├── components/         # Componentes reutilizables
│   │   │   ├── ui/             # Componentes genericos
│   │   │   │   ├── Button.svelte
│   │   │   │   ├── Input.svelte
│   │   │   │   ├── Modal.svelte
│   │   │   │   ├── Toast.svelte
│   │   │   │   ├── Skeleton.svelte
│   │   │   │   ├── Badge.svelte
│   │   │   │   └── EmptyState.svelte
│   │   │   │
│   │   │   ├── card/           # Componentes de cartas
│   │   │   │   ├── CardImage.svelte
│   │   │   │   ├── CardListItem.svelte
│   │   │   │   ├── CardGrid.svelte
│   │   │   │   ├── CardDetail.svelte
│   │   │   │   └── ConditionBadge.svelte
│   │   │   │
│   │   │   ├── library/        # Componentes de coleccion
│   │   │   │   ├── AddItemModal.svelte
│   │   │   │   ├── QuantitySelector.svelte
│   │   │   │   ├── FilterPanel.svelte
│   │   │   │   └── StatsCard.svelte
│   │   │   │
│   │   │   ├── location/       # Componentes de ubicaciones
│   │   │   │   ├── LocationCard.svelte
│   │   │   │   ├── LocationForm.svelte
│   │   │   │   └── LocationPicker.svelte
│   │   │   │
│   │   │   └── layout/         # Layout components
│   │   │       ├── BottomNav.svelte
│   │   │       ├── TopBar.svelte
│   │   │       └── AuthGuard.svelte
│   │   │
│   │   ├── types/              # TypeScript types
│   │   │   ├── auth.ts
│   │   │   ├── library.ts
│   │   │   ├── search.ts
│   │   │   ├── catalog.ts
│   │   │   └── common.ts
│   │   │
│   │   └── utils/              # Utilidades
│   │       ├── format.ts       # Formateo de precios, fechas
│   │       ├── colors.ts       # Colores MTG → CSS
│   │       ├── conditions.ts   # Condiciones → labels
│   │       └── debounce.ts     # Debounce para busqueda
│   │
│   └── routes/                 # Paginas (file-based routing)
│       ├── +layout.svelte      # Layout global (auth guard + bottom nav)
│       ├── +layout.ts          # Layout load (check auth)
│       ├── +page.svelte        # Home / Dashboard
│       │
│       ├── login/
│       │   └── +page.svelte    # Login
│       │
│       ├── register/
│       │   └── +page.svelte    # Register
│       │
│       ├── collection/
│       │   ├── +page.svelte    # Mi Coleccion (lista)
│       │   └── [id]/
│       │       └── +page.svelte # Detalle carta en coleccion
│       │
│       ├── search/
│       │   └── +page.svelte    # Buscar en catalogo
│       │
│       ├── catalog/
│       │   └── [id]/
│       │       └── +page.svelte # Detalle carta del catalogo
│       │
│       ├── locations/
│       │   ├── +page.svelte    # Lista de ubicaciones
│       │   └── [id]/
│       │       └── +page.svelte # Detalle de ubicacion
│       │
│       └── settings/
│           └── +page.svelte    # Perfil y settings
│
├── static/                     # Archivos estaticos
│   ├── favicon.png
│   └── icons/                  # App icons
│
├── capacitor.config.ts         # Configuracion Capacitor
├── svelte.config.js            # Configuracion SvelteKit
├── tailwind.config.js          # Configuracion TailwindCSS
├── vite.config.ts              # Configuracion Vite
├── tsconfig.json               # TypeScript config
└── package.json
```

---

## Guia de Setup Inicial

### Prerequisitos

```bash
# Node.js 20+
node --version  # v20.x.x

# Android Studio (para Capacitor Android)
# Instalar Android Studio con:
#   - Android SDK
#   - Android SDK Platform-Tools
#   - Android Virtual Device (emulator)

# Variables de entorno Android
export ANDROID_HOME=$HOME/Android/Sdk
export PATH=$PATH:$ANDROID_HOME/platform-tools
```

### Setup del Proyecto

```bash
# 1. Crear proyecto SvelteKit
cd /home/desarrollador/ProyectoMagicTCG
npm create svelte@latest frontend
# Seleccionar:
#   - Skeleton project
#   - TypeScript
#   - ESLint + Prettier

cd frontend
npm install

# 2. Agregar TailwindCSS
npx svelte-add@latest tailwindcss
npm install

# 3. Agregar componentes UI (elegir uno)
npm install -D daisyui  # O: npm install -D @skeletonlabs/skeleton

# 4. Agregar iconos
npm install lucide-svelte

# 5. Configurar SvelteKit como SPA (para Capacitor)
# En svelte.config.js: usar adapter-static
npm install -D @sveltejs/adapter-static

# 6. Agregar Capacitor
npm install @capacitor/core
npm install -D @capacitor/cli
npx cap init "MTCG Collection" com.mtcg.app --web-dir build

# 7. Agregar Android
npm install @capacitor/android
npx cap add android

# 8. Agregar plugins basicos
npm install @capacitor/app @capacitor/haptics

# 9. Build y sync
npm run build
npx cap sync android

# 10. Abrir en Android Studio
npx cap open android
```

### Configuracion SvelteKit para SPA

```javascript
// svelte.config.js
import adapter from '@sveltejs/adapter-static';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';

export default {
  preprocess: vitePreprocess(),
  kit: {
    adapter: adapter({
      pages: 'build',
      assets: 'build',
      fallback: 'index.html',  // SPA fallback
      precompress: false,
      strict: true,
    }),
  },
};
```

### Configuracion Capacitor

```typescript
// capacitor.config.ts
import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'com.mtcg.collection',
  appName: 'MTCG Collection',
  webDir: 'build',

  server: {
    // IP especial de ADB para desarrollo con emulador Android
    // 10.0.2.2 es una IP especial que el emulador Android traduce a localhost del host
    // Esto permite que la app funcione sin importar la red (WiFi, ethernet, etc.)
    // Solo funciona con EMULADOR, no con dispositivo fisico
    url: 'http://10.0.2.2:5173',

    androidScheme: 'https',
    cleartext: true, // Permite HTTP en desarrollo
  },

  android: {
    allowMixedContent: true, // Permite HTTP en desarrollo
  },

  plugins: {
    SplashScreen: {
      launchShowDuration: 2000,
      backgroundColor: '#1a1a2e',
    },
  },
};

export default config;
```

#### Configuracion para Produccion

Para produccion, se debe compilar la app sin el `server.url` para que use los archivos locales compilados:

```typescript
// capacitor.config.ts (PRODUCCION)
const config: CapacitorConfig = {
  appId: 'com.mtcg.collection',
  appName: 'MTCG Collection',
  webDir: 'build',

  // NO configurar server.url en produccion
  // La app usara los archivos compilados localmente

  android: {
    allowMixedContent: false, // HTTPS solo en produccion
  },
};

export default config;
```

**Nota:** La API URL del BFF debe configurarse como variable de entorno o build-time:

```typescript
// En desarrollo: usa proxy de Vite a localhost:8000
const API_BASE = '/api/v1';

// En produccion: debe configurarse la URL real del backend
// const API_BASE = 'https://api.mtcg.app/api/v1';
```

#### IPs Especiales de Android

| Dispositivo | IP | Descripcion |
|------------|-----|-------------|
| Emulador Android | `10.0.2.2` | IP especial ADB → localhost del host |
| Dispositivo fisico (mismo WiFi) | `192.168.x.x` | IP del host en la red local |
| Genymotion | `192.0.2.7` | IP especial de Genymotion |

### Workflow de Desarrollo

```bash
# Desarrollo web (rapido, hot reload)
npm run dev
# Abrir http://localhost:5173 en Chrome DevTools (modo mobile)

# Desarrollo Android con emulador (live reload)
# La configuracion actual usa 10.0.2.2, que funciona automaticamente con ADB
npm run dev
# La app se conectara automaticamente a localhost:5173 del host

# Build para Android (produccion)
npm run build
npx cap sync android
# En Android Studio: Build > Build Bundle / APK

# Instalar en emulador sin Android Studio
npm run build
npx cap sync android
npx cap run android
```

---

## Patrones y Convenciones

### Manejo de Estado con Svelte Stores

```typescript
// Patron: writable store + acciones como funciones exportadas

// stores/library.ts
import { writable, derived, get } from 'svelte/store';
import { libraryApi } from '$lib/api/library';

function createLibraryStore() {
  const { subscribe, set, update } = writable<LibraryState>({
    items: [],
    total: 0,
    page: 1,
    isLoading: false,
    filters: {},
  });

  return {
    subscribe,

    async fetchItems(page = 1) {
      update(s => ({ ...s, isLoading: true }));
      try {
        const state = get({ subscribe });
        const data = await libraryApi.listItems({
          ...state.filters,
          page,
          limit: 20,
        });
        update(s => ({
          ...s,
          items: page === 1 ? data.items : [...s.items, ...data.items],
          total: data.total,
          page,
          isLoading: false,
        }));
      } catch (error) {
        update(s => ({ ...s, isLoading: false }));
        throw error;
      }
    },

    async addItem(data: AddLibraryItemRequest) {
      const item = await libraryApi.addItem(data);
      update(s => ({ ...s, items: [item, ...s.items], total: s.total + 1 }));
      return item;
    },

    async deleteItem(id: string) {
      await libraryApi.deleteItem(id);
      update(s => ({
        ...s,
        items: s.items.filter(i => i.id !== id),
        total: s.total - 1,
      }));
    },

    setFilters(filters: LibraryFilters) {
      update(s => ({ ...s, filters, items: [], page: 1 }));
    },

    reset() {
      set({ items: [], total: 0, page: 1, isLoading: false, filters: {} });
    },
  };
}

export const libraryStore = createLibraryStore();
```

### Componente con Infinite Scroll

```svelte
<!-- Patron: Infinite scroll con IntersectionObserver -->
<script lang="ts">
  import { onMount } from 'svelte';
  import { libraryStore } from '$lib/stores/library';

  let sentinel: HTMLElement;

  onMount(() => {
    libraryStore.fetchItems(1);

    const observer = new IntersectionObserver((entries) => {
      if (entries[0].isIntersecting && !$libraryStore.isLoading) {
        const hasMore = $libraryStore.items.length < $libraryStore.total;
        if (hasMore) {
          libraryStore.fetchItems($libraryStore.page + 1);
        }
      }
    });

    observer.observe(sentinel);
    return () => observer.disconnect();
  });
</script>

{#each $libraryStore.items as item (item.id)}
  <CardListItem {item} />
{/each}

<div bind:this={sentinel} class="h-4" />

{#if $libraryStore.isLoading}
  <Skeleton />
{/if}
```

### Manejo de Errores

```svelte
<!-- Patron: Error handling con toast -->
<script lang="ts">
  import { addToast } from '$lib/stores/ui';

  async function handleDelete(id: string) {
    try {
      await libraryStore.deleteItem(id);
      addToast({ type: 'success', message: 'Carta eliminada' });
    } catch (error) {
      if (error.status === 404) {
        addToast({ type: 'error', message: 'Carta no encontrada' });
      } else {
        addToast({ type: 'error', message: 'Error al eliminar' });
      }
    }
  }
</script>
```

### Colores MTG

```typescript
// utils/colors.ts
export const mtgColors: Record<string, { label: string; bg: string; text: string }> = {
  W: { label: 'Blanco', bg: 'bg-yellow-100', text: 'text-yellow-800' },
  U: { label: 'Azul', bg: 'bg-blue-100', text: 'text-blue-800' },
  B: { label: 'Negro', bg: 'bg-gray-800', text: 'text-gray-100' },
  R: { label: 'Rojo', bg: 'bg-red-100', text: 'text-red-800' },
  G: { label: 'Verde', bg: 'bg-green-100', text: 'text-green-800' },
  C: { label: 'Incoloro', bg: 'bg-gray-200', text: 'text-gray-700' },
};

// Condiciones de carta
export const conditions: Record<string, { label: string; color: string }> = {
  mint: { label: 'Mint', color: 'text-emerald-600' },
  near_mint: { label: 'Near Mint', color: 'text-green-600' },
  lightly_played: { label: 'Lightly Played', color: 'text-lime-600' },
  moderately_played: { label: 'Moderately Played', color: 'text-yellow-600' },
  heavily_played: { label: 'Heavily Played', color: 'text-orange-600' },
  damaged: { label: 'Damaged', color: 'text-red-600' },
};
```

---

## Referencia de API del BFF

### Endpoints por Pantalla

| Pantalla | Endpoints Usados |
|----------|-----------------|
| Login | `POST /auth/login` |
| Register | `POST /auth/register` |
| Dashboard | `GET /dashboard` |
| Mi Coleccion | `GET /library/items`, `DELETE /library/items/:id`, `GET /library/stats` |
| Detalle Carta (coleccion) | `GET /library/items/:id`, `PATCH /library/items/:id`, `PUT /library/items/:id/location` |
| Buscar Catalogo | `POST /search`, `POST /search/suggest`, `GET /search/sets`, `/rarities`, `/types` |
| Detalle Carta (catalogo) | `GET /cards/:id`, `POST /library/items` |
| Ubicaciones | `GET /library/locations`, `POST /library/locations` |
| Detalle Ubicacion | `GET /library/locations/:id/items`, `GET /library/locations/:id/stats`, `PUT /library/locations/:id`, `DELETE /library/locations/:id` |
| Settings | `GET /auth/me`, `POST /auth/change-password`, `POST /auth/logout` |

### Autenticacion

Todos los endpoints (excepto `/auth/login`, `/auth/register`, `/health`) requieren el header:

```
Authorization: Bearer <access_token>
```

El `access_token` se obtiene en login y se refresca con `POST /auth/refresh` cuando expira (HTTP 401).

### Flujo de Token

```
1. Login → { access_token, refresh_token, expires_in }
2. Guardar ambos tokens en SecureStorage (Capacitor)
3. Incluir access_token en cada request
4. Si 401 → usar refresh_token para obtener nuevos tokens
5. Si refresh falla → redirigir a login
```

### Imagenes de Cartas

Las imagenes de cartas vienen del campo `image_uri` en los resultados de busqueda y catalogo. Son URLs de Scryfall (ejemplo: `https://cards.scryfall.io/normal/front/...`). Se pueden usar directamente en `<img>` tags. Para optimizar en mobile, considerar usar la version `small` o `normal` de Scryfall.

### Paginacion

La mayoria de endpoints de lista soportan:
- `page` (int, default 1)
- `limit` (int, default 50, max 100)

Respuesta incluye:
- `total` (int) - total de items
- `items` (array) - items de la pagina actual
- `has_next` (bool, solo en search) - si hay mas paginas

### Rate Limiting

El BFF aplica rate limiting. Si recibis HTTP 429:
- Esperar el tiempo indicado en el header `Retry-After`
- Implementar exponential backoff
- Los endpoints de auth tienen rate limit mas estricto (por email)

---

## Resumen y Proximos Pasos

### Orden de Implementacion

```
Fase 0: Setup (SvelteKit + Capacitor + Tailwind)
  ↓
Fase 1: Auth (login, register, layout, bottom nav)
  ↓
Fase 2: Dashboard + Busqueda (home stats, search catalog)
  ↓
Fase 3: Coleccion (CRUD completo de cartas)
  ↓
Fase 4: Ubicaciones (binders, cajas, mover cartas)
  ↓
Fase 5: Polish (UX, errores, loading, dark mode)
  ↓
Fase 6: Avanzado (WebSocket, camara, offline, batch)
```

### Para la Proxima Sesion

Empezar por **Fase 0 + Fase 1**: crear el proyecto SvelteKit con Capacitor, implementar auth, y tener el layout base con bottom navigation funcionando en Android.

Esto da la base sobre la cual se construyen todas las demas pantallas.

---

## Historial de Cambios

### 2026-02-12 - Fase 5 Completada: Navegación Híbrida + Mejoras

**Estado:** ✅ **COMPLETADO** - Listo para Fase 6 (Escaneo)

**Navegación Híbrida Implementada:**
- **Bottom Nav** simplificada a 3 items: Colección, Scan, Perfil
- **Drawer lateral** con swipe desde borde izquierdo o hamburger menu
- Componentes creados: `Drawer.svelte`, `TopBar.svelte` actualizado con hamburger
- Drawer contiene: Inicio, Colección, Mazos, Contenedores, Buscar, Perfil

**Mejoras de UX:**
- Imágenes de cartas en vista de deck (fix backend: `image_uri` en `get_deck_items`)
- Vista de item individual ahora muestra imagen grande de la carta
- Sacado "Catalog ID" de la vista de item (menos clutter)
- **Set names completos** en selector de versiones (ej: "Dominaria United (DMU)")

**Fix Base de Datos:**
- Actualizados 1,028 sets con nombres completos desde Scryfall API
- Script: descarga de `/sets`, UPDATE masivo en `catalog_item.set_name`

**Versión actualizada:**
- `0.1.0` → `0.6.0`

**Componentes de navegación:**
- `src/lib/components/layout/Drawer.svelte` - Panel lateral con gestures
- `src/lib/components/layout/TopBar.svelte` - Barra superior con hamburger menu
- `src/lib/components/layout/BottomNav.svelte` - Navegación inferior (3 items)
- `src/routes/(app)/+layout.svelte` - Layout integrado con drawer y gestures

**Fix Backend (Library Service):**
- `deck_routes.py:get_deck_items` ahora incluye `image_uri` del catálogo

---

### 2026-02-12 - Fase 5 Completada: Haptic Feedback + Bug Fix

**Estado:** ✅ **COMPLETADO** (4/4 componentes críticos)

**Bug Fix Backend:**
- Corregido `_CARD_CONDITION_INT_TO_STR[3]` de `"played"` a `"moderately_played"` para compatibilidad con frontend
- Alias `"played"` sigue funcionando para entrada legacy

**Haptic Feedback Implementado:**
- Instalado `@capacitor/haptics`
- Creado wrapper `haptics.ts` con todos los patrones
- Integración automática con toast system
- Página de testing `/test-haptics`

**Fase 5 Status:** ✅ **100% COMPLETADA**
- Toast Notification System ✅
- Error Handling Visual ✅
- Loading States Mejorados ✅
- Haptic Feedback ✅

**Próximos pasos:**
- ✅ **LISTO PARA FASE 6:** Escaneo de cartas con cámara + OCR

---

### 2026-02-10 - Fase 5 Completada: Polish Crítico para Escaneo

**Estado:** ✅ **COMPLETADO** (3/4 componentes críticos)

**Enfoque estratégico:**
- NO implementar toda la Fase 5 completa
- Implementar SOLO los items críticos necesarios para el escaneo (Fase 6)
- Posponer items no críticos para después del escaneo

**Documentación:**
- ✅ [`docs/FASE_5_POLISH_CRITICO.md`](./FASE_5_POLISH_CRITICO.md) - Plan + implementación completa

**Items críticos completados:**
1. ✅ **Toast Notification System** - 4 tipos con iconos, animaciones, auto-dismiss
2. ✅ **Error Handling Visual** - ErrorMessage component con 6 tipos de error
3. ✅ **Loading States Mejorados** - Progress bars, spinners, 5 tipos de skeletons
4. ⏸️ **Haptic Feedback** - Pospuesto (nice-to-have, ~15 min)

**Componentes creados:**
- `Toast.svelte` - Mejorado con iconos (CheckCircle, XCircle, AlertTriangle, Info)
- `ErrorMessage.svelte` - Nuevo, con sugerencias y retry
- `LoadingState.svelte` - Nuevo, spinner + progress bar
- `Skeleton.svelte` - Nuevo, 5 tipos (card, list, image, stats, text)

**Páginas de testing:**
- `/test-toast` - Testing de toasts
- `/test-errors` - Display de errores
- `/test-errors/simulate` - Simulador de errores reales
- `/test-loading` - Testing de loading states con simulador de escaneo

**Integración:**
- ✅ Toasts automáticos en library CRUD operations
- ✅ ErrorMessage en `/collection` con retry
- ✅ Skeletons en `/collection` (carga inicial)
- ✅ Mensajes específicos por tipo de error (network, server, etc.)

**Tiempo real:** ~1.5 horas

**Próximos pasos:**
- ✅ **LISTO PARA FASE 6:** Escaneo de cartas con cámara + OCR
- ✅ Catálogo completo: 112,135 cartas MTG importadas
- ✅ Componentes de UX preparados para escaneo
- Opcional: Completar Haptic Feedback (~15 min)

---

### 2026-02-09 - Fase 4 Completada: Ubicaciones/Contenedores

**Completado:**
- ✅ Fase 1: Auth + Layout Base (login, register, bottom navigation)
- ✅ Fase 2: Dashboard + Búsqueda en Catálogo
- ✅ Fase 3: Mi Colección - CRUD Completo
- ✅ Fase 4: Ubicaciones/Contenedores - CRUD Completo

**Componentes creados en Fase 4:**
- `LocationCard.svelte` - Tarjeta de ubicación con icono por tipo
- `LocationFormModal.svelte` - Modal para crear/editar ubicaciones

**Funcionalidades implementadas:**
- CRUD completo de contenedores (crear, editar, eliminar)
- Vista de detalle con items dentro del contenedor
- Iconos diferenciados: 📁 Binder, 📦 Caja, 🃏 Sleeve, 🎴 Deck, 📂 Otro
- Asignación de items a contenedores (vía selector en formulario)
- Cambio de ubicación de items (editando el item)
- Filtro de items por ubicación en la colección
- Stats por contenedor (cantidad de items)

**Nota sobre Drag-and-Drop:**
- NO implementado (considerado "nice-to-have", no crítico)
- El movimiento de cartas funciona mediante selector en el formulario
- Más __REDACTADO_PASSWORDS__ y móvil-friendly que drag-and-drop
- Documentación incluida sobre cómo implementarlo si se desea en el futuro

**Próximos pasos:**
- Fase 5: Polish - UX mejorada, errores, loading states, dark mode
- Fase 6: Features avanzados (WebSocket, cámara, offline, batch)

**Notas importantes:**
1. La IP `10.0.2.2` solo funciona con emulador Android, no con dispositivo físico
2. Para dispositivo físico, usar la IP del host en la red local (ej: `192.168.1.x`)
3. En producción, eliminar `server.url` para usar los archivos compilados localmente
4. La API del BFF se configura en `frontend/src/lib/api/client.ts` con `/api/v1` (proxy de Vite)

### 2026-02-09 - Fase 3 Completada: Mi Colección CRUD

**Completado:**
- ✅ Fase 1: Auth + Layout Base (login, register, bottom navigation)
- ✅ Fase 2: Dashboard + Búsqueda en Catálogo
- ✅ Fase 3: Mi Colección - CRUD Completo

**Componentes creados en Fase 3:**
- `ConditionBadge.svelte` - Badge color-coded para condiciones
- `QuantitySelector.svelte` - Selector de cantidad con botones +/-
- `SwipeableItem.svelte` - Wrapper con swipe-to-delete gesture
- `ItemFormModal.svelte` - Modal para agregar/editar items
- `CollectionStats.svelte` - Panel de estadísticas
- `Filters.svelte` - Panel de filtros (condición, foil, ubicación)
- `SearchBar.svelte` - Input de búsqueda con debounce
- `ItemCard.svelte` - Card individual con acciones
- `EmptyState.svelte` - Estado vacío con acción
- `LoadingSpinner.svelte` - Spinner de carga

**Funcionalidades implementadas:**
- Infinite scroll con IntersectionObserver API
- Filtros por condición, foil-only, y ubicación
- Búsqueda con debounce de 300ms
- CRUD completo de items (crear, leer, actualizar, eliminar)
- Edición inline de cantidad con botones +/-
- Swipe-to-delete con confirmación (touch y mouse)
- Badges de condición con código de colores
- Actualización automática de stats después de cambios

**Bug fixes aplicados al backend (Library Service):**
- `GET /library/items` ahora incluye `card_name` (bulk query)
- `PUT /library/items/{id}` ahora soporta actualización (antes solo PATCH)
- `UpdateItemRequest` ahora incluye `location_id`
- `LibraryItemResponse` ahora incluye `location_id` y `location_name`
- Todos los endpoints de items devuelven datos de ubicación

**Próximos pasos:**
- Fase 4: Ubicaciones - CRUD completo de contenedores
- Fase 5: Polish - UX mejorada, errores, loading states

**Notas importantes:**
1. La IP `10.0.2.2` solo funciona con emulador Android, no con dispositivo físico
2. Para dispositivo físico, usar la IP del host en la red local (ej: `192.168.1.x`)
3. En producción, eliminar `server.url` para usar los archivos compilados localmente
4. La API del BFF se configura en `frontend/src/lib/api/client.ts` con `/api/v1` (proxy de Vite)

### 2026-02-08 - Fase 2 Completada

**Completado:**
- ✅ Fase 1: Auth + Layout Base (login, register, bottom navigation)
- ✅ Fase 2: Dashboard + Búsqueda en Catálogo

**Implementación:**
- Login/registro funcionando con JWT
- Búsqueda de cartas con autocomplete y debounce
- Búsqueda híbrida en backend (prefix + ranked)
- Bottom navigation con tabs funcionales
- Configuración de Android con IP 10.0.2.2 (ADB special IP)

---

### 2026-02-17 - Búsqueda Semántica (UI completa, backend roto)

**Implementado:**
- ✅ `src/lib/api/search.ts` — módulo API: `searchCatalogSemantic()`, `searchMyCollection()`, `fetchGames()`
- ✅ `src/lib/stores/search.ts` — store con query, scope ('catalog'|'collection'), gameId, results, loading, error
- ✅ `src/lib/components/search/ScopeSelector.svelte` — segmented control "Mi Colección" / "Catálogo"
- ✅ `src/lib/components/search/GameFilter.svelte` — pills horizontales scrollables por juego
- ✅ `src/lib/components/search/SimilarityBadge.svelte` — badge % similitud (verde ≥80%, amarillo ≥60%, rojo <60%)
- ✅ `src/lib/components/search/CatalogResultCard.svelte` — card con imagen, nombre, tipo, mana, set, rarity
- ✅ `src/lib/components/search/CollectionResultCard.svelte` — card con printings, condición, ubicación/mazo
- ✅ `src/routes/(app)/search/+page.svelte` — reemplaza placeholder "En construcción", UI completa
- ✅ Tipos agregados en `src/lib/api/types.ts`: `SemanticSearchResult`, `SemanticSearchResponse`, `CollectionPrinting`, `CollectionSearchResult`, `CollectionSearchResponse`
- ✅ APK instalado en dispositivo (build exitoso 2026-02-17)

**❌ No funciona end-to-end:**
La UI está implementada pero los endpoints de backend (`GET /search/semantic`, `GET /search/my-collection`) devuelven resultados vacíos. El Vector Indexer tiene 37,165 embeddings indexados con E5 prefixes correctos, pero la búsqueda no retorna resultados. Causa desconocida — pendiente investigar.

**Próximos pasos:**
- Investigar y arreglar búsqueda semántica en backend
- Minor UI fixes en `/search` (UX improvements)
- Exact match flow en escaneo (Fase 6 pendiente)
