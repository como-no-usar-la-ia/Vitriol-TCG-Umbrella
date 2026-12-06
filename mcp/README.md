# MCP Server para BFF API

Servidor MCP (Model Context Protocol) que permite a Claude interactuar con el BFF API del sistema MTCG.

## 🚀 Instalación

```bash
cd /home/desarrollador/ProyectoMagicTCG/mcp
pip install -r requirements.txt
```

## ⚙️ Configuración

### Variables de Ambiente

Crear archivo `.env` o exportar variables:

```bash
export MCP_BFF_BASE_URL="http://localhost:8000"
export MCP_BFF_USERNAME="test@example.com"
export MCP_BFF_PASSWORD="__REDACTADO_PASSWORD__"
export MCP_BFF_TENANT_ID="default"
```

### Configuración en Claude Desktop

Agregar al archivo `~/.config/Claude/claude_desktop_config.json`:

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
        "MCP_BFF_PASSWORD": "__REDACTADO_PASSWORD__",
        "MCP_BFF_TENANT_ID": "default"
      }
    }
  }
}
```

Luego reiniciar Claude Desktop.

## 🛠️ Tools Disponibles

### Búsqueda y Catálogo

- **`search_cards`** - Buscar cartas por texto
- **`get_card_details`** - Ver detalles de una carta
- **`list_sets`** - Listar sets disponibles
- **`search_semantic`** - Búsqueda semántica (cuando esté disponible)

### Librería Personal

- **`list_library_items`** - Ver items de tu colección
- **`add_to_library`** - Agregar carta a la librería
- **`update_library_item`** - Actualizar item existente
- **`delete_library_item`** - Eliminar item

### Ubicaciones

- **`list_locations`** - Ver ubicaciones/contenedores
- **`create_location`** - Crear nueva ubicación
- **`update_location`** - Actualizar ubicación
- **`delete_location`** - Eliminar ubicación

### Dashboard

- **`get_dashboard_stats`** - Ver estadísticas de colección

## 📝 Ejemplos de Uso

### En conversación con Claude:

**Usuario:**
> Busca cartas de rayo en Magic

**Claude usa:**
```json
{
  "tool": "search_cards",
  "arguments": {
    "query": "lightning",
    "game": "mtg",
    "limit": 10
  }
}
```

**Usuario:**
> Agrega Lightning Bolt a mi colección

**Claude usa:**
```json
{
  "tool": "add_to_library",
  "arguments": {
    "catalog_card_id": "<uuid-de-la-carta>",
    "quantity": 1,
    "condition": "near_mint"
  }
}
```

## 🧪 Testing Manual

```bash
# Test directo (sin Claude)
cd /home/desarrollador/ProyectoMagicTCG

# Simular request MCP
echo '{"method":"tools/list","id":1}' | python mcp/server.py

# Test de búsqueda
echo '{"method":"tools/call","id":2,"params":{"name":"search_cards","arguments":{"query":"lightning bolt","game":"mtg"}}}' | python mcp/server.py
```

## 🔒 Seguridad

- Credenciales se leen de variables de ambiente (no hardcoded)
- JWT token se guarda en memoria (no en disco)
- Token se renueva automáticamente antes de expirar
- Todas las operaciones limitadas al tenant del usuario autenticado

## 📊 Logs

Los logs se escriben a stderr:

```
[2026-02-16 18:30:45] INFO: MCP Server initialized
[2026-02-16 18:30:46] INFO: Client initialized
[2026-02-16 18:31:10] INFO: Tool called: search_cards
[2026-02-16 18:31:11] INFO: Tool completed: search_cards
```

## 🐛 Troubleshooting

### Error: "Connection refused"

Verificar que el BFF esté corriendo:
```bash
curl http://localhost:8000/health
```

### Error: "Authentication failed"

Verificar credenciales:
```bash
curl -X POST http://localhost:8000/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"test@example.com","password":"__REDACTADO_PASSWORD__","tenant_id":"default"}'
```

### Error: "Tool not found"

Verificar que el servidor MCP tenga el tool:
```bash
echo '{"method":"tools/list","id":1}' | python mcp/server.py | jq '.tools[].name'
```

## 📚 Documentación

Ver diseño completo en: [`../docs/MCP_BFF_DESIGN.md`](../docs/MCP_BFF_DESIGN.md)
