# Fase 2: rol principal y permisos adicionales

Implementado en feat/alumvid-v2-improvements. Este documento describe los
endpoints que existen; no declara completadas las compras, variantes, vehiculos,
retornos, dashboards ni notificaciones de las fases posteriores.

## Modelo y reglas efectivas

Una cuenta conserva su UUID y un unico rol principal: ADMINISTRADOR, VENDEDOR,
BODEGUERO o CHOFER. Ventas se presenta como VENDEDOR para conservar el identificador
existente. No se admiten roles personalizados ni varios roles en nuevas escrituras.

Solo el administrador principal crea y administra cuentas, cambia roles, asigna
o revoca funciones adicionales y restablece contrasenas de terceros. Los demas
administradores conservan administracion operativa y auditoria general, pero no
administracion de usuarios. El principal no puede desactivarse, perder su rol ni
ser modificado por otros administradores.

Los permisos efectivos son los del rol mas los adicionales autorizados. Las
funciones adicionales no convierten al empleado en administrador ni conceden
costos. COST_READ pertenece solamente a Administrador y Ventas; USERS_MANAGE
pertenece solamente al principal.

| Grupo adicional | Alcance | No concede |
| --- | --- | --- |
| Conduccion y entregas | Ruta propia, inicio/ejecucion, entrega, evidencia, incidentes, fallo, retorno y cierre | Coordinacion, GPS ajeno, inventario ni costos |
| Coordinacion logistica | Consulta de rutas, creacion, planificacion, asignacion, modificacion y reprogramacion autorizadas | Conduccion, monitoreo GPS ni costos |
| Monitoreo GPS | Seguimiento y vista de rutas para supervisar | Escrituras de rutas, conduccion ni costos |
| Administracion de catalogo | Crear/editar productos, configurar medidas y permisos para variantes/fotos futuras | Desactivar productos, modificar stock ni costos |

Catalogo no se asigna al rol Chofer conforme a la matriz aprobada. Bodeguero ya
incluye catalogo por defecto. Un chofer no consulta inventario por defecto; un
vendedor con conduccion sigue siendo vendedor y ve sus rutas sin cambiar de cuenta.

La matriz normativa completa sigue siendo REQUISITOS_APROBADOS.md, seccion 6.4.
El catalogo ejecutable esta en AuthorizationPolicy.java y los identificadores
publicos de Flutter en authorization_catalog.dart. Variantes, fotos, vehiculos,
compras y otros permisos reservados todavia necesitan los modulos de sus fases.

## API y compatibilidad

Se conservan las rutas de autenticacion. Create/Update de usuarios reciben
`roles` con exactamente un elemento y `additionalPermissions` con codigos conocidos.
El frontend asigna grupos comprensibles; el backend comprueba cada permiso.
No se aceptan COST_READ, USERS_MANAGE, roles o codigos arbitrarios como extras.
Los valores nulos o en blanco se rechazan; la coleccion tiene un limite de 64.

La identidad de login y /auth/me expone:

- roles: lista de un rol.
- primaryRole: rol principal explicito.
- additionalPermissions: permisos adicionales guardados.
- permissions: permisos efectivos actuales, no roles simulados.
- authorizationReviewRequired: cuenta migrada que necesita revision.

Al actualizar, omitir additionalPermissions conserva las funciones anteriores;
enviar [] las revoca, conservando las incluidas por el rol. Cambiar el rol debe
seguir siendo compatible con las funciones solicitadas. La interfaz de edicion
siempre envia el conjunto explicito elegido por el principal.

/api/choferes devuelve solo datos operativos necesarios; no devuelve cedula,
permisos ni banderas administrativas. Un usuario con acceso exclusivamente propio
solo recibe su registro; coordinacion y monitoreo reciben los choferes habilitados.
Los vendedores con conduccion adicional aparecen en ese directorio.

## Autorizacion por capa y recurso

- GatewayPermissionFilter verifica sesion actual y acceso al modulo; los servicios
  vuelven a verificar la operacion concreta y el recurso.
- Los AuthClient consumen permissions de usuarios-service. Si faltan, no se
  reconstruyen privilegios a partir de un rol o de claims JWT antiguos.
- Inventario distingue catalogo, desactivacion, recepcion y ajustes.
- Bodega puede administrar espacios y trasladar material; no hace ajustes directos.
- Pedidos restringe consulta propia a despachos realmente asignados al usuario.
- Logistica separa coordinacion, operacion propia, evidencia y monitoreo.
- Pedidos permite asignar vendedores con conduccion adicional; planificar o liberar
  despachos exige bodega o coordinacion, tambien en la llamada interna del servicio.
- La consulta propia del directorio no desactiva a los otros choferes sincronizados.
- Las respuestas de pedidos eliminan importes y detalles con posibles precios para
  usuarios sin COST_READ, conservando cantidades y totales de paginacion.
- Las pantallas no muestran importes ausentes como si fueran precios cero.
- Los controles de desactivacion y usuarios respetan las capacidades especificas.

Los permisos no sustituyen las invariantes de stock ni autorizan superar cantidades,
reservas o condiciones de entrega. Las reformas adicionales de cancelacion y retorno
fisico siguen en fase 5; esta entrega conserva los controles existentes del flujo.

## Cambios durante sesiones existentes

Roles y permisos se consultan de nuevo en usuarios para cada peticion. Cambiar
funciones no revoca el token ni exige cambiar de cuenta; la siguiente peticion ya
utiliza el alcance actualizado. Desactivacion, restablecimiento y cambio de
contrasena conservan la revocacion de sesiones correspondiente.

WebSocket revalida emision, suscripcion y entrega a suscripciones abiertas. Al
revocar monitoreo, una suscripcion antigua deja de recibir nuevos datos GPS. Las
sesiones desconectadas se eliminan del registro en memoria. Si usuarios no esta
disponible, se deniega la entrega; no se reutiliza una autorizacion antigua.

Web y Android refrescan la identidad cada 30 segundos mientras la pantalla principal
esta montada. Un cambio de permisos cierra pantallas secundarias y recalcula modulos
sin cerrar la sesion. La comprobacion del servidor es inmediata en cada nueva
operacion; el refresco visual no reemplaza esa comprobacion. Las respuestas 401
vuelven al login, mientras que un 403 no elimina una sesion valida.

## GPS y privacidad

Se valida tanto por HTTP como por STOMP que la ruta este EN_CURSO, el despacho
pertenezca al usuario (o se trate de administracion autorizada), las coordenadas
sean finitas y la captura sea reciente (60 segundos; tolerancia futura 5 segundos).
No se inventa el timestamp de una captura ausente. La identidad difundida se toma
del chofer del despacho, no de un identificador arbitrario enviado por el cliente.

Esto no implementa todavia cola offline, precision GPS persistida, retencion anual,
servicio foreground, geocerca ni retorno obligatorio. Una futura API de muestras
historicas debe diferenciarlas de posiciones actuales; el endpoint actual es de
telemetria en vivo y rechaza capturas antiguas.

## Migracion nueva y revision manual

V2__primary_role_and_permissions.sql agrega permisos adicionales, legacy_roles y
la bandera de revision; establece la restriccion de un rol y amplia el detalle
de auditoria a TEXT para conservar diferencias completas de permisos.

Las cuentas con varios roles conservan sus roles originales en legacy_roles y
quedan para revision. Se elige uno de sus roles conocidos por precedencia:
Administrador, Ventas, Bodeguero, Chofer. No se infieren funciones adicionales.
Una cuenta sin ningun rol conocido, incluido LOGISTICA aislado, queda desactivada
para revision; CHOFER actua solo como valor estructural, sin habilitar esa cuenta.
Ninguna cuenta se convierte en administrador por haber sido Logistica.

El principal revisa cuentas marcadas, elige cargo y funciones y guarda; la revision
queda auditada. UUID, referencias e historial permanecen. Puede identificarlas con
la bandera en Usuarios y con esta consulta de solo lectura (ejecutada por el operador
autorizado sobre el entorno que corresponda):

```sql
SELECT id, roles, legacy_roles, active, authorization_review_required
FROM usuarios.app_user
WHERE authorization_review_required
ORDER BY id;
```

No se modifica ninguna migracion historica, PostGIS, ddl-auto, volumen ni presupuesto
de memoria. La migracion se probo con registros ficticios en una BD QA independiente:
master protegido, multirol conservado para revision, Logistica inactivo sin ascenso,
rol simple sin cambio y auditoria preservada; las cinco comprobaciones pasaron.

## Verificacion real

| Servicio | Casos | Fallos | Errores | Omitidos |
| --- | ---: | ---: | ---: | ---: |
| gateway-service | 7 | 0 | 0 | 0 |
| inventario-service | 13 | 0 | 0 | 0 |
| logistica-service | 28 | 0 | 0 | 1 |
| pedidos-service | 49 | 0 | 0 | 0 |
| retazos-service | 17 | 0 | 0 | 0 |
| ubicaciones-service | 9 | 0 | 0 | 0 |
| usuarios-service | 21 | 0 | 0 | 0 |

Total: 143 aprobados y 1 omitido, sin fallos ni errores.
La omision corresponde a Google Routes en vivo: no se habilito una clave para
consumir la API externa. PostgreSQL/PostGIS reales se usaron donde corresponden;
usuarios se verifico en una base dedicada QA con credenciales locales aleatorias.
No se escribieron registros en produccion ni se accedio a Asset Management.

Flutter: analisis limpio en web y Android; 25 pruebas moviles aprobadas con 2
integraciones opcionales omitidas; 43 pruebas web aprobadas. Incluyen navegacion,
revocacion sin logout, lectura del contrato JSON, tema y diseno responsive.
Las pruebas de permisos se ejecutaron en backend y widgets; no se declara probado
un recorrido de conduccion real ni push ni seguimiento con pantalla apagada.

## Artefactos locales de revision

APK: `entrega-pruebas/AlumVid-V2-permisos-release.apk`, version
`1.1.0-dev.2` (codigo `20261210`), 60 275 466 bytes (57.48 MiB).
SHA256: `e47e967248b814f6227495b7d50fe9e7601f3e049a3f47367ca99a5646d52f97`.

Firma verificada y applicationId `com.alumvid.mobile` conservados. Compilacion
web release completada en `alumvid_admin_web/build/web`. Instalacion de la APK
con `adb install -r` y arranque en el AVD separado de QA satisfactorios; no se
borraron datos ni se desinstalo la aplicacion. Esta comprobacion de arranque no
es una prueba manual completa de los roles contra produccion.

## Actualizacion manual y rollback

Todavia no hay despliegue, push, merge ni imagenes V2 publicadas/verificadas. Antes
de actualizar: backup de AlumVid, revisar compatibilidad y cuentas marcadas,
publicar y verificar las ocho imagenes con el mismo SHA inmutable y coordinar una
ventana para actualizar usuarios, consumidores y clientes compatibles.

Durante una mezcla de versiones puede denegarse una funcion nueva. No distribuir
el cliente nuevo para validar permisos adicionales contra un servidor anterior:
el servidor antiguo no conoce esas funciones. La APK conserva el gateway HTTPS
productivo, la firma y el applicationId; sigue siendo una entrega de revision.

El rollback a una version con multirol no consiste solamente en cambiar IMAGE_TAG:
el esquema nuevo rechaza escrituras multirol. Evaluar la compatibilidad o restaurar
un backup de AlumVid en una ventana coordinada. No ejecutar repair/clean, no borrar
volumenes ni modificar la base del otro proyecto.

Para repetir las pruebas usar una copia/worktree de QA y DB_URL/DB_HOST/DB_PORT,
DB_NAME, DB_USER y DB_PASSWORD de una base de pruebas local. No cargar variables
productivas. Los registros y credenciales usados durante esta ejecucion quedan
solo en .cache (ignorado), no en el repositorio. Docker debe estar disponible.
La suite Maven se ejecuto con Java21 y -Dapi.version=1.44 para Docker Desktop.
