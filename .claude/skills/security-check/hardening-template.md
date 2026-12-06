# Hardening mínimo para tareas de infra

"El nivel básico de lo que necesito" al tocar proxy / WAF / orquestador /
webserver / balanceador. Completar ANTES de aplicar el cambio; si un ítem no
aplica, tacharlo con motivo.

- [ ] Rate limiting en endpoints públicos
- [ ] Saneo/validación de params (duplicados, encoding, tamaño)
- [ ] Secrets fuera del código (env vars / secret manager del entorno)
- [ ] Endpoints nuevos: autenticación + exposición mínima (¿hace falta público?)
- [ ] Logs sin PII
- [ ] Rollback documentado antes de aplicar
