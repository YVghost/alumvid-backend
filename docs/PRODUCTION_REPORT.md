# Informe tecnico de preparacion de produccion — 2026-11-30

## Resumen ejecutivo

Implementado exclusivamente en feat/production-deployment desde main actualizado 260aea7. El estado inicial estaba limpio; no se perdieron cambios del desarrollador. No hubo push, merge, acceso SSH ni cambios en VPS, Cloudflare o Coolify. El repositorio queda preparado para revision y primer despliegue autorizado; no se certifica produccion real antes de los pendientes externos.

Se conservaron siete servicios Spring Boot y sus contratos, PostgreSQL/PostGIS y el frontend web ya existente. Se creo Compose independiente para imagenes precompiladas, alternativa desde fuente, perfiles prod, CORS estricto, relay WSS en gateway, autorizacion STOMP, tokens seguros, firma Android externa, workflows GHCR por push/manual y backups/restauracion verificables. La funcionalidad local conserva sus archivos Compose; se fija target development para el Dockerfile web y puerto de desarrollo 7357 para CORS.

## Arquitectura y hallazgos

Java 21, Boot 3.4.3, Cloud 2024.0.0, Gateway MVC; no WebFlux ni un segundo gateway. Usuarios 8081, inventario 8082, logistica 8083, retazos 8084, pedidos 8085, ubicaciones 8086, gateway 8080. PostgreSQL 16/PostGIS 3.4. La web Flutter SI existe en alumvid_admin_web; Android comparte sus modulos por dependencia path. No se preparo desktop.

Problemas corregidos: CORS reflejaba cualquier Origin y habilitaba credenciales; WebSocket anonimo podia leer/publicar telemetria; clientes reescribian el puerto WS a 8083; secretos de desarrollo tenian defaults; no habia perfil prod, readiness ni limites de recursos; Hibernate generaba campos comerciales fuera de migraciones; faltaba orden de arranque entre esquemas; tokens se persistian en preferencias simples; release permitia HTTP y utilizaba firma debug; usuarios devolvia mensajes de excepciones internas.

Las pruebas del stack descubrieron dos problemas reales y se corrigieron antes de darlo por validado: dependencias de migracion inventario -> retazos -> pedidos -> ubicaciones; columnas comerciales de logistica que solo habia creado Hibernate. Ahora V2 agrega cuatro campos idempotentemente y amplia direccion_texto, sin eliminar datos. Gateway prioriza handlers WS antes del RouterFunction MVC y retransmite Upgrade dentro de su proceso. Se mantuvieron las APIs REST, roles y flujo de negocio.

Se mantuvieron defaults solo para desarrollo; prod tiene valores obligatorios y validacion de configuracion. El alias de API_HOST se conserva, mientras API_BASE_URL/WEB_BASE_URL/WS_BASE_URL sirven para produccion. HTTP esta permitido solo en Android debug; los ejemplos de localhost/IP privada de healthchecks y red Docker no se reemplazaron indiscriminadamente.

## Decisiones y limites

- Infraestructura: 9 contenedores (7 JVM, DB y web). Traefik/Coolify/Cloudflare existentes no se incorporan al Compose.
- Compose usa volumen persistente pg_data administrado por Coolify y redes privadas; no publica puertos. Solo gateway/web estan en edge. La salida de Google se limita a red egress de logistica. No se aplica firewall automaticamente.
- JVM: heap 256 MiB en servicios comunes y 384 en logistica; memoria nativa/metaspace/thread pool acotados. Los limites de contenedor dejan margen al SO y Coolify. No se fijan CPU excesivamente bajas.
- DB: conserva Flyway existente; logistica adopta Flyway solo en prod y usa validate; no create-drop. Desarrollo conserva su comportamiento anterior.
- GHCR: construccion/publicacion por push de la rama feat/production-deployment, con ejecucion manual opcional; conjunto completo con tags SHA para que un despliegue no mezcle imagenes faltantes o versiones. CI de PR prueba sin permisos de publicar. Cache y concurrencia 2; sin despliegue automatico.
- Tokens: FlutterSecureStorage 11.2.0 en nativo, sessionStorage en navegador. Nueva dependencia compatible con geolocator/Win32 actuales; no se migraron frameworks ni versiones mayores existentes. Se elimina token de snapshots de usuario.
- La firma release de Android exige key.properties/keystore externa. No se generaron ni publicaron claves. El APK entregado aqui es DEBUG de pruebas, no una release de empleados.

## Variables y secretos del operador

Ver [tabla completa](ENVIRONMENT_VARIABLES.md). Configurar en Coolify DB_NAME, DB_USER, DB_PASSWORD, JWT_SECRET, JWT_EXPIRATION_HOURS, MASTER_IDENTIFICATION, MASTER_NAME, MASTER_PASSWORD, GOOGLE_MAPS_API_KEY, CORS_ALLOWED_ORIGINS, IMAGE_REGISTRY, IMAGE_TAG y COOLIFY_NETWORK. Internamente los hostnames/puertos y SPRING_PROFILES_ACTIVE=prod quedan fijados por el Compose. Dominios Flutter son build args publicos, nunca secretos DB/JWT.

Rotar claves Google historicas vigentes antes de desplegar; se encontraron coincidencias en 17 blobs historicos de 646 candidatos examinados, no 17 claves necesariamente distintas. No se reproducen valores. Generar secretos DB/master/JWT nuevos; no reutilizar defaults o credenciales de demo. El informe [SECURITY](SECURITY.md) enumera rutas, limites del escaneo y recomendaciones sobre otros tokens compartidos fuera de Git.

## Pruebas realmente ejecutadas

| Verificacion | Resultado |
|---|---|
| Maven package, 7 modulos, Java 21, BD QA aislada | 121 pruebas: 120 aprobadas, 1 Google opcional omitida, 0 fallos |
| Gateway CORS | 5 pruebas: preflight, origen ajeno, deduplicacion, cliente nativo, wildcard |
| Autorizacion STOMP | 3 pruebas incluidas en logistica: anonimo, roles/destinos y canal propio |
| Flutter analyze web y movil | 0 incidencias en ambos |
| Flutter test web | 23 aprobadas |
| Flutter test movil | 19 aprobadas, 2 escenarios opcionales de servidor omitidos |
| Endpoints con dart-define real API/WS | 3 pruebas adicionales aprobadas |
| flutter pub get | Correcto en ambos paquetes y lockfiles actualizados |
| Build web release | Correcto con dominios HTTPS/WSS de produccion |
| Docker build de 7 servicios + web | 8 imagenes construidas localmente; sin push |
| Arranque de stack con perfiles prod | 8 servicios backend/DB saludables, limites aplicados, volumen aislado |
| Smoke real loopback | 19 comprobaciones aprobadas: health/readiness, 401, login, CORS, APIs protegidas, STOMP anonimo rechazado y autenticado aceptado via gateway |
| Persistencia | Marcador QA conservado despues de reiniciar PostGIS |
| Recuperacion | Dump completo restaurado en otra base QA y marcador verificado |
| Scripts reales backup/verify/restore | Ejecutados contra PostGIS QA; confirmacion incorrecta cancela y confirmacion explicita restaura |
| Bash scripts | Sintaxis comprobada dentro de Linux; LF forzado |
| Contenedor web | Health, index, fallback SPA y usuario no root comprobados |
| Config Compose prod/desde fuente/local | Validaciones correctas; puertos internos cerrados y secretos obligatorios comprobados |
| Arranque prod sin configuracion obligatoria | Rechazado explicitamente por la imagen; prueba negativa esperada |
| Build APK debug final | Correcto, build 20261130, ARM32/ARM64/x86_64; apunta al dominio previsto |
| Build APK release | NO generado: fallo explicito por falta de keystore/key.properties del propietario |
| Workflows | YAML validado y pasos principales ejecutados localmente; no ejecutados en GitHub |
| Secretos/ignores/diff | Sin valores reales nuevos en archivos preparados; secretos, APK y backups ignorados; diff --check correcto |

La primera ejecucion de Maven sin variables de test fallo por autenticar contra la base local; no se realizaron escrituras. Se sustituyo por una base efimera aislada y se repitio con exito. Los intentos de smoke que revelaron migraciones incompletas se corrigieron y repitieron; no se presentan como aprobados. Todas las escrituras fueron en bases QA. Se retiraron contenedores, redes y volumenes temporales propios; no se tocaron los volumenes de desarrollo.

Resultados resumidos reproducibles: suites Maven del repositorio; scripts/production/validate-compose.py; flutter analyze/test; comandos de DEPLOYMENT. Logs y detalles temporales se conservaron en .cache ignorado. Los SDK existentes emitieron avisos de futuras versiones de Gradle/AGP/Kotlin, sin impedir debug; no se actualizaron mayores sin necesidad. El Dockerfile web local conserva su argumento cliente Google, que activa una advertencia de BuildKit: no pasar alli una clave backend; el target prod probado no recibio claves.

## Recursos iniciales

| Componente | Limite inicial |
|---|---:|
| Gateway / usuarios / inventario / retazos / pedidos / ubicaciones | 512 MiB cada uno |
| Logistica | 768 MiB |
| PostgreSQL/PostGIS | 1 GiB, shared_buffers=128 MiB, max_connections=60 |
| Web estatica | 128 MiB |
| Total limites de contenedores | 4,875 GiB |

Quedan unos 3,125 GiB nominales de 8 GiB para SO, Coolify, Traefik y margen; confirmar consumo real. Pool inicial 4 por servicio de BD, 24 conexiones, minimo idle 1. En el smoke local, backend+PostGIS consumieron unos 1,32 GiB en reposo (no incluye web/Coolify/SO). Esto NO es prueba de carga ni garantiza capacidad en la KVM 2. Medir RSS, OOMKilled, reinicios y p95 con usuarios reales antes de ajustar. Construir en GHCR evita picos Maven en la VPS. Logs rotan 10 MB x3 por contenedor; controlar disco/imagenes y retencion de backups sin volume prune.

## Despliegue, clientes, actualizacion y rollback

La guia [DEPLOYMENT](DEPLOYMENT.md) contiene comandos exactos de Compose/Coolify, GHCR, DNS/Full strict, puertos, backup/restauracion, APK/AAB, verificacion y rollback. [FRONTEND_INTEGRATION](FRONTEND_INTEGRATION.md) describe framework, URLs, rutas, Bearer, 401/403, STOMP y Docker targets. No es necesario inventar otro frontend.

Actualizar: backup verificado -> publicar conjunto SHA probado -> cambiar IMAGE_TAG -> pull/redeploy -> verificar health/login/CORS/WSS/flujo -> revisar recursos. Rollback: conjunto SHA anterior y mismo volumen, siempre revisar compatibilidad de migraciones. No se revierte BD automaticamente. No hacer down -v ni limpiar volumenes.

APK de prueba separado: entrega-pruebas/android/AlumVid-Hostinger-debug.apk. El paquete previo no se reemplazo. Metadata SHA256 junto al APK, ambos ignorados. El servidor publico no se probo: esta tarea no desplego la VPS ni modifico DNS.

## Pendientes clasificados

CRITICO: secretos definitivos/rotacion de claves, revision DNS/TLS/Cloudflare/firewall, red/volumen real y publicacion/seleccion de imagenes antes de desplegar. Nada externo fue autorizado para aplicar en este pedido.

ALTO: firma Android privada y build release/AAB; UAT de empleados y telefono real, POD/GPS en segundo plano; recuperar backup fuera de VPS, RPO/RTO; medir capacidad de Coolify/host. Revisar limite de cuerpo JSON/conexiones y trusted forwarding en Traefik: el limite multipart no limita por si solo todo el JSON.

MEDIO: cierre activo/expiracion de sockets ya suscritos, roles DB mas finos sin romper consultas acopladas, parcheo/escaneo de dependencias e imagenes, alertas de disponibilidad/recursos. BAJO: CSP ajustada a Flutter y ejercicios regulares de recuperacion. Ver [checklist](PRODUCTION_CHECKLIST.md).

## Archivos y Git

No se hizo push ni merge. main permanece en 260aea7. Se organizan commits locales de backend, clientes e infraestructura/documentacion; consultar `git log -3 --oneline`. El estado final se verifica con `git status --short`; los binarios y credenciales privadas quedan fuera del historial.

Archivos nuevos preparados:

- `.env.production.example`
- `.github/workflows/production-ci.yml`
- `.github/workflows/production-images.yml`
- `alumvid_admin_web/lib/shared/endpoint_config.dart`
- `alumvid_admin_web/lib/shared/token_storage.dart`
- `alumvid_admin_web/lib/shared/token_storage_native.dart`
- `alumvid_admin_web/lib/shared/token_storage_web.dart`
- `alumvid_admin_web/nginx/production.conf`
- `alumvid_admin_web/test/endpoint_config_test.dart`
- `alumvid_admin_web/test/flutter_test_config.dart`
- `alumvid_mobile/android/key.properties.example`
- `alumvid_mobile/test/flutter_test_config.dart`
- `compose.prod.build.yaml`
- `compose.prod.yaml`
- `docs/DEPLOYMENT.md`
- `docs/ENVIRONMENT_VARIABLES.md`
- `docs/FRONTEND_INTEGRATION.md`
- `docs/PRODUCTION_CHECKLIST.md`
- `docs/PRODUCTION_REPORT.md`
- `docs/SECURITY.md`
- `scripts/production/backup.sh`
- `scripts/production/check-persistence.sh`
- `scripts/production/common.sh`
- `scripts/production/restore.sh`
- `scripts/production/validate-compose.py`
- `scripts/production/verify-backup.sh`
- `services/gateway-service/src/main/java/com/alumvid/gateway/ProductionSettings.java`
- `services/gateway-service/src/main/java/com/alumvid/gateway/config/WebSocketRelay.java`
- `services/gateway-service/src/main/resources/application-prod.properties`
- `services/gateway-service/src/test/java/com/alumvid/gateway/config/CorsFilterTest.java`
- `services/inventario-service/src/main/java/com/alumvid/inventario/ProductionSettings.java`
- `services/inventario-service/src/main/resources/application-prod.properties`
- `services/logistica-service/src/main/java/com/alumvid/logistica/ProductionSettings.java`
- `services/logistica-service/src/main/java/com/alumvid/logistica/websocket/StompAuthorization.java`
- `services/logistica-service/src/main/resources/application-prod.properties`
- `services/logistica-service/src/main/resources/db/migration/V1__baseline_logistica.sql`
- `services/logistica-service/src/main/resources/db/migration/V2__commercial_manifest.sql`
- `services/logistica-service/src/test/java/com/alumvid/logistica/websocket/StompAuthorizationTest.java`
- `services/pedidos-service/src/main/java/com/alumvid/pedidos/ProductionSettings.java`
- `services/pedidos-service/src/main/resources/application-prod.properties`
- `services/retazos-service/src/main/java/com/alumvid/retazos/ProductionSettings.java`
- `services/retazos-service/src/main/resources/application-prod.properties`
- `services/ubicaciones-service/src/main/java/com/alumvid/ubicaciones/ProductionSettings.java`
- `services/ubicaciones-service/src/main/resources/application-prod.properties`
- `services/usuarios-service/src/main/java/com/alumvid/usuarios/ProductionSettings.java`
- `services/usuarios-service/src/main/resources/application-prod.properties`

Archivos existentes modificados:

- `.env.example`
- `.gitattributes`
- `.gitignore`
- `README.md`
- `alumvid_admin_web/.dockerignore`
- `alumvid_admin_web/Dockerfile`
- `alumvid_admin_web/lib/services/api_negocio.dart`
- `alumvid_admin_web/lib/services/api_service.dart`
- `alumvid_admin_web/lib/services/websocket_service.dart`
- `alumvid_admin_web/nginx/default.conf.template`
- `alumvid_admin_web/pubspec.lock`
- `alumvid_admin_web/pubspec.yaml`
- `alumvid_mobile/README.md`
- `alumvid_mobile/android/app/build.gradle.kts`
- `alumvid_mobile/android/app/src/debug/AndroidManifest.xml`
- `alumvid_mobile/android/app/src/main/AndroidManifest.xml`
- `alumvid_mobile/lib/core/sesion.dart`
- `alumvid_mobile/lib/screens/login_screen.dart`
- `alumvid_mobile/lib/services/api_service.dart`
- `alumvid_mobile/lib/services/websocket_mobile_service.dart`
- `alumvid_mobile/pubspec.lock`
- `alumvid_mobile/pubspec.yaml`
- `compose.yaml`
- `docker-compose.yml`
- `scripts/iniciar-admin.ps1`
- `services/gateway-service/.dockerignore`
- `services/gateway-service/Dockerfile`
- `services/gateway-service/pom.xml`
- `services/gateway-service/src/main/java/com/alumvid/gateway/config/CorsDeduplicatingFilter.java`
- `services/inventario-service/.dockerignore`
- `services/inventario-service/Dockerfile`
- `services/inventario-service/src/main/java/com/alumvid/inventario/InventorySecurity.java`
- `services/logistica-service/.dockerignore`
- `services/logistica-service/Dockerfile`
- `services/logistica-service/pom.xml`
- `services/logistica-service/src/main/java/com/alumvid/logistica/controller/LogisticaController.java`
- `services/logistica-service/src/main/java/com/alumvid/logistica/security/LogisticaSecurity.java`
- `services/logistica-service/src/main/java/com/alumvid/logistica/websocket/TelemetriaWebSocketController.java`
- `services/logistica-service/src/main/java/com/alumvid/logistica/websocket/WebSocketConfig.java`
- `services/logistica-service/src/main/resources/application.properties`
- `services/pedidos-service/.dockerignore`
- `services/pedidos-service/Dockerfile`
- `services/pedidos-service/src/main/java/com/alumvid/pedidos/PedidosSecurity.java`
- `services/retazos-service/.dockerignore`
- `services/retazos-service/Dockerfile`
- `services/retazos-service/src/main/java/com/alumvid/retazos/RetazosSecurity.java`
- `services/ubicaciones-service/.dockerignore`
- `services/ubicaciones-service/Dockerfile`
- `services/ubicaciones-service/src/main/java/com/alumvid/ubicaciones/UbicacionesSecurity.java`
- `services/usuarios-service/.dockerignore`
- `services/usuarios-service/Dockerfile`
- `services/usuarios-service/src/main/java/com/alumvid/usuarios/ApiError.java`
- `services/usuarios-service/src/main/java/com/alumvid/usuarios/Security.java`


## Correccion posterior: volumen administrado compatible con Coolify

El nombre externo `${POSTGRES_VOLUME:?Required existing persistent volume}` fue rechazado durante la importacion. Se sustituyo por `pg_data: {}`, sin nombre externo ni dependencia de un volumen precreado. El montaje de datos, init.sql y PostGIS no cambian. Se retiro POSTGRES_VOLUME de la plantilla y del archivo privado local, sin modificar secretos.

Backup y restore ya utilizan el servicio postgres-postgis y el proyecto real de Coolify, no el nombre fisico del volumen; siguen siendo compatibles. check-persistence ahora muestra el montaje real con Docker inspect (solo lectura). Se reviso la unica red externa: `${COOLIFY_NETWORK:-coolify}` usa sintaxis compatible. El validador local revisa nombres sin interpolar y mantiene comprobaciones de secretos obligatorios. Esta correccion no ejecuto migraciones ni elimino volumenes o datos; requiere publicar el commit y volver a cargar el Compose en Coolify para verificar su importacion real.


## Actualizacion posterior: publicacion GHCR por push

Se habilito push de feat/production-deployment para el workflow de ocho imagenes y verificacion final de publicacion, con runners GitHub ubuntu-latest y GITHUB_TOKEN de permisos contents:read/packages:write. Se mantienen ejecucion manual, tags SHA comunes, maximo dos builds simultaneos y ninguna accion de despliegue. Las URLs publicas del frontend tienen defaults para el evento push, donde no existen inputs manuales. Esta modificacion se valido localmente; la ejecucion/publicacion en GitHub solo ocurrira cuando el operador haga push. Los comentarios anteriores sobre publicacion exclusivamente manual describen la preparacion inicial y quedan sustituidos por esta politica de push autorizada.
