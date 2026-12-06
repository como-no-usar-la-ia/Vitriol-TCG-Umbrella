---
name: contract-check
description: "Verificación de contratos inter-servicio. Usar cuando un cambio toca comunicación entre módulos: schemas de eventos, interfaces públicas de servicios, modelos compartidos, o payloads de eventos. Incluye tabla de backward compatibility y verificación con tests reales de consumers. NO ejecutar en cada chunk — solo cuando aplica."
---

# contract-check — Verificación de Contratos Inter-Servicio

Solo se ejecuta cuando un cambio toca comunicación entre módulos.

## Cuándo se activa

- Se modificaron archivos en `contracts.schema_dir`
- Se cambió la interfaz pública de un servicio (response schemas, endpoints, params)
- Se modificó un modelo en `shared_packages_dir` usado por múltiples servicios
- Se cambió el payload de un evento en el productor (incluso sin tocar el schema formal)

Si NINGUNO aplica → skip.

## Backward compatibility

| Cambio | Compatible | Acción |
|--------|-----------|--------|
| Campo nuevo opcional/nullable | ✅ | Continuar |
| Campo nuevo __REDACTADO_AUTH__ | ❌ | BREAKING — alertar |
| Campo eliminado | ❌ | BREAKING — alertar |
| Campo renombrado | ❌ | BREAKING — alertar |
| Tipo cambiado | ❌ | BREAKING — alertar |
| Nuevo endpoint | ✅ | Continuar |
| Endpoint eliminado | ❌ | BREAKING — alertar |
| Default cambiado | ⚠️ | Verificar consumers |

## Verificar con tests reales

No confiar solo en el análisis estático. Correr `commands.test_single`
para cada consumer afectado con el código actualizado del productor.
Si falla → contrato roto en la práctica.

## Si es BREAKING

Opciones para el usuario:
a) Actualizar todos los consumers en la misma tarea
b) Periodo de transición (mantener ambos campos temporalmente)
c) Rediseñar para ser backward compatible
