# CI/CD Setup — Vitriol TCG

Guía de configuración completa del pipeline GitLab CI/CD.

## Índice

1. [Habilitar Container Registry en GitLab](#1-habilitar-container-registry)
2. [Instalar y registrar el GitLab Runner](#2-gitlab-runner)
3. [Configurar SSH para deploy](#3-ssh-para-deploy)
4. [Setup del servidor de deploy (VM2)](#4-setup-vm2)
5. [Crear proyectos en GitLab](#5-proyectos-gitlab)
6. [Configurar variables CI/CD](#6-variables-cicd)
7. [Primer deploy](#7-primer-deploy)
8. [Flujo de trabajo diario](#8-flujo-de-trabajo)

---

## 1. Habilitar Container Registry

En la VM de GitLab (`192.0.2.16`), editar `/etc/gitlab/gitlab.rb`:

```ruby
# Agregar/descomentar esta línea:
registry_external_url 'http://192.0.2.16:5005'
```

Luego aplicar la configuración:

```bash
sudo gitlab-ctl reconfigure
sudo gitlab-ctl restart
```

Verificar que el registry está activo:

```bash
sudo gitlab-ctl status | grep registry
# Debe mostrar: run: registry: ...
```

Desde cualquier máquina de la red:

```bash
docker login 192.0.2.16:5005
# Usuario y password: credenciales de GitLab
```

---

## 2. GitLab Runner

El runner va en la **misma VM que GitLab** y usa el executor Docker con DinD (Docker-in-Docker).

### Instalar Docker (si no está instalado)

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker gitlab-runner
```

### Instalar gitlab-runner

```bash
curl -L "https://packages.gitlab.com/install/repositories/runner/gitlab-runner/script.deb.sh" | sudo bash
sudo apt-get install -y gitlab-runner
```

### Registrar el runner

En GitLab → tu grupo (ej: `vitriol-tcg`) → Settings → CI/CD → Runners → "New group runner":

```bash
sudo gitlab-runner register \
  --url "http://192.0.2.16" \
  --registration-token "TOKEN_DEL_GRUPO" \
  --executor "docker" \
  --docker-image "docker:24" \
  --docker-privileged \
  --docker-volumes "/certs/client" \
  --docker-network-mode "bridge" \
  --description "vitriol-tcg-runner" \
  --tag-list "" \
  --run-untagged true \
  --locked false
```

> `--docker-privileged` es necesario para Docker-in-Docker (DinD).

Verificar:

```bash
sudo gitlab-runner status
sudo gitlab-runner list
```

---

## 3. SSH para Deploy

### Generar el par de claves en tu máquina local

```bash
ssh-keygen -t ed25519 -C "gitlab-ci-deploy" -f ~/.ssh/gitlab_deploy_key -N ""
```

### Agregar la clave pública a VM2

```bash
# VM2 es el servidor de deploy (distinto al de GitLab)
ssh-copy-id -i ~/.ssh/gitlab_deploy_key.pub TU_USUARIO@IP_VM2
# O manualmente:
cat ~/.ssh/gitlab_deploy_key.pub | ssh TU_USUARIO@IP_VM2 "cat >> ~/.ssh/authorized_keys"
```

### Guardar la clave privada como variable CI

En GitLab → Grupo `vitriol-tcg` → Settings → CI/CD → Variables:

| Variable        | Valor                                    | Tipo | Masked | Protected |
|-----------------|------------------------------------------|------|--------|-----------|
| `DEPLOY_SSH_KEY` | Contenido de `~/.ssh/gitlab_deploy_key` | File | ✓      | ✓         |
| `DEPLOY_HOST`   | IP de VM2 (ej: `192.0.2.17`)         | Var  |        | ✓         |
| `DEPLOY_USER`   | Usuario SSH en VM2 (ej: `ips`)          | Var  |        | ✓         |
| `REGISTRY`      | `192.0.2.16:5005`                    | Var  |        |           |

---

## 4. Setup VM2 (servidor de deploy)

Conectarse a VM2 y preparar la estructura:

### Instalar Docker

```bash
curl -fsSL https://get.docker.com | sh
sudo usermod -aG docker $USER
newgrp docker
```

### Crear estructura de directorios

```bash
sudo mkdir -p /srv/vitriol
sudo chown $USER:$USER /srv/vitriol
```

### Crear archivos de entorno

**`/srv/vitriol/.env.prod`** — producción:

```bash
cat > /srv/vitriol/.env.prod << 'EOF'
# ── Registry ──────────────────────────────────────────
REGISTRY=192.0.2.16:5005

# ── Imágenes (se actualizan automáticamente en cada deploy) ──
BFF_IMAGE=192.0.2.16:5005/vitriol-tcg/bff:latest
AUTH_IMAGE=192.0.2.16:5005/vitriol-tcg/auth:latest
CATALOG_IMAGE=192.0.2.16:5005/vitriol-tcg/catalog:latest
LIBRARY_IMAGE=192.0.2.16:5005/vitriol-tcg/library:latest
INGEST_IMAGE=192.0.2.16:5005/vitriol-tcg/ingest:latest
SEARCH_IMAGE=192.0.2.16:5005/vitriol-tcg/search:latest
OCR_IMAGE=192.0.2.16:5005/vitriol-tcg/ocr:latest
VECTOR_IMAGE=192.0.2.16:5005/vitriol-tcg/vector:latest
RULES_IMAGE=192.0.2.16:5005/vitriol-tcg/rules:latest

# ── Puertos host (producción: puertos estándar) ────────
BFF_PORT=8000
AUTH_PORT=8008
CATALOG_PORT=8001
LIBRARY_PORT=8002
INGEST_PORT=8003
SEARCH_PORT=8004
OCR_PORT=8005
VECTOR_PORT=8006
RULES_PORT=8007

# ── Base de datos ──────────────────────────────────────
POSTGRES_USER=mtcg
POSTGRES_PASSWORD=__REDACTADO_POSTGRES_PASSWORD__
POSTGRES_DB=mtcg

# ── NATS ───────────────────────────────────────────────
NATS_USER=mtcg
NATS_PASSWORD=__REDACTADO_POSTGRES_PASSWORD__

# ── Redis ──────────────────────────────────────────────
REDIS_PASSWORD=__REDACTADO_POSTGRES_PASSWORD__

# ── App ────────────────────────────────────────────────
BFF_JWT_SECRET_KEY=__REDACTADO_BFF_JWT_SECRET_KEY__
AUTH_JWT_SECRET_KEY=__REDACTADO_BFF_JWT_SECRET_KEY__
ENVIRONMENT=production
INTERNAL_API_SECRET=__REDACTADO_POSTGRES_PASSWORD__
EOF
```

**`/srv/vitriol/.env.dev`** — desarrollo (misma VM, puertos +10000):

```bash
cat > /srv/vitriol/.env.dev << 'EOF'
REGISTRY=192.0.2.16:5005

BFF_IMAGE=192.0.2.16:5005/vitriol-tcg/bff:latest
AUTH_IMAGE=192.0.2.16:5005/vitriol-tcg/auth:latest
CATALOG_IMAGE=192.0.2.16:5005/vitriol-tcg/catalog:latest
LIBRARY_IMAGE=192.0.2.16:5005/vitriol-tcg/library:latest
INGEST_IMAGE=192.0.2.16:5005/vitriol-tcg/ingest:latest
SEARCH_IMAGE=192.0.2.16:5005/vitriol-tcg/search:latest
OCR_IMAGE=192.0.2.16:5005/vitriol-tcg/ocr:latest
VECTOR_IMAGE=192.0.2.16:5005/vitriol-tcg/vector:latest
RULES_IMAGE=192.0.2.16:5005/vitriol-tcg/rules:latest

# Puertos host dev: +10000
BFF_PORT=18000
AUTH_PORT=18008
CATALOG_PORT=18001
LIBRARY_PORT=18002
INGEST_PORT=18003
SEARCH_PORT=18004
OCR_PORT=18005
VECTOR_PORT=18006
RULES_PORT=18007

POSTGRES_USER=mtcg
POSTGRES_PASSWORD=__REDACTADO_CLAVE_EN_DATABASE_URL__
POSTGRES_DB=mtcg
NATS_USER=mtcg
NATS_PASSWORD=__REDACTADO_NATS_PASSWORD__
REDIS_PASSWORD=__REDACTADO_REDIS_PASSWORD__
BFF_JWT_SECRET_KEY=__REDACTADO_BFF_JWT_SECRET_KEY__
AUTH_JWT_SECRET_KEY=__REDACTADO_BFF_JWT_SECRET_KEY__
ENVIRONMENT=development
INTERNAL_API_SECRET=
EOF
```

### Login en el registry desde VM2

```bash
docker login 192.0.2.16:5005
# Usar usuario/password de GitLab
```

Para login no-interactivo en los scripts de deploy, el runner pasa las credenciales via `CI_REGISTRY_USER` / `CI_REGISTRY_PASSWORD`.

### Levantar infra base (primera vez)

```bash
cd /srv/vitriol

# Copiar los compose files de infra (o clonar el repo):
# Los archivos docker-compose.yml y docker-compose.deploy.yml
# llegan aquí via el job sync:deploy-files del pipeline de infra.

# Levantar postgres, nats, redis para prod:
COMPOSE_PROJECT_NAME=mtcg-prod \
  docker compose --env-file .env.prod -f docker-compose.yml up -d

# Levantar infra para dev:
COMPOSE_PROJECT_NAME=mtcg-dev \
  docker compose --env-file .env.dev -f docker-compose.yml up -d
```

---

## 5. Proyectos GitLab

Crear los siguientes proyectos en el grupo `vitriol-tcg` (o el nombre que uses):

| Proyecto          | Tipo         |
|-------------------|--------------|
| `ci-templates`    | Templates    |
| `auth`            | Microservicio |
| `bff`             | Microservicio |
| `catalog`         | Microservicio |
| `ingest`          | Microservicio |
| `library`         | Microservicio |
| `search`          | Microservicio |
| `ocr`             | Microservicio |
| `vector`          | Microservicio |
| `rules`           | Microservicio |
| `mtcg-common`     | Package      |
| `events`          | Package      |
| `mtcg-nats-common`| Package      |
| `mtcg-common-tests`| Package     |
| `infra`           | Infra        |

> **Importante:** El grupo debe ser exactamente el mismo para que el `$CI_PROJECT_NAMESPACE` funcione en los `include:`.

### Habilitar el Container Registry por proyecto

En cada proyecto: Settings → General → Visibility → Container Registry → Enable.

### Push del código

```bash
# Ejemplo para bff:
cd /home/desarrollador/ProyectoMagicTCG/microservices/bff
git remote add origin http://192.0.2.16/vitriol-tcg/bff.git
git push -u origin master

# Repetir para cada servicio/package/infra/ci-templates
```

---

## 6. Variables CI/CD

### Variables de grupo (una sola vez, aplican a todos los repos)

GitLab → Grupo `vitriol-tcg` → Settings → CI/CD → Variables:

| Variable          | Descripción                              | Tipo | Masked | Protected |
|-------------------|------------------------------------------|------|--------|-----------|
| `DEPLOY_SSH_KEY`  | Clave privada SSH (ver paso 3)           | File | ✓      | ✓         |
| `DEPLOY_HOST`     | IP de VM2                                | Var  |        | ✓         |
| `DEPLOY_USER`     | Usuario SSH en VM2                       | Var  |        | ✓         |
| `REGISTRY`        | `192.0.2.16:5005`                     | Var  |        |           |

### Habilitar triggers entre proyectos (packages → microservicios)

Para que el job `trigger-downstream` del template `package.yml` funcione, cada microservicio necesita tener habilitado "Pipeline triggers" y el CI_JOB_TOKEN del package debe tener permisos.

En GitLab → Grupo → Settings → CI/CD → "Token Access" → Allow access from sibling projects.

---

## 7. Primer Deploy

### Orden recomendado

1. Push `ci-templates` primero (los otros repos lo incluyen)
2. Push `mtcg-common`, `events`, `mtcg-nats-common`, `mtcg-common-tests`
3. Push `infra` (sincroniza archivos al servidor)
4. Push cada microservicio

### Verificar que el pipeline corre

En cada proyecto: CI/CD → Pipelines → ver el pipeline corriendo.

El pipeline tiene 3 etapas:
```
test ──► build ──► deploy:dev   (en branches != master)
                ──► deploy:prod  (solo en master)
```

### Ver logs del deploy

```bash
# En VM2, verificar que los contenedores están corriendo:
COMPOSE_PROJECT_NAME=mtcg-prod docker compose ps
COMPOSE_PROJECT_NAME=mtcg-dev  docker compose ps

# Logs de un servicio específico:
docker logs mtcg-prod-bff-1 --tail=50
docker logs mtcg-dev-bff-1  --tail=50
```

---

## 8. Flujo de Trabajo

### Desarrollo normal

```
feature/X → push → CI corre test+build+deploy:dev → verificar en dev (puertos 18000-18008)
feature/X → merge request → review
master    → merge → CI corre test+build+deploy:prod → prod (puertos 8000-8008)
```

### Rollback manual

Si un deploy rompe algo, el pipeline intenta rollback automático. Si necesitás rollback manual:

```bash
# En VM2:
cd /srv/vitriol

# Ver imágenes disponibles:
docker images | grep vitriol-tcg/bff

# Editar .env.prod para apuntar a la imagen anterior:
# BFF_IMAGE=192.0.2.16:5005/vitriol-tcg/bff:SHA_ANTERIOR

COMPOSE_PROJECT_NAME=mtcg-prod \
  docker compose --env-file .env.prod \
  -f docker-compose.yml -f docker-compose.deploy.yml \
  up -d --no-deps --no-build bff
```

### Migraciones de base de datos

Las migraciones se corren manualmente desde el pipeline de `infra`:

1. Push a `infra` repo → pipeline corre
2. Stage `migrate:prod` aparece como **manual** (botón play en GitLab)
3. Click en play → ejecuta `alembic upgrade head` en la DB de prod

> **Siempre correr migraciones antes de deployar un servicio que requiera schema nuevo.**

---

## Notas

### Bug en search/Dockerfile HEALTHCHECK

El Dockerfile de `search` tiene el HEALTHCHECK apuntando al puerto 8005 (OCR) en vez de 8004. No afecta el funcionamiento real (es solo el healthcheck interno de Docker), pero se puede corregir en el Dockerfile:

```dockerfile
# Cambiar 8005 por 8004 en search/Dockerfile:
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8004/health')"
```

### WORKAROUND: DEPLOY_SSH_KEY como base64 (Variable, no File)

**Problema:** GitLab no permite variables tipo `File` con masked=true (falla por whitespace).
Al pegar una clave SSH privada en la UI, los saltos de línea se corrompen y `ssh-add` falla
con `error in libcrypto`.

**Solución aplicada (parche temporal):**
- La variable `DEPLOY_SSH_KEY` se almacena como tipo **Variable** (no File)
- El valor es la clave privada codificada en **base64** (una sola línea, sin newlines)
- Los templates decodifican antes de usar: `echo "${DEPLOY_SSH_KEY}" | base64 -d > /tmp/deploy_key`

**Para generar el valor a subir a GitLab:**
```bash
base64 -w 0 ~/.ssh/gitlab_deploy_key
```

**Deuda técnica — qué corregir en el futuro:**
1. Configurar TLS en el GitLab Registry (`registry_external_url 'https://...'`) — ver `docs/PENDING_HTTPS_SECURITY.md`
2. Con HTTPS, se puede usar un credential helper de Docker y no depender de variables CI para el registry login
3. La solución limpia para SSH keys en CI es usar un **GitLab Deploy Key** (Settings → Repository → Deploy Keys)
   en lugar de una clave personal en variables de grupo — más granular y sin problemas de formato
4. Alternativamente: configurar un **secret manager** (Vault, AWS SSM) y que el runner lo consulte

### Cache de capas Docker

El template usa `--cache-from ${IMAGE_LATEST}` para reutilizar capas entre builds. La primera vez tarda más; las siguientes son más rápidas.

### Vector service en CI

El servicio `vector` instala PyTorch (~2GB) y sentence-transformers. El primer build tarda varios minutos. La caché de capas Docker reduce esto considerablemente en builds posteriores.
