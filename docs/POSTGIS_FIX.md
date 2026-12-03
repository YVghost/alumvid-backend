# Correccion PostGIS / Hibernate Spatial — 2026-12-03

Rama: feat/production-deployment. Base desplegada informada: 113f5458a2a703b498d8abd770003785656c8809. No se accedio a la VPS ni se modificaron credenciales, pg_data, tablas, indices o datos de produccion.

## Diagnostico comprobado

La instruccion historica responsable es `CREATE EXTENSION IF NOT EXISTS postgis;` en `services/logistica-service/src/main/resources/db/migration/V1__baseline_logistica.sql`, linea 7. Flyway utiliza `schemas=logistica` y `default-schema=logistica`; si la extension aun no existe, esa instruccion sin SCHEMA la instala en el esquema seleccionado por su conexion. El test reproduce esto ejecutando SOLO V1/V2 historicas en una base vacia, sin init.sql ni el callback nuevo: la extension termina en logistica.

La configuracion anterior de Hikari no establecia currentSchema. hibernate.default_schema=logistica cualifica las tablas JPA, pero no configura por si solo el search_path JDBC ni la resolucion de tipos/funciones de SQL nativo. Con una conexion que no ve el esquema de la extension, pgJDBC describe coordenada_entrega como `"logistica"."geometry"`, JDBC OTHER. Hibernate Spatial 6.6.8 espera geometry(Point,4326), GEOMETRY. Se reprodujo EXACTAMENTE el error comunicado al arrancar el perfil prod con ese search_path. No es falta de RAM: el mismo esquema arranca con validate al corregir la visibilidad.

init.sql tambien creaba la extension sin SCHEMA. Normalmente Docker lo ejecuta en una base nueva y con public por defecto; ademas la imagen PostGIS puede preinstalarla en public. Esto explica por que una prueba nueva convencional no detectaba el problema. Los scripts de docker-entrypoint-initdb.d solo se ejecutan al inicializar un directorio de datos vacio; no corrigen un volumen existente. Sin logs de la primera inicializacion de la VPS no se afirma por que init.sql no creo la extension antes de Flyway en ese servidor. La secuencia SQL/configuracion que produce el fallo si quedo demostrada localmente.

## Solucion elegida y orden de arranque

1. `init.sql` ahora especifica `CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA public` para instalaciones nuevas.
2. El callback Flyway `db/migration/beforeMigrate.sql` ejecuta la misma creacion explicita antes de V1 si no existe la extension, y mantiene logistica/public visibles en la conexion de migracion. No traslada una extension ya instalada: IF NOT EXISTS conserva su esquema y objetos. Es importante que exista este callback: cambiar solo init.sql no cubre instalaciones inicializadas unicamente mediante Flyway.
3. Hikari pasa al driver `currentSchema=logistica,public` mediante `spring.datasource.hikari.data-source-properties.currentSchema`. Se aplica a cada conexion nueva, antes de consultar metadata. La configuracion base es heredada por prod. Sirve tanto para PostGIS en public como en logistica y para SQL nativo ST_Distance/geography.
4. V1 y V2 se conservan byte a byte (normalizacion de fin de linea Git); no se corrigen checksums ni se hace repair.
5. La nueva `V3__verify_spatial_types.sql` verifica el OID real del tipo geometry, Point, SRID 4326, dos dimensiones y presencia de ambas columnas. No altera columnas ni convierte geometrias. Si el esquema no coincide, falla explicitamente para evitar una transformacion automatica insegura.
6. Hibernate prod sigue en ddl-auto=validate. No se cambian ORM, Spatial, driver, PostGIS ni modelos geograficos para ocultar el error. La propiedad dev previa no se utiliza para solucionar ni probar el incidente; todas las pruebas de arranque de esta correccion usan prod/validate.

La extension EXISTENTE permanece en logistica y las instalaciones nuevas usan public. No hace falta un esquema extensions adicional ni un dialecto Hibernate personalizado. Los esquemas admitidos por esta correccion son public y logistica; otro esquema exige revision especifica de currentSchema y de la migracion, sin trasladar objetos automaticamente. pg_catalog sigue disponible de forma implicita. Solo deben tener CREATE en los esquemas confiados los roles de base de datos autorizados; no se cambian permisos ni roles en esta correccion.

## Por que no trasladar PostGIS

PostGIS 3.4 reporta extrelocatable=false, comprobado en la prueba real. ALTER EXTENSION SET SCHEMA requiere una extension relocatable. El procedimiento publicado por PostGIS para versiones recientes recurre a cambios de catalogo y reinstalacion de funciones: no se utiliza porque viola las restricciones y no es necesario. No se ejecuta DROP EXTENSION, UPDATE pg_extension, ALTER EXTENSION SET SCHEMA ni conversion a texto. Se elige public para nuevas bases por compatibilidad con PostgreSQL/imagen oficial; se conserva el esquema existente para proteger dependencias y datos.

Referencias: [CREATE EXTENSION y esquema predeterminado](https://www.postgresql.org/docs/16/sql-createextension.html), [currentSchema en pgJDBC](https://jdbc.postgresql.org/documentation/use/), [restricciones SET SCHEMA](https://www.postgresql.org/docs/16/sql-alterextension.html), [nota oficial PostGIS](https://postgis.net/documentation/tips/tip-move-postgis-schema/). La nota de PostGIS describe modificaciones de catalogo que NO deben ejecutarse para esta solucion.

## Entidades, tipos y otros servicios

Solo logistica utiliza entidades espaciales: Pedido.coordenadaDestino y Despacho.coordenadaEntrega son JTS Point con columnDefinition geometry(Point,4326). GeometryUtil crea puntos XY (X=longitud, Y=latitud), SRID 4326. Hibernate Spatial ya infiere el tipo correcto; se mantienen las anotaciones y ambos tipos fisicos. No hay Polygon ni LineString persistidos en los otros servicios. Ubicaciones gestiona posiciones fisicas de bodega por JDBC y no tiene columnas ni entidades PostGIS. Se revisaron los recursos SQL de los seis servicios de datos; solo logistica necesita esta correccion de visibilidad espacial.

## Pruebas ejecutadas

- PostgreSQL **16.4** y PostGIS **3.4** reales con Docker; Java 21, Boot 3.4.3 y Hibernate ORM/Spatial 6.6.8.Final, sin H2.
- Test versionado `PostgisSchemaIntegrationTest`: base totalmente nueva mediante Flyway, instalada en public; reproduccion de V1/V2 historicas que instalan en logistica; fallo exacto anterior con currentSchema=public; arranque corregido con la configuracion real y validate; migracion a version 3.
- Escritura/lectura JPA de pedidos y despachos con Point 4326; consulta nativa ST_Distance; ST_DWithin con geography; ST_MakePoint, ST_SetSRID y ST_SRID. Conservacion de un despacho previo y su relacion con pedido, EWKB identico, OIDs de extension, funciones, indices GiST y restricciones identicos.
- Suite Maven completa: **123 pruebas, 122 aprobadas, 1 Google opcional omitida, 0 fallos/errores**. Reejecucion dirigida de las dos pruebas espaciales tras reforzar la reproduccion de la causa: 2/2 aprobadas.
- Stack Docker equivalente a produccion en ambos escenarios, con las nueve imagenes/servicios y perfiles prod: **9 healthy en cada caso**, cero reinicios y OOMKilled=false. Login y consultas autenticadas a inventario, retazos, pedidos, ubicaciones y logistica correctos; verificaciones SQL completas correctas y extension sin cambiar OID/esquema. El escenario JUnit conserva historial Flyway V2 real; el stack legacy adicional verifica la adopcion de un esquema existente con PostGIS en logistica.
- Imagen Docker corregida de logistica construida localmente. Para los componentes sin cambios se reutilizaron las imagenes locales ya verificadas; no se afirma que se hayan publicado imagenes nuevas en GHCR.
- Compose, Bash de los scripts y actionlint correctos. V1/V2 sin cambios. La prueba completa usa datos tmpfs, nombres QA aleatorios y solo publica gateway/web en loopback. No monta ni elimina pg_data, no ejecuta DROP DATABASE/TABLE/EXTENSION y rechaza endpoints Docker remotos.

Los limites prod no cambian: logistica 768 MiB con heap 384; restantes JVM 512 MiB; PostgreSQL 1 GiB; web 128 MiB. En el chequeo local logistica uso unos 288 MiB (fresh) y 256 MiB (legacy), sin OOM ni reinicios. Son observaciones de arranque/consulta, no prueba de carga ni garantia de capacidad de la VPS. No se usaron credenciales reales ni llamadas Google en estas pruebas. Logs privados y resultados detallados en .cache, ignorado por Git.

Reproduccion Maven (desde la raiz, con Docker local):

```powershell
.\mvnw.cmd -f services/logistica-service/pom.xml -Dapi.version=1.44 -Dtest=PostgisSchemaIntegrationTest test
```

El parametro api.version=1.44 permite usar Testcontainers 1.20.5 con Docker 29 del equipo; no cambia el driver PostgreSQL ni la aplicacion. CI lo pasa en el job de pruebas. No se cambiaron dependencias productivas; se agregaron dependencias Testcontainers de test gestionadas por Boot.

Stack QA completo, sin tocar servicios existentes (requiere imagenes locales y PyYAML):

```powershell
# Construye la imagen corregida; los otros siete tags production-qa deben existir localmente.
docker build -t ghcr.io/yvghost/alumvid-backend/logistica-service:spatial-qa services/logistica-service
python scripts/production/test-spatial-stack.py --image-tag production-qa --logistics-tag spatial-qa
# Tambien se puede usar el mismo SHA verificado para ambas opciones cuando las ocho imagenes esten descargadas.
```

## Backup previo (operador, no ejecutado en VPS)

En el checkout y proyecto real de Coolify, con las mismas credenciales y volumen existentes:

```bash
export PRODUCTION_ENV_FILE=/ruta/privada/.env.production
export PRODUCTION_PROJECT_NAME=NOMBRE_REAL_DEL_PROYECTO_COMPOSE_DE_COOLIFY
bash scripts/production/backup.sh /ruta/privada/backups
bash scripts/production/verify-backup.sh /ruta/privada/backups/archivo.dump
```

Guardar la copia cifrada fuera de la VPS y probarla en una instancia aislada antes de actualizar. El backup debe preservar todas las tablas, Flyway y PostGIS instalado en su esquema real. No cambiar PGDATA, POSTGRES_VOLUME, credenciales ni el montaje /var/lib/postgresql/data. No borrar ni recrear el recurso Coolify. La inicializacion de Docker no se vuelve a ejecutar sobre el volumen existente.

## Publicacion e imagenes

La correccion se guarda en un commit local. Publicar solamente cuando corresponda:

```powershell
git push origin feat/production-deployment
git rev-parse HEAD
```

Ese push activa `.github/workflows/production-images.yml`, runners GitHub ubuntu-latest, matriz de ocho imagenes y GITHUB_TOKEN con permisos de paquetes. Esperar a que **verify-publication** confirme las ocho imagenes. Registro `ghcr.io/yvghost/alumvid-backend`; etiqueta comun `sha-<SHA completo de este commit>`. La respuesta final indica el SHA concreto. No usar el SHA anterior 113f545 para esperar esta correccion; no se sobrescribe esa version. No hay merge a main, despliegue automatico ni cambios en Coolify desde este trabajo.

## Redeploy manual sin perder datos

1. Hacer backup y guardar el valor IMAGE_TAG anterior. Registrar estado del volumen actual en Coolify Persistent Storage.
2. Esperar publicacion de las ocho imagenes y actualizar **solo IMAGE_TAG** al nuevo sha-... en el recurso Docker Compose existente. Mantener DB_NAME, DB_USER, DB_PASSWORD y los demas secretos actuales.
3. Mantener /compose.prod.yaml y el mismo montaje pg_data. Redeploy con descarga de imagenes precompiladas. No ejecutar down -v, volume prune, Flyway clean/repair ni editar V1/V2.
4. Revisar logs de logistica: callback beforeMigrate, validacion de V1/V2, aplicacion de V3 y EntityManagerFactory inicializado con validate. Debe terminar UP/healthy; la extension puede seguir en logistica y es correcto.
5. Comprobar los nueve servicios healthy, sin reinicios/OOM, endpoints publicos y flujos habituales. No volver a mover PostGIS a public para que la consulta de extension cambie: conservar logistica es parte de esta solucion.

Comandos orientativos, usando el nombre real del proyecto y env privado:

```bash
docker compose -p "$PRODUCTION_PROJECT_NAME" --env-file "$PRODUCTION_ENV_FILE" -f compose.prod.yaml ps
docker compose -p "$PRODUCTION_PROJECT_NAME" --env-file "$PRODUCTION_ENV_FILE" -f compose.prod.yaml logs --tail 120 logistica-service
bash scripts/production/verify-spatial.sh
curl -fsS https://api.mateovghost.com/actuator/health
```

verify-spatial.sh ejecuta `verify-spatial.sql` en transaccion READ ONLY: muestra extension/esquema/relocatability, tipo fisico/typmod/SRID/dimensiones, geometrias invalidas, indices, restricciones, funciones y version Flyway. Su SET LOCAL search_path solo afecta la sesion de verificacion; no prueba ni cambia el search_path de las conexiones de la app. La prueba JDBC y el arranque Hibernate validate verifican ese ultimo punto. No publicar los resultados completos si contienen datos internos.

Consulta corta de diagnostico en psql:

```sql
SELECT e.extname,e.extversion,n.nspname,e.extrelocatable
FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace WHERE e.extname='postgis';
SELECT version,description,success FROM logistica.flyway_schema_history ORDER BY installed_rank;
```

## Rollback y limites

V3 solo comprueba invariantes y registra su aplicacion en Flyway; no transforma datos ni mueve objetos. El callback es idempotente. No borrar la fila V3 ni alterar checksums para volver atras. Preferir una version conocida que conserve currentSchema=logistica,public; un rollback a 113f545 sin la correccion de conexion volvera a fallar contra esta misma base.

Si hay que volver al binario anterior, conservar la configuracion de visibilidad como override revisado del operador: por ejemplo incluir `-Dspring.datasource.hikari.data-source-properties.currentSchema=logistica,public` en JAVA_TOOL_OPTIONS de logistica, sin quitar los limites JVM existentes. Verificar la configuracion efectiva y los healthchecks; este override de emergencia no se aplico ni se certifico sobre la VPS. Si existe una incompatibilidad de datos distinta, detener escrituras y usar el procedimiento de restauracion aprobado/ensayado, nunca DROP EXTENSION CASCADE ni cambios de catalogo. La restauracion reemplaza datos y exige confirmacion explicita: no forma parte de esta correccion automatica.

La VPS real no se toco y no se certifica hasta el redeploy/validacion del operador. No se hizo push automatico. Una tipologia espacial distinta de Point XY 4326 o una extension en un tercer esquema fallara de forma explicita y requiere diagnostico, no conversion automatica.

## Archivos

Modificados: init.sql; application.properties y pom.xml de logistica; production-ci.yml (compatibilidad Docker del runner); README/guia con enlace a este informe.

Nuevos: beforeMigrate.sql; V3__verify_spatial_types.sql; PostgisSchemaIntegrationTest.java; verify-spatial.sh; verify-spatial.sql; test-spatial-stack.py; este informe. compose.prod.yaml, entidades y migraciones aplicadas V1/V2 permanecen intactos; no se alteran redes, puertos ni presupuestos de memoria.
