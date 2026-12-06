# MCP Server para BFF - Diseño e Implementación

**Fecha:** 2026-02-16
**Estado:** 📝 Diseño

## 🎯 Objetivo

Crear un servidor MCP (Model Context Protocol) que permita a Claude interactuar directamente con el BFF API del sistema MTCG.

## 🤔 ¿Qué es MCP?

**Model Context Protocol (MCP)** es el protocolo que Claude usa para conectarse a herramientas externas. Permite que Claude:
- Llame a APIs
- Ejecute comandos
- Acceda a datos externos
- Interactúe con sistemas en tiempo real

Un MCP Server expone funcionalidades como "tools" que Claude puede invocar durante una conversación.

## 💡 ¿Por qué un MCP para el BFF?

### Casos de Uso

1. **Testing Interactivo**
   - Probar endpoints del BFF directamente desde conversación con Claude
   - Verificar respuestas y errores sin usar curl/Postman
   - Debugging en tiempo real

2. **Demostración del Sistema**
   - Mostrar funcionalidad completa sin frontend
   - Probar flujos E2E (buscar → agregar a librería → ver colección)
   - Validar integración entre servicios

3. **Desarrollo Asistido**
   - Claude puede ayudar a debuggear problemas accediendo directamente a la API
   - Ver estado real de datos en la DB
   - Generar datos de prueba

4. **Documentación Viva**
   - Los tools del MCP sirven como documentación ejecutable
   - Ejemplos reales de uso de cada endpoint

## 🛠️ Operaciones a Exponer

### 1. Búsqueda y Catálogo

#### `search_cards`
Buscar cartas por texto (full-text search).

**Parámetros:**
- `query` (string, __REDACTADO_AUTH__): Texto a buscar
- `game` (string, opcional): Filtrar por juego (mtg, lairen)
- `limit` (int, opcional): Máximo de resultados (default: 20)

**Ejemplo:**
```json
{
  "query": "lightning bolt",
  "game": "mtg",
  "limit": 10
}
```

#### `search_semantic`
Búsqueda semántica (cuando esté disponible).

**Parámetros:**
- `query` (string, __REDACTADO_AUTH__): Descripción semántica
- `game` (string, opcional): Filtrar por juego
- `limit` (int, opcional): Máximo de resultados

**Ejemplo:**
```json
{
  "query": "cartas rojas que hacen daño directo",
  "game": "mtg",
  "limit": 5
}
```

#### `get_card_details`
Obtener detalles completos de una carta.

**Parámetros:**
- `card_id` (string, __REDACTADO_AUTH__): UUID de la carta

#### `list_sets`
Listar todos los sets disponibles.

**Parámetros:**
- `game` (string, opcional): Filtrar por juego

---

### 2. Librería Personal

#### `list_library_items`
Ver items de la colección del usuario.

**Parámetros:**
- `game` (string, opcional): Filtrar por juego
- `condition` (string, opcional): Filtrar por condición
- `location_id` (string, opcional): Filtrar por ubicación
- `limit` (int, opcional): Máximo de resultados (default: 50)
- `offset` (int, opcional): Para paginación

#### `add_to_library`
Agregar una carta a la librería.

**Parámetros:**
- `catalog_card_id` (string, __REDACTADO_AUTH__): UUID de la carta del catálogo
- `quantity` (int, opcional): Cantidad (default: 1)
- `condition` (string, opcional): Condición (mint, near_mint, excellent, good, light_played, played, poor)
- `is_foil` (bool, opcional): Si es foil (default: false)
- `location_id` (string, opcional): UUID de ubicación
- `notes` (string, opcional): Notas personales

#### `update_library_item`
Actualizar un item existente.

**Parámetros:**
- `item_id` (string, __REDACTADO_AUTH__): UUID del item
- `quantity` (int, opcional): Nueva cantidad
- `condition` (string, opcional): Nueva condición
- `location_id` (string, opcional): Nueva ubicación
- `notes` (string, opcional): Nuevas notas

#### `delete_library_item`
Eliminar un item de la librería.

**Parámetros:**
- `item_id` (string, __REDACTADO_AUTH__): UUID del item

---

### 3. Ubicaciones

#### `list_locations`
Listar ubicaciones/contenedores.

**Parámetros:**
- `type` (string, opcional): Filtrar por tipo (box, binder, deck, other)

#### `create_location`
Crear una nueva ubicación.

**Parámetros:**
- `name` (string, __REDACTADO_AUTH__): Nombre de la ubicación
- `type` (string, __REDACTADO_AUTH__): Tipo (box, binder, deck, other)
- `description` (string, opcional): Descripción

#### `update_location`
Actualizar una ubicación.

**Parámetros:**
- `location_id` (string, __REDACTADO_AUTH__): UUID de ubicación
- `name` (string, opcional): Nuevo nombre
- `description` (string, opcional): Nueva descripción

#### `delete_location`
Eliminar una ubicación.

**Parámetros:**
- `location_id` (string, __REDACTADO_AUTH__): UUID de ubicación

---

### 4. Dashboard y Estadísticas

#### `get_dashboard_stats`
Obtener estadísticas generales de la colección.

**Retorna:**
- Total de cartas
- Total de cartas únicas
- Distribución por condición
- Distribución por juego
- Distribución por rareza
- Valor estimado (si disponible)

---

## 🏗️ Arquitectura del MCP Server

### Estructura de Archivos

```
ProyectoMagicTCG/
├── mcp/
│   ├── __init__.py
│   ├── server.py              # MCP server principal
│   ├── tools/
│   │   ├── __init__.py
│   │   ├── search.py          # Tools de búsqueda
│   │   ├── library.py         # Tools de librería
│   │   ├── locations.py       # Tools de ubicaciones
│   │   └── dashboard.py       # Tools de stats
│   ├── client.py              # Cliente HTTP para BFF
│   ├── config.py              # Configuración
│   └── README.md
├── pyproject.toml             # Agregar dependencias
└── scripts/
    └── start-mcp.sh           # Script para iniciar MCP
```

### Stack Técnico

- **Framework MCP:** `mcp` Python package (official Anthropic MCP SDK)
- **HTTP Client:** `httpx` (async)
- **Auth:** JWT token management
- **Config:** Environment variables + `.env`

### Flujo de Comunicación

```
┌─────────┐                ┌──────────────┐                ┌──────────┐
│ Claude  │ ◄──── MCP ────►│  MCP Server  │ ◄──── HTTP ───►│   BFF    │
└─────────┘     (stdio)    └──────────────┘   (JWT auth)   └──────────┘
                                   │
                                   │ reads config
                                   ▼
                             ┌──────────┐
                             │   .env   │
                             └──────────┘
```

### Configuración

El MCP server lee configuración de variables de ambiente:

```bash
# .env o ~/.mcp/bff/.env
MCP_BFF_BASE_URL=http://localhost:8000
MCP_BFF_USERNAME=test@example.com
MCP_BFF_PASSWORD=__REDACTADO_PASSWORD__
MCP_BFF_TENANT_ID=default
```

El MCP server:
1. Lee credenciales al iniciar
2. Hace login al BFF (`POST /api/v1/auth/login`)
3. Guarda JWT token en memoria
4. Renueva token automáticamente antes de expirar
5. Usa token en todas las requests subsiguientes

---

## 📝 Implementación

### Fase 1: Setup Básico
- [ ] Crear estructura de carpetas `mcp/`
- [ ] Instalar dependencias (`mcp`, `httpx`)
- [ ] Crear `client.py` con HTTP client + JWT auth
- [ ] Crear `server.py` con MCP server básico
- [ ] Test: ping al BFF

### Fase 2: Tools de Búsqueda
- [ ] `search_cards`
- [ ] `get_card_details`
- [ ] `list_sets`
- [ ] Test: buscar cartas MTG

### Fase 3: Tools de Librería
- [ ] `list_library_items`
- [ ] `add_to_library`
- [ ] `update_library_item`
- [ ] `delete_library_item`
- [ ] Test: CRUD completo

### Fase 4: Tools de Ubicaciones
- [ ] `list_locations`
- [ ] `create_location`
- [ ] `update_location`
- [ ] `delete_location`

### Fase 5: Dashboard
- [ ] `get_dashboard_stats`

### Fase 6: Búsqueda Semántica
- [ ] `search_semantic` (cuando vector indexing esté completo)

---

## 🚀 Uso del MCP

### Configuración en Claude Desktop

Agregar al `~/.claude/config.json`:

```json
{
  "mcpServers": {
    "mtcg-bff": {
      "command": "python",
      "args": [
        "/home/desarrollador/ProyectoMagicTCG/mcp/server.py"
      ],
      "env": {
        "MCP_BFF_BASE_URL": "http://localhost:8000",
        "MCP_BFF_USERNAME": "test@example.com",
        "MCP_BFF_PASSWORD": "__REDACTADO_PASSWORD__"
      }
    }
  }
}
```

### Ejemplo de Uso en Conversación

**Usuario:**
> "Busca cartas de rayo en Magic"

**Claude (internamente):**
```python
# Llama a search_cards tool
{
  "query": "lightning",
  "game": "mtg",
  "limit": 10
}
```

**Claude (respuesta):**
> "Encontré 10 cartas relacionadas con 'lightning':
> 1. Lightning Bolt - Instant roja que hace 3 de daño
> 2. Lightning Strike - Similar a Bolt pero cuesta 1R
> ..."

**Usuario:**
> "Agrega Lightning Bolt a mi colección"

**Claude (internamente):**
```python
# Llama a add_to_library tool
{
  "catalog_card_id": "uuid-de-lightning-bolt",
  "quantity": 1,
  "condition": "near_mint"
}
```

---

## 🔐 Seguridad

### Consideraciones

1. **Credenciales:**
   - No hardcodear en código
   - Usar variables de ambiente o archivo `.env` con permisos restrictivos
   - NO commitear `.env` al repo

2. **JWT Token:**
   - Guardar en memoria (no en disco)
   - Renovar antes de expirar
   - No loggear el token

3. **Validación:**
   - Validar todos los inputs antes de enviar al BFF
   - Sanitizar strings para evitar injection
   - Respetar límites de rate limiting del BFF

4. **Scope:**
   - El MCP solo debe exponer operaciones de **lectura** y **escritura de librería personal**
   - NO exponer operaciones admin (crear usuarios, modificar catálogo, etc.)
   - Operaciones limitadas al tenant del usuario autenticado

---

## 🧪 Testing

### Test Manual

```bash
# Iniciar MCP server en modo test
python mcp/server.py --test

# Verificar tools disponibles
python mcp/server.py --list-tools

# Test individual de un tool
python mcp/server.py --test-tool search_cards --query "lightning bolt"
```

### Test Automatizado

Crear `tests/test_mcp.py`:
- Test de autenticación
- Test de cada tool con inputs válidos
- Test de manejo de errores (401, 404, 500)
- Test de renovación de token

---

## 📊 Monitoreo

### Logs

El MCP server debe loggear:
- Inicio/shutdown
- Login exitoso/fallido
- Cada tool invocation (nombre + params)
- Errores HTTP del BFF
- Renovación de token

Formato:
```
[2026-02-16 18:30:45] INFO: MCP Server started
[2026-02-16 18:30:46] INFO: Authenticated as test@example.com
[2026-02-16 18:31:10] INFO: Tool invoked: search_cards(query="lightning bolt", game="mtg")
[2026-02-16 18:31:11] INFO: Tool returned 10 results
```

### Métricas (futuro)

- Total de tool invocations
- Tools más usados
- Tasa de errores por tool
- Latencia promedio por tool

---

## 🔮 Futuro

### Mejoras Posibles

1. **Cache local:**
   - Cachear resultados de búsquedas frecuentes
   - Invalidar cache cuando se modifica la librería

2. **Modo offline:**
   - Cachear catálogo localmente
   - Sincronizar cambios cuando vuelva conexión

3. **Batch operations:**
   - `bulk_add_to_library` para agregar múltiples cartas
   - `bulk_update_locations` para mover cartas en masa

4. **Integraciones:**
   - Export a CSV/Excel
   - Import desde listas de decks (TappedOut, MTGGoldfish)

5. **AI Enhancements:**
   - Sugerencias de cartas similares
   - Detección automática de nombres mal escritos
   - Recomendaciones de ubicación según tipo de carta

---

## 📚 Referencias

- [Model Context Protocol Documentation](https://modelcontextprotocol.io)
- [Anthropic MCP Python SDK](https://github.com/anthropics/mcp-python-sdk)
- [BFF API Documentation](../microservices/bff/README.md)

---

## ✅ Checklist Pre-Implementación

Antes de empezar a codear, verificar:

- [ ] BFF está corriendo y accesible (`http://localhost:8000`)
- [ ] Usuario de prueba existe y puede hacer login
- [ ] Endpoints del BFF funcionan correctamente
- [ ] Dependencias MCP disponibles (`pip install mcp httpx`)
- [ ] Estructura de carpetas clara
- [ ] Plan de testing definido

---

**Próximo Paso:** Implementar Fase 1 (Setup Básico)
