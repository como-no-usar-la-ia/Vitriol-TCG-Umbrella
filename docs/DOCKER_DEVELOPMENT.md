# Docker Development Workflow

Guía para el desarrollo con Docker y hot-reload en el proyecto Multi-TCG.

## Tabla de Contenidos

- [Arquitectura de Desarrollo](#arquitectura-de-desarrollo)
- [Hot-Reload Configuration](#hot-reload-configuration)
- [Workflow Diario](#workflow-diario)
- [Troubleshooting](#troubleshooting)

## Arquitectura de Desarrollo

### Volume Mounts vs COPY

**Antes (Producción):**
```dockerfile
# Dockerfile copia código durante build
COPY microservices/bff/src/bff_service /app/bff_service/
```

**Problema:** Cambios en el host no se reflejan en el contenedor. Requiere rebuild completo.

**Ahora (Desarrollo):**
```yaml
# docker-compose.services.yml monta código como volumen
volumes:
  - ../microservices/bff/src/bff_service:/app/bff_service
```

**Ventaja:** Cambios en el host se reflejan instantáneamente en el contenedor.

### Servicios Configurados

Todos los microservices tienen volume mounts en `infra/docker-compose.services.yml`:

| Service | Auto-Reload | Notas |
|---------|-------------|-------|
| **BFF** | ✅ Sí | `--reload` flag habilitado, Uvicorn WatchFiles |
| **Catalog** | ⚠️ No | Volúmenes montados, requiere restart manual |
| **Library** | ⚠️ No | Volúmenes montados, requiere restart manual |
| **Ingest** | ⚠️ No | Volúmenes montados, requiere restart manual |
| **Search** | ⚠️ No | Volúmenes montados, requiere restart manual |

## Hot-Reload Configuration

### BFF Service (Auto-Reload Completo)

```yaml
# docker-compose.services.yml
bff:
  volumes:
    - ../microservices/bff/src/bff_service:/app/bff_service
    - ../packages/mtcg-common/src/mtcg_common:/app/mtcg_common
    - ../packages/events/src/mtcg_events:/app/mtcg_events
    - ../packages/mtcg-nats-common/src/mtcg_nats_common:/app/mtcg_nats_common
    - ../packages/mtcg-common-tests/src/mtcg_common_tests:/app/mtcg_common_tests
  command: ["python", "-m", "bff_service.cli", "serve", "--reload"]
```

**Logs de auto-reload:**
```
INFO:     Will watch for changes in these directories: ['/app']
INFO:     Started reloader process [1] using WatchFiles
WARNING:  WatchFiles detected changes in 'bff_service/api/routes/library.py'. Reloading...
INFO:     Started server process [39]
```

### Otros Servicios (Volume Mount Only)

```yaml
# docker-compose.services.yml
catalog:
  volumes:
    - ../microservices/catalog/src/catalog_service:/app/catalog_service
    - ../packages/mtcg-common/src/mtcg_common:/app/mtcg_common
    - ../packages/events/src/mtcg_events:/app/mtcg_events
    - ../packages/mtcg-nats-common/src/mtcg_nats_common:/app/mtcg_nats_common
  # Sin --reload flag, requiere restart manual
```

## Workflow Diario

### 1. Iniciar Servicios

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Desarrollo básico (infra + HTTP APIs)
make dev

# O manualmente
docker compose -f docker-compose.yml -f docker-compose.services.yml up -d
```

### 2. Verificar Estado

```bash
# Ver logs de todos los servicios
docker compose -f docker-compose.yml -f docker-compose.services.yml logs -f

# Ver logs de un servicio específico
docker logs mtcg-bff -f

# Verificar health
curl http://localhost:8000/health
```

### 3. Editar Código

#### BFF Service (Auto-Reload)

```bash
# Editar código
vim ../microservices/bff/src/bff_service/api/routes/library.py

# Guardar el archivo
# ✅ El servicio se recarga automáticamente (ver logs)
docker logs mtcg-bff --tail 10
# Verás: "WARNING: WatchFiles detected changes..."
```

#### Otros Servicios (Manual Restart)

```bash
# Editar código
vim ../microservices/library/src/library_service/api/routes/items.py

# Guardar y reiniciar el servicio
docker compose -f docker-compose.yml -f docker-compose.services.yml restart library

# Verificar logs
docker logs mtcg-library -f
```

### 4. Editar Paquetes Compartidos

Los paquetes compartidos también están montados como volúmenes:

```bash
# Editar código compartido
vim ../packages/mtcg-common/src/mtcg_common/security/jwt.py

# BFF: auto-reload automático
# Otros: restart manual
docker compose -f docker-compose.yml -f docker-compose.services.yml restart catalog library ingest search
```

### 5. Probar Cambios

```bash
# Usar curl o el frontend mobile
curl -X POST http://localhost:8000/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{
    "email": "test@example.com",
    "password": "__REDACTADO_PASSWORD__"
  }'

# O desde el frontend
cd ../frontend
npm run dev
```

## Troubleshooting

### Problema: Cambios no se reflejan

**Síntomas:** Editas código pero el contenedor sigue ejecutando código antiguo.

**Soluciones:**

1. **Verificar que los volúmenes están montados:**
```bash
docker inspect mtcg-bff | grep -A 10 Mounts
# Debe mostrar volúmenes montados desde ../microservices/bff/src
```

2. **Verificar que el archivo cambió en el contenedor:**
```bash
# Editar archivo en host
echo "# Test comment" >> ../microservices/bff/src/bff_service/api/routes/library.py

# Verificar en contenedor
docker exec mtcg-bff tail -3 /app/bff_service/api/routes/library.py
# Debe mostrar "# Test comment"
```

3. **Reiniciar el servicio:**
```bash
docker compose -f docker-compose.yml -f docker-compose.services.yml restart bff
```

4. **Último recurso - recrear contenedor:**
```bash
docker compose -f docker-compose.yml -f docker-compose.services.yml up -d --force-recreate bff
```

### Problema: Auto-reload no funciona en BFF

**Síntomas:** BFF no detecta cambios automáticamente.

**Verificar:**

1. **El comando incluye --reload:**
```bash
docker inspect mtcg-bff | grep -A 5 Cmd
# Debe mostrar: "serve", "--reload"
```

2. **Logs muestran WatchFiles iniciado:**
```bash
docker logs mtcg-bff | grep -i watch
# Debe mostrar: "Started reloader process [1] using WatchFiles"
```

3. **Recrear con la configuración correcta:**
```bash
cd infra
docker compose -f docker-compose.yml -f docker-compose.services.yml up -d --force-recreate bff
```

### Problema: Errores de permisos en volúmenes

**Síntomas:** Contenedor no puede leer/escribir archivos montados.

**Soluciones:**

1. **Verificar ownership en host:**
```bash
ls -la ../microservices/bff/src/
# Debe ser tu usuario, no root
```

2. **Si los archivos son root, cambiar ownership:**
```bash
sudo chown -R $USER:$USER ../microservices/bff/
```

### Problema: Contenedor sigue usando código antiguo después de rebuild

**Síntomas:** Hiciste `docker compose build` pero el contenedor no tiene los cambios.

**Causa:** Cuando usas volúmenes, el código NO viene de la imagen, viene del host.

**Solución:**

1. **Editar el código en el host** (no en el contenedor)
2. **NO hacer rebuild** - los cambios ya están disponibles
3. **Solo reiniciar el servicio:**
```bash
docker compose -f docker-compose.yml -f docker-compose.services.yml restart <service>
```

## Best Practices

### 1. Siempre editar código en el host

```bash
# ✅ Correcto
vim ../microservices/bff/src/bff_service/api/routes/library.py
docker compose restart bff  # Si es necesario

# ❌ Incorrecto
docker exec -it mtcg-bff vim /app/bff_service/api/routes/library.py
# Cambios se pierden al reiniciar el contenedor
```

### 2. Usar logs para debugging

```bash
# Ver logs en tiempo real
docker logs mtcg-bff -f

# Buscar errores
docker logs mtcg-bff 2>&1 | grep -i error

# Ver últimas líneas
docker logs mtcg-bff --tail 50
```

### 3. Restart vs Recreate

```bash
# Restart: Más rápido, mantiene volúmenes y red
docker compose restart bff

# Recreate: Necesario si cambiaste docker-compose.yml
docker compose up -d --force-recreate bff
```

### 4. Testing incremental

```bash
# Test específico mientras desarrollas
cd ../microservices/bff
source .venv/bin/activate
pytest tests/test_api/test_library.py::test_create_location -v

# O dentro del contenedor
docker exec mtcg-bff pytest tests/test_api/test_library.py -v
```

## Comandos Útiles

### Desarrollo diario

```bash
# Start
make dev

# Logs
make logs
docker logs mtcg-bff -f

# Restart service after code change
docker compose -f docker-compose.yml -f docker-compose.services.yml restart library

# Stop all
make down
```

### Debugging

```bash
# Shell en contenedor
docker exec -it mtcg-bff bash

# Verificar archivo en contenedor
docker exec mtcg-bff cat /app/bff_service/api/routes/library.py

# Verificar variables de entorno
docker exec mtcg-bff env | grep BFF

# Verificar procesos
docker exec mtcg-bff ps aux
```

### Cleanup

```bash
# Remove containers and networks
make down

# Remove volumes (data loss!)
docker compose -f docker-compose.yml -f docker-compose.services.yml down -v

# Remove images
docker compose -f docker-compose.yml -f docker-compose.services.yml down --rmi all
```

## Referencias

- **CLAUDE.md**: Información general del proyecto
- **infra/README.md**: Comandos de docker-compose
- **infra/Makefile**: Shortcuts para comandos comunes
- **Dockerfile** de cada servicio: Configuración de build (no afecta desarrollo con volúmenes)
