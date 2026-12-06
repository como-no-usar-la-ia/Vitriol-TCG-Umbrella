---
name: test-sample
description: "Testing dirigido post-chunk. Usar SIEMPRE después de pre-validate para correr los tests mínimos relevantes al cambio. Importante: el resultado NO es binario — tiene 3 estados (pass, fail, vacío). 0 tests ejecutados NUNCA es éxito. También incluye check de relevancia y opción TDD cuando no hay cobertura."
---

# test-sample — Testing Dirigido Post-Chunk

Correr tests mínimos necesarios para validar un chunk. No la suite completa.

## Qué testear

- **Cambio en un módulo** → `commands.test_single` de ese módulo.
- **Cambio en shared packages** → tests de CADA módulo dependiente.
- **Cambio en schemas de contratos** → tests del productor + todos los consumers.

## Los 3 estados (NO es binario)

**✅ PASS** — Tests relevantes pasan. Continuar.

**❌ FAIL** — Tests fallan. Leer error, corregir, reintentar.
Máximo 3 intentos. Si sigue fallando → escalar al usuario.

**⚠️ VACÍO** — 0 tests ejecutados o ningún test toca el código nuevo.
**NUNCA reportar 0 tests como ✅.** Es el estado más peligroso.
Proponer escribir tests antes de continuar.

## Check de relevancia

Después de que pasan, verificar: ¿algún test ejecutado referencia el
código que se creó/modificó? Si no → ⚠️ RELEVANCIA BAJA. Los tests
validan que no se rompió lo viejo, pero el código nuevo no tiene sampling.

## Ancho vs chico

Cuando la relevancia dé BAJA o el chunk entre en TDD: preferir UN test de
**slice vertical** (ejercita ≥2 capas: servicio → repositorio → wiring de
persistencia correspondiente) por sobre N tests unitarios aislados.
Regla práctica: el test nuevo debe tocar ≥2 capas o justificar por qué no.
Es fácil tipear tests chiquitos; lo que protege los refactors es poner
trozos grandes de la app bajo prueba de una vez.

## Check anti-tautológico (post-PASS)

Inspeccionar los tests que referencian el código nuevo. Señales de test
que no verifica nada:
1. El valor esperado se hardcodeó a partir de la propia implementación del
   diff (assert de lo que el código acaba de escribir, no de la spec).
2. El test replica la estructura de la implementación (mismos pasos, sin
   comportamiento observable propio).
3. Cero aserciones de comportamiento (solo "no explota" o constantes).

Test tautológico = ⚠️ VACÍO disfrazado de PASS. Reescribirlo contra el
comportamiento esperado de la spec.

## Opción TDD

Si no hay cobertura:
1. Escribir tests que definan el comportamiento esperado
2. Verificar que FALLAN sin el código nuevo
3. Escribir el código
4. Verificar que PASAN
