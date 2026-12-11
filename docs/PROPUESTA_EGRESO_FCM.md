# Egreso Firebase en produccion

Actualizacion 11-12-2026: el usuario autorizo mantener el egreso para push,
limitado a Firebase. La configuracion vigente utiliza `fcm-egress-proxy` con
CONNECT TLS exclusivamente a `oauth2.googleapis.com:443` y
`fcm.googleapis.com:443`. Notificaciones permanece en la red privada interna,
sin puertos nuevos. La politica de host en `DOCKER-USER` bloquea su salida
directa y permite solo PostgreSQL, Usuarios y el proxy. PostgreSQL no tiene
puertos publicos. La salida previa de Logistica se conserva por separado.

Ver `REVISION_FLUJOS_Y_PUSH.md` para las comprobaciones. El texto siguiente
conserva el historial de la propuesta inicial; no describe la configuracion vigente.

---

# Propuesta pendiente de autorizacion: egreso de produccion

Objetivo: que notificaciones-service contacte OAuth/FCM y logistica-service contacte
las APIs de rutas. La red private actual mantiene internal: true.

Cambio propuesto, todavia NO aplicado:

```yaml
services:
  notificaciones-service:
    networks: [private, egress]
  logistica-service:
    networks: [private, egress]
networks:
  egress:
    driver: bridge
    internal: false
```

No se agregan puertos publicados ni se unen estos servicios a la red de Traefik.
La red bridge habilita conexiones salientes a Internet; por si sola no limita
los dominios ni los puertos de destino. Las aplicaciones usan HTTPS para estas APIs.
PostgreSQL y los demas servicios conservan su aislamiento actual.

La revision automatica rechazo aplicar este cambio sin autorizacion explicita.
No se realizo ningun despliegue ni cambio de red en la VPS.

## Autorizacion recibida

El usuario autorizo el egreso con la condicion de cerrarlo despues de las pruebas.
Se implementa solamente en compose.egress.test.yaml, optativo. El Compose base
conserva private.internal=true y no recibe esta red. No se abrio ninguna red en la VPS.

Para pruebas se agregara -f compose.egress.test.yaml a los archivos utilizados.
Despues se recrearan exclusivamente Notificaciones y Logistica con los archivos
base, omitiendo este override (y compose.fcm.yaml si se quiere detener el emisor).
Esto retira exclusivamente la red temporal agregada. No requiere borrar volumenes.
Logistica ya tiene egress en el Compose base y Coolify incorpora su red de recurso;
omitir el override no garantiza bloquear todas las salidas a Internet.
Cerrar el egreso detiene FCM y las consultas a las APIs externas de rutas; la bandeja
interna y las operaciones locales siguen disponibles. El cierre forma parte de la
misma sesion de pruebas/despliegue que se acuerde despues, no es una tarea automatica
programada ni una modificacion realizada ahora en el servidor.

## Despliegue del 10 de diciembre de 2026

Se desplego el Compose base sin el override temporal; test-egress no existe entre
las redes de los contenedores de AlumVid. FCM permanece desactivado. Se conserva
el egreso preexistente de Logistica y la red de recurso administrada por Coolify.
