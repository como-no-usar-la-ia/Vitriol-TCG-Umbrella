# Deploy Manual — Vitriol TCG

Guía para actualizar y operar el servidor sin CI/CD.

## Cómo funciona el deploy

El servidor tiene el repositorio clonado en su totalidad. Docker Compose
construye las imágenes directamente desde el código fuente usando el Makefile
en `infra/`. No se usa un container registry.

```
ProyectoMagicTCG/
├── infra/               ← acá se corre make
├── microservices/bff/
├── microservices/auth/
├── ...
└── packages/
```

---

## Levantar el stack (primera vez o tras reinicio)

```bash
cd /ruta/a/ProyectoMagicTCG/infra

make dev      # infra + servicios HTTP (desarrollo)
make e2e      # infra + servicios + workers NATS
make full     # todo: infra + servicios + workers + observabilidad
make demo     # servicios + workers + warmup del modelo de vector
```

---

## Actualizar un servicio tras cambios de código

```bash
cd /ruta/a/ProyectoMagicTCG

# 1. Traer los cambios del repositorio:
git pull                        # si es monorepo
# o por servicio:
cd microservices/auth && git pull && cd ../..

# 2. Reconstruir y reiniciar solo ese servicio (sin bajar los demás):
cd infra
docker compose \
  -f docker-compose.yml \
  -f docker-compose.services.yml \
  up -d --build auth
```

Reemplazar `auth` por el nombre del servicio: `bff`, `catalog`, `library`,
`ingest`, `search`, `ocr`, `vector`, `rules`.

---

## Reconstruir todo desde cero

```bash
cd infra
make rebuild   # reconstruye todas las imágenes y reinicia
```

---

## Comandos del día a día

```bash
make ps           # ver estado de todos los contenedores
make logs         # logs de todo (Ctrl+C para salir)
make logs-svc SVC=auth   # logs de un servicio puntual
make down         # detener todo
make restart      # down + dev
```

---

## Migraciones de base de datos

```bash
cd infra
make alembic-upgrade         # aplica migraciones pendientes en mtcg
make alembic-current         # ver versión actual
make alembic-history         # ver historial de migraciones
```

> Siempre correr migraciones **antes** de actualizar un servicio que requiera
> schema nuevo.

---

## Deshabilitar el GitLab Runner

Si no vas a usar CI/CD, detener el runner evita pipelines accidentales:

```bash
# En la VM de GitLab (192.0.2.16):
sudo systemctl stop gitlab-runner
sudo systemctl disable gitlab-runner   # no reiniciar en boot

# Para re-habilitarlo:
sudo systemctl enable gitlab-runner
sudo systemctl start gitlab-runner
```

---

## Backup de la base de datos

```bash
cd infra
make backup    # guarda un dump en ../backups/mtcg_YYYYMMDD_HHMMSS.sql
```

---

## Rollback de un servicio

Si una actualización rompe algo, volvés al commit anterior y reconstruís:

```bash
cd microservices/auth
git log --oneline -5          # ver commits recientes
git checkout <SHA_ANTERIOR>   # o git revert HEAD

cd ../../infra
docker compose \
  -f docker-compose.yml \
  -f docker-compose.services.yml \
  up -d --build auth
```
