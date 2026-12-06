---
name: manifest-sync
description: "Sincronización de manifest.yaml, architecture.md y glossary.md post-tarea. Usar al final de cualquier tarea que haya modificado la arquitectura: nuevo servicio, nuevo contrato, nueva abstracción, cambio de comandos o package manager, término de dominio nuevo o drift entre capas. Solo se activa por triggers específicos — si nada cambió, no hacer nada."
---

# manifest-sync — Sincronización Post-Tarea

Al final de una tarea, verificar si manifest.yaml o architecture.md
quedaron desactualizados. Solo si algún trigger se activó.

## Triggers para manifest.yaml

- **Nuevo servicio/módulo** → agregar a contracts.dependencies si produce/consume
- **Nuevo contrato** → agregar a contracts.dependencies
- **Cambio en shared packages** → verificar shared_packages_dir
- **Cambio en comandos** (Makefile, package.json, docker-compose) → actualizar commands
- **Nuevo boundary** detectado → proponer agregar a boundaries
- **Servicio eliminado** → remover del manifest
- **Cambio de package manager** → actualizar dependencies
- **Cambio de tests** → actualizar cantidad

## Triggers para architecture.md

- **Nueva abstracción creada** (base class, mixin, helper compartido) → agregar al mapa
- **Código duplicado detectado y refactorizado** → agregar patrón + anti-patrón
- **Estructura de módulo cambió** → actualizar sección de estructura

## Triggers para glossary.md y decisions/

- **Nuevo término de dominio o drift entre capas** (el código dice X, la DB /
  los mails / el frontend dicen Y) → registrar el término canónico en
  `.claude/glossary.md` y OFRECER renombrar el código para coincidir (nunca
  silencioso: el renombrado es una tarea propia con sus tests). Si el término
  sirve fuera del proyecto y el equipo tiene wiki/bóveda compartida →
  proponer el espejo ahí.
- **Decisión difícil de revertir tomada durante la tarea** (one-way door) →
  proponer ADR en `.claude/decisions/` copiando el template de ahí.

## Reglas

- NUNCA actualizar silenciosamente — proponer cambio y esperar confirmación
- NUNCA actualizar en medio de una tarea — solo al final
- NUNCA inventar contratos o boundaries — preguntar
- Si NINGÚN trigger se activó → no hacer nada, no mencionar el tema
