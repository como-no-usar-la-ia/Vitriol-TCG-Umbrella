---
name: integration-gate
description: "Sampling completo post-feature. Usar SIEMPRE al terminar todos los chunks de una tarea, antes de commitear. Corre la suite completa de tests con intensidad proporcional al impacto (BAJO/MEDIO/ALTO). Incluye health checks con poll+retry para impacto ALTO. Obligatorio — no se puede saltar porque los tests individuales ya pasaron."
---

# integration-gate — Sampling Completo Post-Feature

Después de completar TODOS los chunks, validación completa. Obligatorio.

## Según nivel de impacto

**BAJO** (un módulo):
- `commands.test_all`

**MEDIO** (múltiples módulos o shared packages):
- `commands.test_all`
- `commands.integration` (si existe)

**ALTO** (contratos, cambios arquitectónicos):
- `commands.test_all`
- `commands.integration` (si existe)
- Health checks (si `commands.start` y `commands.health_urls` existen)

## Health checks (solo ALTO)

Poll con retry, NO sleep fijo:
- Intentar cada 5 segundos
- Timeout total: 120 segundos
- Si responde 200 → healthy
- Si timeout → unhealthy, verificar logs

## Si falla

- Test failure → intentar corregir (máximo 2 intentos)
- Health check failure → verificar logs del servicio
- No se resuelve → escalar al usuario con diagnóstico
