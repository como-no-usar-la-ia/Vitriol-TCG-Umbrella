---
description: Estado git de los repos del umbrella (read-only puro)
---

Leé el registry del swarm (`.claude/swarm/registry.yaml`) y extraé la lista de
repos (`path`). Corré el workflow `swarm-status` con `args: {repos: [...]}`.

Presentá el resultado como tabla ordenada por anomalías primero:

`repo | branch | dirty | ahead | último commit | anomalía`

Cerrá con una sección accionable: repos con commits sin push (adelantar el
count), branches huérfanas (upstream borrado), repos sin remote, y archivos
tracked sin commitear. No propongas arreglos: esto es monitoreo.
