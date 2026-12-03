# Despliegue AlumVid en Hostinger / Coolify

Rama de preparacion: `feat/production-deployment`. Este procedimiento no se ha ejecutado en la VPS. Ubuntu 24.04, KVM 2, 2 vCPU, 8 GiB, 100 GB; confirmar swap de 2 GB. No requiere Terraform/Azure, otro gateway ni desktop.

## Arquitectura y versiones verificadas

Java 21, Spring Boot 3.4.3, Spring Cloud 2024.0.0, Gateway MVC (no WebFlux), PostgreSQL 16/PostGIS 3.4. Siete JVM independientes; seis esquemas comparten una base. Usuarios, inventario, retazos, pedidos y ubicaciones ya usan Flyway. Logistica conserva Hibernate update en desarrollo y usa Flyway idempotente + Hibernate validate en prod. El nuevo frontend SI existe: Flutter/Dart, `alumvid_admin_web`, SDK Dart declarado ^3.11.1. Su Dockerfile conserva Flutter 3.44.0; el SDK local de verificacion puede ser posterior. El panel es solo administradores; Android consume los mismos contratos por rol.

```mermaid
flowchart LR
  A[Android HTTPS / WSS] --> CF[Cloudflare]
  B[Navegador] --> CF
  CF --> T[Traefik de Coolify]
  T --> W[Frontend estatico :8080]
  T --> G[Gateway MVC :8080]
  G --> U[Usuarios :8081]
  G --> I[Inventario :8082]
  G --> L[Logistica :8083]
  G --> R[Retazos :8084]
  G --> P[Pedidos :8085]
  G --> X[Ubicaciones :8086]
  U & I & L & R & P & X --> DB[(PostgreSQL / PostGIS privado)]
```

En prod solo gateway y web se conectan a `edge` (red externa `coolify`, configurable). Las JVM y PostGIS se comunican por `private`, interna. Logistica tiene red `egress` para Google Maps. No hay puertos publicados al host. Coolify controla Traefik y certificados: no se incluye otro reverse proxy para la API. El nginx web solo sirve archivos. El gateway existente incorpora un relay WebSocket dentro de su JVM; no se crea otro gateway ni se cambia Spring Cloud. STOMP exige Authorization en CONNECT.

## Imagenes fuera de la VPS

1. Ejecutar workflow `Production checks` y resolver fallos.
2. Hacer push a `feat/production-deployment`: el workflow `Build and publish production images` construye y publica automaticamente el conjunto completo de ocho imagenes en runners GitHub `ubuntu-latest`. Tambien conserva ejecucion manual: `publish=false` solo construye y `publish=true` publica. No despliega en Coolify. Se publica `sha-<SHA completo>` y, opcionalmente, una version `vX.Y.Z`. No se publican imagenes por PR.
3. En Coolify configurar credenciales de GHCR (usuario + token con read:packages; para paquete privado conceder acceso al repositorio). El GITHUB_TOKEN de Actions solo publica durante ese job; no usarlo como secreto permanente de la VPS.
4. Establecer IMAGE_REGISTRY=ghcr.io/yvghost/alumvid-backend e IMAGE_TAG=sha-<SHA completo>. Usar siempre el mismo tag para todo el conjunto. Se construye el conjunto completo en cada push de esta rama, sin filtros de rutas, para evitar tags SHA con imagenes faltantes. Cache por componente y concurrencia 2. No hay CI de despliegue. El job final verify-publication comprueba las ocho imagenes en GHCR antes de anunciar el tag listo para Coolify.

## Preparar Coolify

- Crear proyecto AlumVid y entorno Production en el servidor conectado. Conectar GitHub; rama `feat/production-deployment`; Base Directory `/`; recurso Docker Compose; archivo `/compose.prod.yaml`.
- Configurar las variables de `.env.production.example` como runtime; no copiar `.env` de desarrollo. Ver [tabla de variables](ENVIRONMENT_VARIABLES.md).
- Primer despliegue: `pg_data: {}` es un volumen persistente administrado por Compose/Coolify. Coolify lo crea y puede prefijar su nombre para aislar el recurso. No crear un volumen externo manualmente ni configurar POSTGRES_VOLUME. Consultar Persistent Storage o Show Deployable Compose y mantener estables el recurso de Coolify y la clave pg_data entre redeploys.
- Si YA existen datos de un despliegue previo: inspeccionar primero el montaje real (`bash scripts/production/check-persistence.sh` o Docker inspect), respaldar y conservar el volumen original. Esta correccion no migra, renombra ni elimina volumenes. Un recurso nuevo puede crear otra base vacia: no interpretarlo como perdida de los datos anteriores. Para reutilizar deliberadamente un volumen externo existente, el operador debe configurar su nombre literal validado o `${POSTGRES_VOLUME:-nombre_valido}` en una adaptacion revisada, nunca la expresion `:?` en el nombre externo. No aplicar esa alternativa automaticamente.
- La red externa `coolify` normalmente existe. Confirmar con `docker network inspect coolify` y ajustar COOLIFY_NETWORK si la instalacion utiliza otra. El Compose no fija nombres de contenedores ni nombres de proyecto.
- Configurar dominio SOLO para `gateway-service`, URL `https://api.mateovghost.com`, puerto interno **8080**, y `admin-web`, URL `https://app.mateovghost.com`, puerto interno **8080**. No asignar dominio ni public port a PostGIS o JVM internas. Revisar el Compose generado por Coolify: no agregar puertos ni conectar componentes internos al proxy. No activar conexion global de todas las redes.
- Mantener automatic deploy apagado. Desplegar despues de revisar imagenes, secretos, backups y DNS. Primer arranque puede tardar varios minutos; healthchecks tienen 120 segundos de gracia. Asegurar espacio para imagenes y backup antes de actualizar.

Comandos equivalentes en la VPS, una vez autorizados y con Docker/Coolify ya configurados:

```bash
cp .env.production.example .env.production
chmod 600 .env.production
# Completar todos los valores y confirmar IMAGE_TAG existente en GHCR.
docker compose --env-file .env.production -f compose.prod.yaml config --quiet
docker compose --env-file .env.production -f compose.prod.yaml pull
docker compose --env-file .env.production -f compose.prod.yaml up -d --no-build --wait --wait-timeout 300
docker compose --env-file .env.production -f compose.prod.yaml ps
docker compose --env-file .env.production -f compose.prod.yaml logs --tail 100 gateway-service logistica-service
```

Alternativa desde fuente: `docker compose --env-file .env.production -f compose.prod.yaml -f compose.prod.build.yaml build` y luego `up -d --no-build`. Evitar compilar todas las JVM en paralelo en la VPS. El camino recomendado es GHCR. Al cambiar dominios del frontend, reconstruir la imagen con los argumentos API_BASE_URL, WEB_BASE_URL y WS_BASE_URL antes de publicarla.

## Cloudflare y firewall (operador, no aplicado)

Registros A `api`, `app`, `deploy` -> `2.24.71.200`; no agregar AAAA sin IPv6 real. El dominio de Coolify es `https://deploy.mateovghost.com`. Inicialmente usar DNS only cuando haga falta emitir/verificar Let's Encrypt en Coolify; validar HTTPS directo y luego activar proxy segun la configuracion elegida. SSL/TLS **Full (strict)**; nunca Flexible. Mantener WebSockets habilitado. Excluir `/api/*`, `/ws-*`, Authorization y respuestas privadas de reglas Cache Everything; no cachear login, datos ni errores. No imponer desafios JavaScript a llamadas de Android. Proteger el panel deploy con MFA y restriccion de acceso/IP o Cloudflare Access configurado para operadores, sin aplicar ese login interactivo a la API movil.

Puertos de entrada: 22 restringido a administracion; 80 y 443 para Traefik/certificados. Los puertos administrativos temporales de Coolify deben cerrarse tras validar acceso por dominio, segun su version. No abrir 5432/5433 ni 8081-8086. Confirmar tanto UFW como reglas Docker: publicar un puerto Docker puede eludir reglas UFW. No se modifico firewall ni DNS desde este trabajo.

## Verificacion y monitorizacion

- `https://api.mateovghost.com/actuator/health`, `/actuator/health/readiness`, `/platform-info`; nunca exponer detalles ni otros actuators.
- Autenticacion `/api/v1/auth/login`, GET `/api/v1/auth/me`; probar 401 sin token, 403 de rol y cambio de password temporal.
- Probar preflight desde app.mateovghost.com y rechazo desde otro origen, Android sin Origin y WSS con CONNECT autenticado. Preservar endpoints en [integracion](FRONTEND_INTEGRATION.md).
- Probar pedidos -> preparacion -> entrega, cancelaciones/retazos y rutas con cuentas ficticias. No realizar estas pruebas contra datos reales.
- `docker stats --no-stream`, `docker compose ... ps`, `docker inspect` para Health/RestartCount/OOMKilled. Compose no reinicia por marcar unhealthy: restart unless-stopped actua si el proceso sale. La caida temporal de una dependencia no debe matar todas las JVM.
- Uptime Kuma se puede instalar posteriormente fuera de AlumVid para comprobar HTTPS y avisar; no se incluye en este Compose. Readiness incluye dependencias por servicio; liveness de Actuator solo verifica el proceso. No usar readiness para un bucle externo de reinicio.

## Backup, restauracion y persistencia

```bash
bash scripts/production/backup.sh /ruta/privada/backups
bash scripts/production/verify-backup.sh /ruta/privada/backups/archivo.dump
bash scripts/production/check-persistence.sh
```

Los scripts usan PRODUCTION_ENV_FILE si no se emplea `.env.production`. En Coolify exportar tambien PRODUCTION_PROJECT_NAME con el proyecto Compose real (consultar la etiqueta com.docker.compose.project de sus contenedores); no asumir que sea el nombre de la carpeta. Estos parametros solo seleccionan el stack y no crean ni renombran recursos. Backup custom pg_dump + SHA256 + lectura de tabla del archivo. Un checksum no demuestra que pueda restaurarse: ensayar regularmente en PostGIS 16 aislado, restaurar con pg_restore --no-owner --exit-on-error --single-transaction, comprobar tablas/PostGIS y flujos, y registrar resultados. Copiar respaldos cifrados fuera de la VPS (otro proveedor/almacen autorizado); guardar llave de cifrado por separado, rotar retencion y probar descarga. No se instalo cron ni almacenamiento externo. Definir frecuencia y RPO/RTO antes de empleados.

Para recuperacion real: detener escrituras/aplicaciones; obtener backup fresco; ejecutar `bash scripts/production/restore.sh archivo.dump`. El script exige escribir **RESTORE ALUMVID**, verifica archivo y reemplaza objetos usando una transaccion. Nunca ejecutar sin comprender la perdida de cambios posteriores al backup. No borra volumen. No usar `docker compose down -v`, volume prune ni create-drop.

Actualizar: backup -> tag SHA probado -> editar IMAGE_TAG en Coolify -> pull/redeploy -> health/CORS/login/WSS -> revisar recursos. Rollback: seleccionar el tag anterior completo, mantener volumen y validar compatibilidad. **Retroceder imagen no revierte migraciones**; si una migracion es incompatible, aplicar correccion hacia adelante o restauracion ensayada con aprobacion. No editar checksums de migraciones publicadas. La migracion V2 agrega idempotentemente las columnas comerciales que antes generaba Hibernate y amplia direccion_texto sin borrar datos. La migracion V1 de logistica es idempotente; baseline-on-migrate=0 permite adoptarla en esquema existente y despues Hibernate validate falla si hay incompatibilidades.

## Android y firma

No se modifica infraestructura desktop. Configuracion compartida: [variables](ENVIRONMENT_VARIABLES.md).

```powershell
. .\scripts\mobile-env.ps1
cd alumvid_mobile
flutter pub get
flutter analyze
flutter test
# APK de desarrollo local; HTTP solo en debug:
flutter build apk --debug
# Desarrollo apuntando al servidor publico:
flutter build apk --debug --dart-define=API_BASE_URL=https://api.mateovghost.com --dart-define=WEB_BASE_URL=https://app.mateovghost.com --dart-define=WS_BASE_URL=wss://api.mateovghost.com
# Produccion: requiere android/key.properties y keystore privada propia.
flutter build apk --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.mateovghost.com --dart-define=WEB_BASE_URL=https://app.mateovghost.com --dart-define=WS_BASE_URL=wss://api.mateovghost.com
flutter build appbundle --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.mateovghost.com --dart-define=WEB_BASE_URL=https://app.mateovghost.com --dart-define=WS_BASE_URL=wss://api.mateovghost.com
```

Copiar `android/key.properties.example` a `android/key.properties` y completar storeFile, storePassword, keyAlias, keyPassword con una clave del propietario. No se genero keystore. Respaldarla de forma segura; no perderla ni subirla a Git. Release falla explicitamente si falta esta configuracion, nunca usa debug signing. HTTP esta prohibido en el manifest release y en validacion Dart; debug mantiene 10.0.2.2 y LAN. No se deshabilita TLS. No es posible declarar una APK firmada de produccion validada sin esa clave.

Claves cliente de Maps, si se usan, deben restringirse a paquete `com.alumvid.mobile` y SHA de firma Android o dominio web; usar una clave backend separada con APIs/IP de VPS restringidas. La geolocalizacion actual solicita permisos en primer plano; no se promete seguimiento Android fiable con app cerrada: validar politica/permisos de segundo plano en un telefono real antes de operacion.

Referencias oficiales: [Coolify Compose](https://coolify.io/docs/applications/builds/docker-compose), [redes](https://coolify.io/docs/core/networking-in-coolify), [STOMP con token](https://docs.spring.io/spring-framework/reference/web/websocket/stomp/authentication-token-based.html), [firma Android](https://docs.flutter.dev/deployment/android), [Cloudflare Full strict](https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/).

Para desarrollo web directo, scripts/iniciar-admin.ps1 usa puerto 7357 incluido en CORS local. Si cambia el puerto/origen local, configurar CORS_ALLOWED_ORIGINS; nunca usar wildcard en produccion. El nginx de desarrollo elimina Origin solo en su proxy de mismo origen; el servidor estatico de produccion no tiene ese proxy.


## Correccion de importacion de almacenamiento en Coolify

La expresion anterior `name: ${POSTGRES_VOLUME:?Required existing persistent volume}` bajo un volumen externo era valida para Docker Compose, pero incompatible con el validador de seguridad de nombres de Coolify. El Compose ahora declara `volumes: {pg_data: {}}` y conserva el montaje PostgreSQL `/var/lib/postgresql/data`, PostGIS 16-3.4 e init.sql de solo lectura. No cambian los servicios ni la logica de negocio.

La unica red externa es edge, con `${COOLIFY_NETWORK:-coolify}`: tiene el formato permitido y debe existir en el servidor Coolify. private/egress son redes del proyecto, no externas. Las expresiones `:?` de DB_PASSWORD, JWT_SECRET y demas valores requeridos se mantienen: la incompatibilidad era del nombre del recurso externo, no de las validaciones de secretos.

En Coolify seleccionar /compose.prod.yaml, volver a cargar el Compose desde esta rama despues de publicar el commit y revisar Persistent Storage antes de Deploy. Esta correccion solo se comprometio localmente si no se autorizo push. init.sql debe estar disponible en el checkout de la raiz; solo se ejecuta al inicializar una base vacia, no vuelve a crear ni reinicia datos en un volumen existente.

`python scripts/production/validate-compose.py` valida ambos modos con valores ficticios, nombres externos sin interpolar y rechazo individual de secretos faltantes. No crea ni elimina volumenes. La carga efectiva en la version instalada de Coolify y el despliegue externo quedan a cargo del operador.


## Activar GitHub Actions desde esta rama

Los workflows estan en `.github/workflows/`. La publicacion responde a push de `feat/production-deployment`, sin necesidad de merge a main. El boton de workflow_dispatch puede no aparecer mientras el workflow no este en la rama predeterminada; el evento push evita depender de ese boton. Ver [eventos de GitHub](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows).

```powershell
git push origin feat/production-deployment
# Tag exacto del commit publicado:
$sha = git rev-parse HEAD
Write-Output "IMAGE_TAG=sha-$sha"
```

Esperar a que las ocho entradas de la matriz terminen correctamente; despues poner ese IMAGE_TAG comun en Coolify. Un push no significa que las imagenes ya esten disponibles. No usar el tag de un commit posterior sin esperar a su propia publicacion. El SHA identifica la version; no se publica latest. No reutilizar un SHA para otro codigo/configuracion; para una version nueva hacer un commit nuevo. GHCR no impone por si solo una politica general de tags inmutables: no sobrescribir manualmente esos tags. Cada imagen lleva tambien la etiqueta OCI de revision/source.

Registro comun: `ghcr.io/yvghost/alumvid-backend`. Componentes: usuarios-service, inventario-service, retazos-service, pedidos-service, ubicaciones-service, logistica-service, gateway-service, admin-web. Publicacion con GITHUB_TOKEN: contents:read y packages:write solo en el job de imagenes; no se necesita un PAT ni secretos de la VPS. Si Actions esta deshabilitado o una politica de la organizacion impide publicar paquetes, habilitarlo/revisar permisos en GitHub. Los paquetes privados requieren acceso de lectura de GHCR en Coolify.

Frontend push: API_BASE_URL=https://api.mateovghost.com, WEB_BASE_URL=https://app.mateovghost.com, WS_BASE_URL=wss://api.mateovghost.com. El target Docker production aplica APP_ENV=production. Solo son direcciones publicas; no se leen .env ni docs/.env.production en el workflow. Revisar el workflow y su resumen en https://github.com/YVghost/alumvid-backend/actions. No se usan runners self-hosted, SSH, webhooks de deploy ni llamadas a Coolify.


## Incidente PostGIS con tipos cualificados

Si logistica falla con `"logistica"."geometry"` y Hibernate validate, seguir [diagnostico, V3 y actualizacion sin mover datos](POSTGIS_FIX.md). PostGIS existente puede permanecer en logistica; no moverlo ni borrar pg_data.
