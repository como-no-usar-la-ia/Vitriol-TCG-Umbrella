---
name: pre-validate
description: "Gate rápido post-chunk de código. Usar SIEMPRE después de escribir o modificar código: corre typecheck, lint, verifica boundaries arquitectónicas, y detecta código nuevo sin tests. Warnings se tratan como errores. También cuando el agente necesita verificar que un cambio no introdujo violaciones antes de correr tests."
---

# pre-validate — Gate Rápido Post-Chunk

Después de cada chunk de código, verificar en menos de 10 segundos.
**Warnings = errores** (ver Reglas Críticas).

## Pasos

1. **Typecheck** — Si `commands.typecheck` existe, ejecutar. Warnings = errores.
2. **Lint** — Si `commands.lint` existe, ejecutar. Warnings = errores.
3. **Boundaries** — Si `boundaries.forbidden_imports` existe, grep archivos modificados.
   Heurístico (puede dar falsos positivos en comments/strings).
4. **Cobertura** — ¿El chunk creó funciones/clases/endpoints nuevos?
   Buscar si existen tests que los referencien (por convención de nombres).
   Si no hay tests → ⚠️ warning, proponer escribirlos.
4b. **Seam check** — ¿Por qué punto de entrada corren los tests del módulo
   tocado? Marcar ⚠️ los tests que referencian el INTERIOR de la
   implementación (clases de implementación concretas — *Imp/*Impl —,
   métodos/atributos privados o de paquete, DAOs/repositorios directos desde
   tests de servicio): "acoplado a implementación — un refactor interno
   romperá este test". El seam correcto es la interfaz pública del módulo.
5. **Mock policy** — Si `testing.mock_policy` es `restrict` o `prohibit` en el
   manifest, verificar que los tests nuevos o modificados no mockeen componentes
   prohibidos (`testing.mock_forbidden`). Si un test mockea DB, event bus, o
   servicios internos del proyecto → ⚠️ proponer reescribirlo como integration
   test. Regla: si estás mockeando algo que vos escribiste, debería ser un test
   de integración.
6. **Checks del trinquete (checks.yaml)** — Si `.claude/checks.yaml` tiene
   entradas, grep de los archivos modificados contra cada patrón `forbidden`
   dentro de su scope (y presencia de los `required`). Cada check existe
   porque un error verificado ya ocurrió — saltárselo es repetir ese error.

## Resultado

```
PRE-VALIDATE: ✅ (typecheck ok, lint ok, boundaries ok, cobertura ok)
```
```
PRE-VALIDATE: ❌ — Type error en service.py:42. Corrigiendo...
```
```
PRE-VALIDATE: ⚠️ — Función nueva resolve_card() sin tests detectados.
```
