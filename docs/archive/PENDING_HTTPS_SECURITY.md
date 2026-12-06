# Pending: HTTPS & Security Hardening

**Status:** Pendiente | **Priority:** Media (no bloqueante para demos) | **Created:** 2026-02-18 | **Updated:** 2026-02-27

> **Nota:** Para demos remotas se usa ngrok que maneja HTTPS automáticamente. Este documento describe el hardening necesario para producción real.

## Auditoría Realizada

### Estado Actual de Protocolos

| Capa | Protocolo | Notas |
|------|-----------|-------|
| Cliente → Frontend (dev) | HTTP | `localhost:5173` |
| Cliente → Frontend (ngrok) | HTTPS | Terminado por ngrok |
| Frontend → BFF (dev) | HTTP | Via Vite proxy |
| Frontend → BFF (ngrok) | HTTPS | Terminado por ngrok |
| BFF → Microservicios | HTTP | Docker network interno |
| Catalog → Scryfall API | HTTPS | API externa |

### BFF Service URLs (todas HTTP)

```yaml
# docker-compose.services.yml
BFF_CATALOG_SERVICE_URL: http://catalog:8001
BFF_LIBRARY_SERVICE_URL: http://library:8002
BFF_INGEST_SERVICE_URL: http://ingest:8003
BFF_SEARCH_SERVICE_URL: http://search:8004
BFF_OCR_SERVICE_URL: http://ocr:8005
BFF_VECTOR_SERVICE_URL: http://vector:8006
```

### CORS Origins (hardcoded HTTP)

```python
# microservices/bff/src/bff_service/config.py:59
["http://localhost:3000", "http://localhost:8080", "http://localhost:8000", "ws://localhost:8000", "http://localhost"]
```

### Frontend API URLs

```typescript
// Desarrollo: vite.config.ts
proxy: {
  '/api': { target: 'http://localhost:8000', changeOrigin: true }
}

// Producción: frontend/.env.production
PUBLIC_API_URL=https://demo.example.invalid/api/v1
```

---

## Problemas Identificados

### 1. Sin HTTPS Nativo

**Problema:** El stack no tiene configuración para HTTPS propio. Depende completamente de:
- ngrok para demos remotas
- Necesitaría reverse proxy para producción real

**Impacto:** No apto para producción sin infraestructura externa que maneje TLS.

### 2. CORS Hardcoded a HTTP

**Problema:** Los orígenes CORS no incluyen versiones HTTPS.

**Ubicación:** `microservices/bff/src/bff_service/config.py:59`

**Impacto:** Si se accede via HTTPS, las requests CORS pueden fallar.

### 3. Comunicación Interna sin mTLS

**Problema:** Los microservicios se comunican por HTTP plano dentro de Docker.

**Impacto:** Aceptable para redes privadas, pero no cumple con requisitos de seguridad enterprise (zero-trust).

---

## Soluciones Propuestas

### Fase 1: Reverse Proxy con TLS (Prioridad Alta para Producción)

Implementar nginx/traefik como entrypoint con:
- Certificados Let's Encrypt (automáticos)
- Redirección HTTP → HTTPS
- HSTS headers

```yaml
# Ejemplo con Traefik
labels:
  - "traefik.http.routers.bff.rule=Host(`api.mtcg.example.com`)"
  - "traefik.http.routers.bff.tls.certresolver=letsencrypt"
  - "traefik.http.middlewares.redirect-to-https.redirectscheme.scheme=https"
```

### Fase 2: CORS Dinámico

Modificar `config.py` para:
- Leer orígenes desde variable de entorno
- Incluir versiones HTTPS automáticamente
- Validar contra lista blanca

```python
# Propuesta
def _parse_cors_origins() -> list[str]:
    origins = os.environ.get("BFF_CORS_ORIGINS", "")
    if not origins:
        return _default_dev_origins()

    parsed = json.loads(origins) if origins.startswith("[") else origins.split(",")

    # Agregar versiones HTTPS para desarrollo
    if os.environ.get("ENVIRONMENT") == "development":
        https_origins = [o.replace("http://", "https://") for o in parsed if o.startswith("http://")]
        parsed.extend(https_origins)

    return parsed
```

### Fase 3: mTLS para Comunicación Interna (Enterprise)

Para entornos de alta seguridad:
- Service mesh (Istio/Linkerd)
- Certificados mutuos entre servicios
- Cifrado end-to-end

---

## Archivos Afectados

| Archivo | Cambio __REDACTADO_AUTH__ |
|---------|-----------------|
| `infra/docker-compose.yml` | Agregar Traefik/nginx reverse proxy |
| `infra/docker-compose.services.yml` | Variables de entorno para URLs HTTPS |
| `microservices/bff/src/bff_service/config.py` | CORS dinámico |
| `frontend/.env.production` | URL HTTPS del API |
| `frontend/vite.config.ts` | Proxy HTTPS para desarrollo |

---

## Dependencias

- [ ] Dominio propio para producción
- [ ] Certificados SSL (Let's Encrypt o comprados)
- [ ] Decisión: Traefik vs Nginx vs Cloudflare Tunnel

---

## Referencias

- [Traefik Docs - HTTPS](https://doc.traefik.io/traefik/https/overview/)
- [OWASP - Transport Layer Security](https://cheatsheetseries.owasp.org/cheatsheets/Transport_Layer_Security_Cheat_Sheet.html)
- [Let's Encrypt](https://letsencrypt.org/)
