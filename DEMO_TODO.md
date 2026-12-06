# Demo TODO List

Cosas para mejorar antes de la próxima demo.

## UX/UI

- [x] **Mejorar feedback de error en registro** ✅ (2026-02-22)
  - **Causa raíz 1:** La app usaba ngrok (`.env.production`) — cuando ngrok estaba offline, `response.json()` fallaba al parsear HTML de error, cayendo al fallback genérico "Error al registrarse"
  - **Causa raíz 2:** El parseo de errores 422 Pydantic en `client.ts` no manejaba el formato array `{detail: [{msg: "..."}]}`
  - **Fix `client.ts`:** `parseError()` ahora detecta arrays Pydantic y extrae el `msg`, limpiando el prefijo "Value error, "
  - **Fix `register/+page.svelte`:** Lista de requisitos en tiempo real (✓/✗ longitud, mayúscula, minúscula, dígito + hint sobre secuencias comunes)
  - **Fix `register/+page.svelte`:** Error de API inline persistente (no desaparece) con traducción al español de los mensajes del backend
  - El backend NO requiere caracteres especiales — rechaza contraseñas comunes y con secuencias (123, abc, __REDACTADO_PASSWORDS__) por verificación de entropía y patrones

## Backend

- [x] **Mejorar parsing de collector number en OCR** ✅ (2026-02-22)
  - El OCR confundía caracteres en números impresos pequeños
  - **Solución implementada:** Validación cruzada del nombre detectado vs carta encontrada
  - Si hay mismatch, busca la carta correcta por nombre dentro del set
  - Ver [`docs/OCR_COLLECTOR_NUMBER_FIX.md`](./docs/OCR_COLLECTOR_NUMBER_FIX.md) para detalles

## Frontend

- [ ] ...
