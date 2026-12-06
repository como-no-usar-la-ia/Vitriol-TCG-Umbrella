---
name: security-check
description: "Pasada de seguridad pre-commit sobre el diff. Usar al cerrar chunks que tocan acceso a datos, SQL, ORM/mappings, rutas web, autenticación/autorización o infra. Checklist universal (SQL, secrets, rutas públicas, PII) + ítems específicos del repo. Diffs grandes: delegar primero al /security-review nativo y completar con este checklist."
---

# security-check — Pasada de Seguridad del Repo

Corre sobre el **diff** (no el código entero) antes del commit. Si el diff
supera ~500 líneas, delegar la pasada general al skill nativo `/security-review`
y usar este checklist para lo específico del repo.

## Checklist por área tocada

1. **SQL / acceso a datos** (DAOs, repositorios, queries, ORM mappings):
   concatenación de strings en queries (inyección); input de usuario en
   queries dinámicas sin bind; builders de query que interpolan valores.
2. **Secrets**: credenciales, URLs con credenciales inline, tokens, keys.
   OJO: archivos de configuración con credenciales son SOLO LECTURA — nunca
   copiar su contenido a otro archivo, test o log.
3. **Rutas web / auth** (config de rutas, filtros de seguridad, middleware):
   endpoints o URLs nuevas fuera de la autenticación/autorización; filtros
   saltados; endpoints expuestos sin permiso asociado.
4. **PII en logs**: datos personales (documento, contacto, credenciales)
   mandados a logs. No agregar trazas con datos sensibles.
5. **Deserialización / input externo**: parseo de input no confiable sin
   validación.
6. **Infra** (proxy/WAF/orquestador/webserver): usar `hardening-template.md`
   de este directorio (checklist mínimo de hardening).

## Adaptación al repo

Las 6 áreas son universales; los ARCHIVOS concretos no. Al instalar el kit,
completar con los paths reales del proyecto (p.ej. "queries en
`src/dao/*.xml`", "rutas en `config/routes.py`", "properties con credenciales:
`X.properties`") — un checklist que nombra archivos se cumple; uno genérico
se skimmea. Descubrilos con discover-project o a mano y editá esta sección.

## Salida

```
SECURITY-CHECK: ✅ limpio (áreas revisadas: ...)
SECURITY-CHECK: ⚠️ <archivo:línea> <severidad> <fix propuesto>
SECURITY-CHECK: ❌ bloqueante — no commitear hasta resolver con el usuario
```

❌ ejemplos: inyección SQL plausible, secret nuevo en código, endpoint público
sin auth. ⚠️ ejemplos: PII marginal en log, input sin validar de fuente interna.
