# Auditoria de seguridad de preparacion

Se preservan roles, contrasenas BCrypt, sesiones JWT asociadas a registros SHA-256 en usuarios.auth_session y revocacion mediante usuarios-service. Los servicios de negocio siguen autenticando al usuario; la red privada no sustituye autorizacion. El gateway no inventa roles ni confia en cabeceras de identidad del cliente. No se cambia el contrato JWT ni se elimina el fallback de sesiones existentes.

Cambios: CORS exacto y deduplicado con Spring MVC; preflight autorizado sin consultar backend y 403 para origen ajeno; sin cookies ni Allow-Credentials. HTTPS/WSS para clientes; CONNECT STOMP con Bearer y autorizacion por destinos/propiedad de despacho. Se impide SEND directo a topics del broker, suscripcion ajena y telemetria con coordenadas invalidas. El socket puede abrirse antes de CONNECT, pero no suscribirse ni enviar datos anonimamente. Limitar conexiones/requests en el proxy si hay abuso; no habilitar desafios interactivos para la APK.

Perfiles prod obligan secretos externos y ocultan mensajes/stacktraces de Spring; errores inesperados de usuarios ya no retornan excepciones internas. Solo health de Actuator se expone, sin detalles. CORS no protege la APK ni reemplaza autenticacion. Las JVM corren no root con cap_drop ALL/no-new-privileges. No hay puertos internos publicados. PostgreSQL solo en red privada.

Tokens Android se guardan mediante FlutterSecureStorage (almacen protegido del SO), migrando claves antiguas desde SharedPreferences y eliminandolas alli. La instantanea de usuario ya no contiene token/accessToken. En web se usa sessionStorage, no almacenamiento persistente; cerrar pestana requiere nuevo login. Un token accesible a JavaScript sigue expuesto a XSS: evitar HTML arbitrario, restringir scripts y evaluar CSP con Flutter/tiles antes de imponerla. 401 limpia sesion en el cliente compartido; 403 presenta el rechazo y conserva la sesion. Release Android prohibe HTTP, desactiva backup de app y exige firma privada del propietario. No hay trust-all ni certificados omitidos.

## Secretos publicados anteriormente

Inspeccion de 646 blobs candidatos de texto en referencias locales/remotas conocidas, con patrones Google/GitHub/Telegram/PEM, sin imprimir valores. Se encontraron claves Google en blobs historicos; no en los archivos actuales inspeccionados. Rutas afectadas:

- admin-dashboard/index.html y src/main/resources/static/index.html.
- alumvid_admin_desktop/lib/services/location_search_service.dart.
- alumvid_mobile/android/app/src/main/AndroidManifest.xml y glassflow_mobile/android/app/src/main/AndroidManifest.xml.
- compose.yaml.
- services/logistica-service/src/main/resources/application.properties y logistica-service/src/main/resources/application.properties.

Rotar/revocar las claves historicas en Google Cloud, revisar cuotas/facturacion y crear claves separadas backend/Android/web con restricciones. No basta borrar una clave del ultimo commit: permanece en el historial. No se reescribio historial ni se revocaron claves automaticamente. Los valores predeterminados de DB/master/JWT de desarrollo son publicos y nunca deben reutilizarse. Generar todos nuevos para prod. GitHub y Telegram compartidos anteriormente fuera del repositorio tambien deberian rotarse si siguen vigentes; esta revision no prueba que no hayan sido usados. No se reproducen valores.

El escaneo por patrones no es una auditoria completa de binarios Office, todos los forks o secretos de forma arbitraria. Revisar tambien GitHub secret scanning y proveedores. Los archivos privados del operador permanecen ignorados. No se copiaron secretos a imagenes, build args, workflows ni documentos.

## Riesgos y pendientes

- CRITICO antes de despliegue seguro: rotar claves expuestas vigentes, generar secretos de produccion y verificar DNS/TLS/proxy/firewall reales. No se ha accedido a la VPS.
- ALTO antes de empleados: configurar y custodiar firma Android; restauracion completa desde backup fuera de VPS; UAT de roles/pedidos/rutas y telefono real; confirmar comportamiento de GPS en segundo plano. La app actual no implementa un servicio Android fiable con aplicacion cerrada.
- ALTO: seleccionar y publicar imagenes probadas en GHCR y configurar credenciales read-only en Coolify. Verificar alertas de disco/RAM/reinicios y capacidad real con Coolify en 8 GiB.
- MEDIO: usuario DB de bootstrap actualmente comparte privilegios entre servicios por SQL acoplado a varios esquemas. Disenar roles de minimo privilegio sin romper consultas ni migraciones; no se hizo una separacion destructiva.
- MEDIO: una suscripcion STOMP ya abierta puede recibir eventos hasta desconectar si no vuelve a emitir frames; se revalida la sesion al conectar y en comandos, pero falta un gestor central de expiracion/cierre de sockets ya suscritos. Evaluar limite de duracion/revocacion activa antes de ampliar monitoreo.
- MEDIO: actualizar parches de Boot/imagenes tras revisar vulnerabilidades con Dependabot/escaneo; no se cambiaron versiones mayores ni se afirma ausencia de CVE.
- BAJO: aplicar CSP ajustada y verificar recovery/recursos de forma periodica.

Limites actuales: multipart 20 MB por archivo/25 MB por solicitud; estos limites no sustituyen un limite total de cuerpo JSON. Antes de abrir al trafico publico revisar un limite de 25 MB y de conexiones en el proxy Coolify/Traefik, especialmente para fotos base64, y probar POD real. No se modifico el proxy externo automaticamente. Revisar trusted forwarding de Traefik para Cloudflare y no confiar en cabeceras X-Forwarded-For de clientes arbitrarios.
