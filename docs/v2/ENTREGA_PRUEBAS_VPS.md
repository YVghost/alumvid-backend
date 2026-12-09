# Entrega centralizada de pruebas y preparacion VPS

## Aplicacion Android

Una APK universal contiene los modulos actuales: usuarios (principal), inventario,
retazos, ubicaciones, pedidos y logistica. La navegacion depende de permisos efectivos;
no todos los usuarios ven los mismos modulos. El backend y la BD corren en la VPS,
no dentro del APK. Las fases 3-9 pendientes siguen descritas en SEGUIMIENTO.md.

Archivo local: `entrega-pruebas/AlumVid-centralizado-release.apk`.
Version: `1.1.0-dev.3`, codigo `20261211`. Conserva la firma existente y
`com.alumvid.mobile`; API fija `https://api.mateovghost.com`.
El manifiesto local adyacente `AlumVid-centralizado.local.json` registra hash,
tamano y revision fuente. No contiene claves ni contrasenas. APK y manifiesto
estan ignorados en Git. El APK se comparte como archivo, separado del codigo.

Recompilar desde la raiz con Flutter disponible:

```powershell
./scripts/production/build-test-apk.ps1
adb install -r entrega-pruebas/AlumVid-centralizado-release.apk
```

Aumentar BuildNumber en siguientes entregas. No desinstalar para resolver una
firma diferente sin decidir antes como conservar los datos del dispositivo.
No incrustar .env, JWT_SECRET, contrasenas, ni claves privadas en la app.

## Publicacion preparada, sin despliegue automatico

La rama `feat/alumvid-v2-improvements` publica ocho imagenes en GHCR al hacer push.
Se usan runners GitHub ubuntu-latest y GITHUB_TOKEN: contents read/packages write
solo en compilacion. Se conserva la rama anterior como origen admitido.
No hay webhook ni credenciales Coolify en el workflow. No hace merge a main.

```powershell
git push -u origin feat/alumvid-v2-improvements
$taskRevision = git rev-parse HEAD
Write-Output "IMAGE_TAG=sha-$taskRevision"
```

Esperar a que los ocho builds y `verify-publication` finalicen correctamente.
No utilizar latest ni un tag de otra revision. El tag comun es
`sha-<SHA completo del commit publicado>` en `ghcr.io/yvghost/alumvid-backend`.
Servicios: usuarios-service, inventario-service, retazos-service, pedidos-service,
ubicaciones-service, logistica-service, gateway-service y admin-web.
PostgreSQL conserva `postgis/postgis:16-3.4`.

## Actualizacion manual en la VPS / Coolify

1. Seleccionar el recurso AlumVid existente y registrar revision, IMAGE_TAG previo,
   nombre de proyecto y volumen real. No crear otro recurso/proyecto para actualizar.
2. Detener escrituras durante el cambio y realizar backup verificado de AlumVid;
   probar restauracion en una BD aislada y guardar copia cifrada fuera de la VPS.
   Desde el checkout y entorno del recurso original:

```bash
export PRODUCTION_ENV_FILE=/ruta/privada/alumvid.env
export PRODUCTION_PROJECT_NAME=NOMBRE_REAL_DEL_PROYECTO_EXISTENTE
bash scripts/production/check-persistence.sh
bash scripts/production/backup.sh /ruta/privada/backups-alumvid
```

Estos scripts necesitan el mismo proyecto Compose y variables del recurso real.
No copiar el nombre de ejemplo ni ejecutarlos sobre otro proyecto.

3. En el mismo recurso configurar rama V2, archivo `/compose.prod.yaml` y
   IMAGE_TAG verificado. Mantener credenciales, red Coolify, dominios y volumen
   existentes; no subir .env a Git ni copiar secretos a argumentos Flutter.
4. Validar con variables privadas: `docker compose --env-file "$PRODUCTION_ENV_FILE" -f compose.prod.yaml config --quiet`.
   Mantener usuarios/inventario/retazos/pedidos/ubicaciones/logistica/Postgres en
   red privada; solo gateway y web se conectan al proxy. Conservar init.sql y
   migraciones Flyway, sin repair/clean ni ddl-auto update.
5. Actualizar el conjunto de ocho imagenes dentro de la ventana. Usuarios aplica
   la migracion nueva de rol unico; luego verificar consumidores compatibles.
   No distribuir la APK para evaluar extras contra backend anterior.
6. Confirmar salud de todos los contenedores, logs Flyway sin errores,
   HTTPS del gateway, login y revision de cuentas migradas por el principal.
   Volver a ejecutar check-persistence y comparar volumen/BD/filas.
7. Registrar resultado, revision y backup antes de habilitar pruebas de empleados.

No ejecutar down -v, volume rm, prune ni eliminar recursos. No tocar otros
proyectos de la VPS. El rollback requiere evaluar la migracion de rol unico:
volver solo a imagenes antiguas no garantiza escrituras compatibles. Restaurar
un backup requiere otra ventana y decision explicita sobre datos posteriores.

## Recorrido manual inicial

Usar cuentas y datos QA autorizados; no se incluyen credenciales en esta entrega.
Comprobar principal/admin operativo/vendedor/bodeguero/chofer; cambio de clave
inicial; catalogo y costos segun permisos; stock/retazos/ubicaciones; pedido,
reserva, preparacion y retiros; asignacion de vendedor con conduccion; ruta propia
frente a ajena, entrega y evidencia. Revocar extras con sesion abierta y comprobar
403 y actualizacion de pesta?as; desactivar y comprobar cierre de sesion.

Probar permisos Android, camara, GPS real, falta de red y reconexion en telefono.
GPS con pantalla apagada, FCM, variantes, compras y demas fases futuras no se
consideran terminados por generar esta APK. Ver ROLES_Y_PERMISOS.md para evidencia.

## Estado de esta preparacion

Compose validado localmente con valores ficticios y pruebas negativas de secretos
obligatorios. Sin push, publicacion de imagenes ni cambios ejecutados en la VPS.
El arranque de la app no sustituye pruebas funcionales sobre un backend actualizado.

## Evidencia de entrega

Compilacion release: exit 0. Firma APK verificada con certificado SHA256
`cf1dcba79e31815e82a5a4489255dcc2ef76e993bc63970f15f3675e6e97a9f1`.
SHA256 APK: `b11f4a3e7d972cd6d919940c3869495d839c06618cfc8efaed7878f7532948c8`.
Actualizacion en emulator-5560: Success; arranque COLD Status ok, 1471 ms.
No se desinstalo ni se borraron datos. Workflow YAML y matriz de ocho imagenes
validados localmente; no equivale a imagenes ya publicadas ni backend desplegado.
