# Checklist antes de produccion

## CRITICO: bloquea despliegue seguro

- [ ] Rotar claves Google historicas que sigan activas; no reutilizar secretos locales.
- [ ] Completar variables obligatorias de Coolify y confirmar imagen/tag SHA completo en GHCR.
- [ ] Confirmar red coolify y volumen administrado pg_data en Persistent Storage; conservar el mismo recurso y montaje, sin puertos publicados internos.
- [ ] Verificar DNS app/api/deploy, certificados y Full strict; no desafios para Android.
- [ ] Revisar firewall/SSH/panel de Coolify y backups de datos existentes.

## ALTO: antes de entregar a empleados

- [ ] Restaurar backup en entorno aislado y copiarlo cifrado fuera de la VPS; fijar RPO/RTO.
- [ ] Configurar firma Android del propietario; APK release/AAB firmado y prueba en telefono real.
- [ ] Probar login, roles, cambio de clave, 401/403 y cuenta desactivada.
- [ ] Probar pedido/reserva/parciales/vencimiento/cancelacion, retazos y ubicaciones.
- [ ] Probar ruta propia/ajena, WSS autenticado y restricciones de topics, GPS/POD y permisos Android.
- [ ] Verificar memoria/RSS, OOMKilled, reinicios, conexiones DB y disco en la KVM 2 real.
- [ ] Registrar versiones, tag previo, backup y ensayo de rollback sin deshacer migraciones implicitamente.

## MEDIO / BAJO

- [ ] Alertas externas de disponibilidad y retencion de logs/imagenes/backups.
- [ ] Evaluar cierre activo de sockets de sesiones revocadas y duracion maxima.
- [ ] Evaluar roles DB mas finos y CSP de web tras pruebas de compatibilidad.
- [ ] Dependabot/escaneo de imagenes y procedimiento de parches.
- [ ] Confirmar swap 2 GiB y politicas de mantenimiento del host.

Los puntos de VPS/Coolify/Cloudflare y firma no se marcaron completados porque no se autorizaron ni ejecutaron externamente. Ver [informe tecnico](PRODUCTION_REPORT.md) para las verificaciones locales reales.
