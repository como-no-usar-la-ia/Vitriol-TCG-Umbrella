# Ngrok Demo Setup Guide

**Last Updated:** 2026-02-14

This guide explains how to expose the MTCG application via ngrok for demos and remote testing.

## Important: Port Conflict with Pyroscope

**El puerto 4040 está ocupado por Pyroscope** (observability stack). Por eso ngrok debe usar un puerto diferente para su interfaz web.

La configuración ya está ajustada en `~/snap/ngrok/350/.config/ngrok/ngrok.yml`:

```yaml
version: "3"
agent:
    authtoken: <tu-token>
    web_addr: 127.0.0.1:4045  # Evita conflicto con Pyroscope (4040)
```

## Quick Start (Un Comando)

```bash
# Verificar si ya está corriendo
curl -s http://127.0.0.1:4045/api/tunnels 2>/dev/null | python3 -c "import sys,json; t=json.load(sys.stdin).get('tunnels',[]); print(t[0]['public_url'] if t else 'No activo')"

# Si no está activo, iniciarlo:
nohup ngrok http 8000 &>/tmp/ngrok.log &

# Esperar y obtener URL
sleep 3 && curl -s http://127.0.0.1:4045/api/tunnels | python3 -c "import sys,json; print(json.load(sys.stdin)['tunnels'][0]['public_url'])"
```

## Paso a Paso Completo

### 1. Verificar que el Backend esté corriendo

```bash
curl http://localhost:8000/health
# Debe responder: {"status":"healthy",...}
```

Si no está corriendo:
```bash
cd /home/desarrollador/ProyectoMagicTCG/infra
make full  # Inicia todo: infra + servicios + workers + observability
make health  # Verificar que todo esté OK
```

### 2. Verificar estado de ngrok

```bash
# Ver si ya hay un túnel activo
curl -s http://127.0.0.1:4045/api/tunnels | python3 -m json.tool

# Ver procesos ngrok corriendo
ps aux | grep -E "[n]grok"
```

### 3. Iniciar ngrok (si no está corriendo)

```bash
# Opción A: En background (recomendado)
nohup ngrok http 8000 &>/tmp/ngrok.log &

# Opción B: En foreground (para ver output directamente)
ngrok http 8000
```

### 4. Obtener la URL pública

```bash
# Método 1: API de ngrok
curl -s http://127.0.0.1:4045/api/tunnels | python3 -c "import sys,json; print(json.load(sys.stdin)['tunnels'][0]['public_url'])"

# Método 2: Ver JSON completo
curl -s http://127.0.0.1:4045/api/tunnels | python3 -m json.tool

# Método 3: Interfaz web (abrir en browser)
# http://127.0.0.1:4045
```

**URL actual configurada:** `https://demo.example.invalid`

### 5. Verificar CORS (solo si cambió la URL)

Si la URL de ngrok cambió, actualizar `infra/.env`:

```bash
BFF_CORS_ORIGINS=["https://termino-redactado","http://localhost","http://localhost:5173","http://localhost:8000","capacitor://localhost","ionic://localhost","https://localhost"]
```

Reiniciar BFF para aplicar:
```bash
cd infra
docker compose -f docker-compose.yml -f docker-compose.services.yml up -d bff --force-recreate
```

### 6. Probar conexión

```bash
# Desde la PC
curl https://demo.example.invalid/health

# Debe responder: {"status":"healthy",...}
```

## Test Credentials

| Email | Password |
|-------|----------|
| `demo2@example.com` | `__REDACTADO_MCP_BFF_PASSWORD__` |
| `test@example.com` | `__REDACTADO_PASSWORD__` |

## Puertos en Uso (No usar)

| Puerto | Servicio |
|--------|----------|
| 3000 | Grafana |
| 3001 | Uptime Kuma |
| 3100 | Loki |
| 3200 | Tempo |
| 4040 | **Pyroscope** ⚠️ |
| 8000 | BFF API Gateway |
| 8001 | Catalog Service |
| 8002 | Library Service |
| 8004 | Search Service |
| 8005 | OCR Service |
| 8006 | Vector Indexer |
| 8080 | cAdvisor |
| 9090 | Prometheus |
| 9093 | Alertmanager |

**ngrok usa:** Puerto 4045 para API web (configurado en ngrok.yml)

## Troubleshooting

### "ERROR: bind: address already in use"

Significa que ngrok ya está corriendo. Verificar con:
```bash
curl -s http://127.0.0.1:4045/api/tunnels
```

### API ngrok devuelve "Not Found" o código 5

El túnel aún no se ha establecido. Esperar unos segundos más:
```bash
sleep 5 && curl -s http://127.0.0.1:4045/api/tunnels
```

### ngrok no inicia y no da error

Verificar configuración:
```bash
ngrok config check
ngrok diagnose
```

### "Sin conexión a internet" en el frontend

1. Verificar que el backend responde: `curl http://localhost:8000/health`
2. Verificar que ngrok está activo: `curl http://127.0.0.1:4045/api/tunnels`
3. Verificar CORS en `infra/.env` incluye la URL de ngrok
4. Token expirado: __REDACTADO_TOKEN_EXPIRADO__ en la app

### CORS Errors en Browser Console

1. Verificar que `BFF_CORS_ORIGINS` en `infra/.env` incluye la URL exacta
2. Usar `--force-recreate` al reiniciar BFF (las variables de entorno no se actualizan con restart __REDACTADO_PASSWORDS__)
3. Verificar que la URL usa `.ngrok-free.dev` (no `.app`)

### Detener ngrok

```bash
pkill -f ngrok
# O encontrar el PID y matarlo:
ps aux | grep ngrok
kill <PID>
```

## Architecture

```
[Mobile App / Browser]
         |
         v (HTTPS via ngrok)
    [ngrok tunnel]
         |
         v (:8000)
   [BFF Gateway]
         |
         +---> [Library Service] :8002
         +---> [Catalog Service] :8001
         +---> [Search Service] :8004
         +---> [OCR Service] :8005
         +---> [PostgreSQL] :5432
         +---> [NATS] :4222
         +---> [Redis] :6380
```

## Security Notes

**IMPORTANT:** The default credentials in `infra/.env` are for development only.

For production demos:
1. Change all passwords in `infra/.env`
2. Use strong JWT secret (at least 32 characters)
3. Enable HTTPS only
4. Consider rate limiting adjustments

## Verification Checklist

- [ ] Backend running: `curl http://localhost:8000/health`
- [ ] ngrok tunnel active: `curl http://127.0.0.1:4045/api/tunnels`
- [ ] CORS configured with ngrok URL in `infra/.env`
- [ ] BFF recreated with `--force-recreate`
- [ ] Test user can login
- [ ] Collection loads without errors
- [ ] Deck creation works
- [ ] Location creation works
- [ ] OCR scan works

## Script Helper (Opcional)

Crear un script en `infra/ngrok.sh`:

```bash
#!/bin/bash
# Gestión de ngrok para MTCG

NGROK_API="http://127.0.0.1:4045"

status() {
    echo "=== ngrok Status ==="
    curl -s "$NGROK_API/api/tunnels" 2>/dev/null | python3 -c "
import sys,json
try:
    data = json.load(sys.stdin)
    tunnels = data.get('tunnels', [])
    if tunnels:
        for t in tunnels:
            print(f\"Tunnel: {t['name']}\")
            print(f\"URL: {t['public_url']}\")
            print(f\"Target: {t['config']['addr']}\")
    else:
        print('No tunnels active')
except:
    print('ngrok not responding')
"
}

start() {
    if curl -s "$NGROK_API/api/tunnels" >/dev/null 2>&1; then
        echo "ngrok already running"
        status
        return
    fi
    echo "Starting ngrok..."
    nohup ngrok http 8000 &>/tmp/ngrok.log &
    sleep 3
    status
}

stop() {
    echo "Stopping ngrok..."
    pkill -f ngrok
}

case "$1" in
    start)   start ;;
    stop)    stop ;;
    status)  status ;;
    restart) stop; sleep 1; start ;;
    *)       echo "Usage: $0 {start|stop|status|restart}" ;;
esac
```

Uso:
```bash
./ngrok.sh status   # Ver estado
./ngrok.sh start    # Iniciar
./ngrok.sh stop     # Detener
./ngrok.sh restart  # Reiniciar
```
