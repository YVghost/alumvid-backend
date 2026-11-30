# Integracion del frontend existente

El frontend SI existe en `alumvid_admin_web`: Flutter web, `pubspec.yaml` y lockfile versionados. No se inventa otra aplicacion ni se modifica el antiguo desktop. Produccion usa Dockerfile target production, nginx no root, SPA fallback y healthz, puerto 8080. Desarrollo mantiene target development, puerto 80 y proxy de mismo origen. Android reutiliza modulos del paquete web por dependencia path: coordinar cambios compartidos y ejecutar ambas suites.

Build web: `flutter build web --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.mateovghost.com --dart-define=WEB_BASE_URL=https://app.mateovghost.com --dart-define=WS_BASE_URL=wss://api.mateovghost.com`. Estos valores son publicos; ninguna clave backend debe aparecer en el bundle. En Coolify/GHCR se configuran como build args; no variables runtime de nginx. Cambiar origen requiere rebuild.

| Contrato conservado | Uso |
|---|---|
| POST /api/v1/auth/login (alias /api/auth/login) | Identificacion/correo y password; token, roles, mustChangePassword |
| GET /api/v1/auth/me | Sesion actual; Authorization: Bearer TOKEN |
| POST /api/v1/auth/logout | Revocacion de sesion |
| /api/v1/admin/** y /api/admin/** | Usuarios y roles, solo administracion |
| /api/products/** y /api/inventario/** | Catalogo/stock/movimientos segun roles |
| /api/retazos/** | Piezas y medidas; vidrio cm, aluminio m |
| /api/pedidos/** | Clientes, pedidos, reservas, preparacion, entregas |
| /api/ubicaciones/** | Espacios y stock por posicion |
| /api/v1/logistica/** | Rutas, choferes, despachos y telemetria HTTP |
| /platform-info | Identificacion publica de gateway, sin token |
| /ws-logistica y /ws-logistica/websocket | STOMP por WSS del gateway, no puerto publico 8083 |

Todas las llamadas protegidas usan Bearer; no cookies cross-site. CORS autoriza origen exacto https://app.mateovghost.com, OPTIONS y Authorization/Content-Type. 401 requiere reautenticacion; 403 indica permisos insuficientes, no volver a intentar con identidad ampliada. Solo ADMINISTRADOR entra al panel web; mobile filtra modulos por roles y backend vuelve a comprobarlos.

STOMP CONNECT debe incluir `Authorization:Bearer TOKEN` como cabecera de frame, no parametro URL. Monitoreo `/topic/choferes-activos`, `/topic/tablero-actualizado` y `/topic/despachos/ID/ubicacion` restringido al administrador. Chofer puede suscribir su canal `/topic/choferes/ID/sesion-revocada`; la difusion de revocacion existente se conserva. SEND telemetria solo a `/app/telemetria/enviar`, con sesion y propiedad de despacho; no publicar directo a topics. El cliente deriva WSS del origen HTTPS o WS_BASE_URL. No reescribe 8080 a 8083. El proxy conserva Upgrade/Connection; no hacer cache ni imponer desafios de navegador.

No se afirma conectividad con dominios reales hasta completar DNS/HTTPS y desplegar con autorizacion. Las pruebas locales utilizan datos ficticios y TLS se valida aparte en el servidor.
