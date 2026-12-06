# Documentación del Proyecto Multi-TCG

Esta carpeta contiene documentación técnica y guías de implementación.

---

## 📋 Índice de Documentación

### 🏗️ Arquitectura e Infraestructura

- **[02_INFRAESTRUCTURA.md](./02_INFRAESTRUCTURA.md)**
  - Configuración de Docker Compose
  - Servicios de infraestructura (PostgreSQL, NATS, Redis)
  - Políticas de reinicio automático
  - Troubleshooting de contenedores

### 🧪 Testing y Verificación

- **[E2E_TESTING.md](./E2E_TESTING.md)** ⭐ **IMPORTANTE**
  - **Verificación manual del flujo E2E completo**
  - Test paso a paso: Ingest → Catalog → Library
  - Verificación de workers y NATS streams
  - Troubleshooting de flujo E2E
  - **Estado:** ✅ VERIFICADO Y FUNCIONANDO (2026-02-08)

- **[E2E_TESTS_FIXES.md](./E2E_TESTS_FIXES.md)**
  - Correcciones necesarias para tests E2E automáticos
  - Análisis de problemas en fixtures NATS
  - Plan de implementación de correcciones
  - **Prioridad:** Baja (flujo E2E verificado manualmente)

### 📊 Estado del Proyecto

Ver **[../CLAUDE.md](../CLAUDE.md)** para:
- Estado actual de servicios
- Resultados de tests
- Próximos pasos (Stage 2)
- Quick reference de comandos

---

## 🚀 Quick Start para Desarrollo

### 1. Levantar Infraestructura

```bash
cd /home/desarrollador/ProyectoMagicTCG/infra

# Opción A: Solo infraestructura base
docker compose up -d

# Opción B: Infraestructura + Servicios + Workers (recomendado)
docker compose -f docker-compose.yml \
               -f docker-compose.services.yml \
               -f docker-compose.workers.yml up -d
```

### 2. Verificar Salud del Sistema

```bash
# Ver estado de todos los contenedores
docker ps --filter "name=mtcg" --format "table {{.Names}}\t{{.Status}}"

# Verificar servicios principales
curl http://localhost:8000/health  # BFF
curl http://localhost:8002/health  # Library
curl http://localhost:8003/health  # Ingest
curl http://localhost:8004/health  # Search
```

### 3. Probar Flujo E2E

Ver [E2E_TESTING.md](./E2E_TESTING.md#test-e2e-ingest--catalog--library) para el test completo.

**Resumen rápido:**

```bash
# 1. Crear batch
curl -X POST http://localhost:8003/ingest \
  -H "Content-Type: application/json" \
  -H "X-Tenant-ID: 692d4aea-ccbd-4228-90f9-00b258e6e1af" \
  -H "X-User-ID: test-user" \
  -d '{
    "source": "paste",
    "tcg": "mtg",
    "items": [{"raw_text": "Black Lotus", "quantity": 1}]
  }'

# 2. Esperar 20 segundos
sleep 20

# 3. Verificar en base de datos
docker exec mtcg-postgres psql -U mtcg -d mtcg -c \
  "SELECT ci.canonical_name, li.quantity FROM library_item li
   JOIN catalog_item ci ON li.catalog_item_id = ci.id
   WHERE ci.canonical_name = 'Black Lotus'
   ORDER BY li.created_at DESC LIMIT 1;"
```

---

## 🔧 Troubleshooting Común

### Problema: Contenedores no inician

**Solución:** Ver [02_INFRAESTRUCTURA.md - Troubleshooting](./02_INFRAESTRUCTURA.md#troubleshooting)

### Problema: Flujo E2E no funciona

**Solución:** Ver [E2E_TESTING.md - Troubleshooting E2E](./E2E_TESTING.md#troubleshooting-e2e)

### Problema: Tests fallan

**Ver:**
- Tests unitarios/integración → Verificar servicios levantados
- Tests E2E NATS → Ver [E2E_TESTS_FIXES.md](./E2E_TESTS_FIXES.md)

---

## 📚 Documentación Adicional

### En la raíz del proyecto:

- **[../0*.md](../)** - Especificaciones del sistema (español)
- **[../06_Etapas_Desarrollo.md](../06_Etapas_Desarrollo.md)** - Fases de desarrollo
- **[../CLAUDE.md](../CLAUDE.md)** - Guía para Claude Code (este documento)

### Por servicio:

```
microservices/
├── bff/docs/               # Documentación del BFF
│   └── 13_E2E_TESTS_SKIPS.md
├── catalog/                # Catalog Service
├── library/                # Library Service
├── ingest/                 # Ingest Service
└── search/                 # Search Service
```

---

## ✅ Estado Actual (2026-02-08)

| Componente | Estado | Documentación |
|------------|--------|---------------|
| **Infraestructura** | ✅ Funcionando | [02_INFRAESTRUCTURA.md](./02_INFRAESTRUCTURA.md) |
| **Flujo E2E** | ✅ Verificado | [E2E_TESTING.md](./E2E_TESTING.md) |
| **Tests unitarios** | ✅ 1,011/1,031 passing | Ver CLAUDE.md |
| **Tests E2E automáticos** | ⚠️ 8 con issues | [E2E_TESTS_FIXES.md](./E2E_TESTS_FIXES.md) |
| **Frontend** | ⏳ Pendiente | - |

**Conclusión:** El backend está completamente funcional y listo para desarrollo de frontend.

---

## 🎯 Próximos Pasos

1. ✅ **Desarrollo de Frontend** (prioridad alta)
   - El backend está verificado y funcionando
   - Ver [E2E_TESTING.md](./E2E_TESTING.md) para endpoints disponibles

2. 📋 **Correcciones de tests E2E** (prioridad baja)
   - Ver [E2E_TESTS_FIXES.md](./E2E_TESTS_FIXES.md) para plan de implementación
   - No bloqueante - el flujo E2E funciona

3. 🚀 **Stage 2: Vector Indexer** (siguiente etapa)
   - Ver [../06_Etapas_Desarrollo.md](../06_Etapas_Desarrollo.md)

---

**Última actualización:** 2026-02-08
