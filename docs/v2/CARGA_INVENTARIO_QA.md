# Reinicio operativo QA conservando usuarios

Solicitud: conservar usuarios de AlumVid en la VPS y reemplazar los demas datos
operativos por inventario del Excel y ubicaciones simuladas. Preparado y probado
localmente; NO aplicado en la VPS. No se modifica Asset Management ni otros proyectos.

## Fuente y resultado

Archivo: DOCUMENTACION/Inventario General Arq-Alumvid sept 2026.xls, Sheet1.
SHA256 fuente: dd03169545f76c207df95b9c26f5a373044b1177c93e0feb0f52e5a91f548110.
1.382 codigos unicos; sin existencias negativas; 337 saldos fraccionarios.
Se conserva Stock, no Disponible: los pendientes de entrega historicos no se
importan como reservas porque los pedidos anteriores se reinician. Hay 36 filas
con pendiente de entrega; no hay pendientes de recepcion. No se importan precios.

| Categoria original | Productos |
| --- | ---: |
| Aluminio | 553 |
| Accesorios | 468 |
| Articulos sin movimiento | 100 |
| Vynil | 80 |
| Acrilico | 64 |
| Vidrio | 57 |
| Acero inoxidable | 55 |
| Servicios | 5 |

Se conservan nombre, codigo, unidad, proveedor y codigo del proveedor como referencia
externa. Los cinco servicios se conservan segun el catalogo fuente, sin crear
piezas fisicas. No se inventan precios, minimos ni reservas. Ubicaciones QA:
A1 Perfiles de aluminio; V1 Planchas de vidrio; B1 Accesorios y herrajes;
C1 Viniles y empaques; D1 Acrilico; E1 Acero inoxidable; F1 Baja rotacion;
S1 Referencia administrativa; RA1 Retazos de aluminio; RV1 Retazos de vidrio.
Estos nombres son plausibles, NO ubicaciones de la empresa verificadas fisicamente.

## Medidas simuladas, no medidas reales

Se generan 12.140 piezas a partir de enteros y fracciones del stock. Aluminio usa
6,40 m como longitud supuesta QA. Vidrio utiliza dimensiones al final del nombre
cuando se reconocen explicitamente; la parte fraccionaria se simula como una tira
rectangular. No se deduce la geometria real a partir de una fraccion agregada.
13 vidrios sin dimensiones reconocibles quedan como stock general, sin formato
ni piezas inventadas. El reporte local los enumera para revision.

El redondeo fisico es hacia abajo a cuatro decimales; cualquier residuo se registra
como medida sin distribuir. La prueba comprobo que todas las equivalencias suman
el stock de origen, con tolerancia 0,000000000001.

## Alcance de la sustitucion

Se vacian las tablas operativas conocidas de inventario, retazos, pedidos,
ubicaciones y logistica (incluye clientes, rutas, reservas, historial operativo,
evidencias referenciadas y copia local de choferes). Los choferes se resincronizan
desde usuarios. No se borran archivos del host ni medios de otros proyectos.

Se mantienen INTACTOS usuarios.app_user, auth_session y audit_event: IDs,
identificaciones, hashes de contrasena, roles/permisos, estados, sesiones e historial.
La migracion de autorizacion V2 del despliegue es independiente del reset; esta
carga no reasigna roles. Se preservan Flyway, esquemas, extension PostGIS y volumen.
No hay DROP SCHEMA, CASCADE ni borrado del volumen. Las tablas no previstas bloquean
el reset. Una transaccion compara el contenido completo de usuarios antes/despues;
si cambia algo, falla sin confirmar el reset.

## Generacion local

Instalar xlrd 2.0.1 en un entorno Python de herramientas. Desde la raiz:

```powershell
python scripts/production/prepare-inventory-qa.py "DOCUMENTACION/Inventario General Arq-Alumvid sept 2026.xls"
```

Salidas ignoradas en Git:
- entrega-pruebas/inventario-vps.local.sql
- entrega-pruebas/inventario-vps.local.json

El JSON incluye hashes, categorias, codigos pendientes y campos omitidos. Mantener
ambos archivos privados: contienen informacion comercial real del Excel. Los scripts
se versionan; no se publica el inventario generado. No se introduce como migracion
ni se ejecuta durante el arranque normal.

## Aplicacion manual en el recurso existente

Antes: completar despliegue V2 y comprobar migraciones, seleccionar proyecto AlumVid
original, detener escrituras y asegurar espacio para backup. Transferir SQL por canal
seguro. Configurar los valores reales del recurso; no usar nombres de otro proyecto.

```bash
export PRODUCTION_ENV_FILE=/ruta/privada/alumvid.env
export PRODUCTION_PROJECT_NAME=NOMBRE_REAL_DEL_RECURSO_EXISTENTE
export EXPECTED_SQL_SHA256=d556bac695f0314997a5402d6d30eab053655082da1a3dce950b1ff7cd8a9af4
bash scripts/production/reset-inventory-qa.sh /ruta/privada/inventario-vps.local.sql
# Tras revisar el plan y confirmar el recurso correcto:
bash scripts/production/reset-inventory-qa.sh /ruta/privada/inventario-vps.local.sql --apply
```

El script exige hash exacto, detiene los servicios de ese proyecto que estaban
activos, crea y verifica estructuralmente un backup antes del cambio, aplica la
transaccion y vuelve a iniciar esos servicios. Si backup o SQL fallan, no confirma
el reset. La verificacion estructural no reemplaza un ensayo de restauracion en
BD aislada. Respaldar fuera de la VPS. No correr con una copia Compose que apunte
a otro proyecto. Una nueva generacion del SQL requiere actualizar el hash esperado.

## Evidencia local

BD QA nueva en PostGIS16: migraciones actuales aplicadas; 1.382 productos,
12.140 piezas y 10 espacios. Cero diferencias de equivalencias. Usuario con hash
y sesion QA conservados. Segundo reset exitoso. Tabla inesperada bloquea el reset
y conserva los 1.382 productos. Nunca se usaron credenciales productivas para esas
pruebas. Pendiente: acceso al recurso VPS y ejecucion efectiva, salud y UAT posterior.

El ensayo sobre la restauracion del servidor encontro spatial_ref_sys en logistica.
La comprobacion reconoce tablas pertenecientes a la extension PostGIS mediante
pg_depend/pg_extension y las conserva, sin permitir otras tablas desconocidas.
