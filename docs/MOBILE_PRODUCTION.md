# AlumVid Android: produccion (2026-12-03)

## Configuracion y diagnostico

La app existente `alumvid_mobile` reutiliza modelos, permisos, modulos y APIs de
`alumvid_admin_web`. No se reemplaza su interfaz ni su identificador
`com.alumvid.mobile`.

En release el gateway queda fijado por `API_BASE_URL`. Una preferencia local
`api_base_url` o `server_host_custom` ya no puede sustituirlo. Gradle rechaza una
compilacion release sin dominio HTTPS; Dart tambien valida el origen antes de
restaurar la sesion. Se normalizan `/api/v1/` y barras finales. El descubrimiento
HTTP/LAN queda reservado al desarrollo. Las conexiones WebSocket derivan WSS
del gateway y en release no admiten otro host/puerto.

URLs locales encontradas: `http://10.0.2.2:8080/api/v1`,
`http://localhost:8080`, `http://<LAN>:8080/platform-info` y servidor guardado.
Se conservan para debug y quedan fuera de la seleccion release.
Servicios externos existentes de mapas: Google tiles, Google Places/Geocoding,
Photon, Nominatim y OSRM. Son proveedores cartograficos, no microservicios.
El cliente nunca les adjunta JWT. La APK se construye sin claves Google ni
archivos dart-define privados.

## Contratos revisados

Las rutas se contrastaron con `gateway-service/application.properties` y el
controlador de usuarios. No se han agregado endpoints ni refresh token.

| Funcion | Prefijo del gateway |
| --- | --- |
| Login, cambio de clave, logout y sesion | `/api/v1/auth` y `/api/auth` |
| Usuarios y choferes | `/api/v1/admin`, `/api/admin`, `/api/choferes` |
| Inventario | `/api/products`, `/api/inventario` |
| Retazos | `/api/retazos` |
| Pedidos y clientes | `/api/pedidos` |
| Ubicaciones | `/api/ubicaciones` |
| Logistica, rutas y despachos | `/api/v1/logistica`, `/api/logistica` |
| WebSocket | `/ws-logistica` |

El login mantiene identificacion y password compatibles con el controlador.
JWT permanece en el almacenamiento seguro nativo existente. Los dos nombres
locales de token corresponden a una misma sesion para los modulos compartidos.
401 invalida la sesion y devuelve al login; 403 conserva la sesion. No se guarda
la contrasena. No se desactiva TLS ni se agrega ningun secreto del backend.
Las coordenadas conservan campos latitud/longitud; OSRM recibe longitud,latitud;
el backend conserva Point(X=longitud,Y=latitud), SRID 4326.

## Transporte y rendimiento

Los clientes de negocio, autenticacion y logistica reutilizan `GatewayClient`
por zona de ejecucion, con timeout de 20 segundos para cabeceras y recepcion.
Los timeouts mas cortos existentes de operaciones concretas se conservan.
Los redirects autenticados no se siguen automaticamente. Los mensajes del
cliente de negocio cubren 400/401/403/404/409/422/429/500/502/503/504; un 5xx no
muestra detalles internos del servidor. No hay reintentos automaticos de
escrituras ni de lecturas: el usuario puede reintentar explicitamente. No se
cachea stock. Monitoreo evita solapar consultas; conserva el intervalo existente.
No se implementa cancelacion individual del transporte: las pantallas conservan
sus comprobaciones mounted y cancelacion de timers al salir. La lectura de una
respuesta expirada puede seguir en la capa de socket; no se reenvia la operacion.

## Construir e instalar

Desde la raiz, PowerShell:

```powershell
. ./scripts/mobile-env.ps1
cd alumvid_mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --release --build-number=20261203 --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://api.mateovghost.com
adb install -r ../entrega-pruebas/AlumVid-Hostinger-release.apk
```

La APK sin `--split-per-abi` es universal (ARM32, ARM64 y x86_64).
El build-number debe aumentar en cada actualizacion posterior (mayor que
20261203). Mantener applicationId y la misma keystore. Para desarrollo:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
# Telefono fisico: reemplazar por la IP LAN de la computadora, puerto 8080.
```

En release no se permite cambiar al servidor local. Usar una compilacion debug
para pruebas locales; no copiar secretos de .env a dart-define.

## Firma privada

La nueva firma fue solicitada expresamente; las instalaciones con una firma
anterior necesitan desinstalacion previa o utilizar otro dispositivo. No se
ha desinstalado ninguna app automaticamente. Desinstalar borra datos locales.

Archivos privados, excluidos de Git:
- `alumvid_mobile/android/keystores/alumvid-production.jks`
- `alumvid_mobile/android/key.properties`

Guardar ambos en un respaldo cifrado y separado del equipo. `key.properties`
contiene contrasenas y una ruta absoluta local: ajustar solo storeFile al mover
el proyecto. No incluir estos archivos en commits, capturas ni entregas publicas.
No generar otra firma para futuras actualizaciones. Para verificar una APK:

```powershell
& "$env:ANDROID_HOME/build-tools/36.0.0/apksigner.bat" verify --print-certs ../entrega-pruebas/AlumVid-Hostinger-release.apk
```

Google Maps nativo no es requerido por FlutterMap. Si se habilita una clave
cliente para Places/Geocoding, debe ser independiente de la privada del backend
y restringida segun las APIs y plataforma utilizadas. Una restriccion Android
no protege por si sola peticiones REST directas; revisar restricciones soportadas
antes de habilitarlas. No se ha incluido ninguna clave en esta compilacion.

## Resultados y limites

`flutter pub get` ejecutado en ambos proyectos. Analisis sin incidencias en
ambos. Movil: 23 pruebas aprobadas y 2 omitidas (integracion opcional sin entorno
real configurado). Paquete compartido: 23 pruebas aprobadas. Se verifican URLs,
restricciones de produccion, aislamiento de JWT, 401 frente a 403, no reintentos
de POST, mensajes HTTP, arranque widget, permisos por rol y modulos visuales.

El 3 de diciembre se consultaron por HTTPS, sin credenciales y sin escrituras:
`/actuator/health`, `/platform-info`, `/api/v1/auth/me`, `/api/products`.
Los cuatro devolvieron 403 desde este entorno. TLS no se desactivo. Esta prueba
no demuestra disponibilidad funcional: revisar acceso publico/proxy/WAF y logs
del gateway antes de distribuir. No se atribuye el 403 a un componente concreto
sin sus logs. No se probaron login real ni operaciones de escritura en produccion.

Pendiente validacion funcional autorizada con datos QA: login por rol, altas,
inventario, reservas, cortes, retiros, entregas, rutas, POD y revocacion remota.
Ubicacion real, camara, permisos denegados, perdida de red, consumo de bateria y
Google Maps requieren telefono fisico. No se garantiza seguimiento GPS con la
app cerrada. Gradle/AGP/Kotlin generan avisos de soporte futuro; no se actualizan
sus versiones mayores durante esta correccion.

No se modifica backend, Compose, Coolify, DNS ni datos de produccion. No se hace
push, merge ni publicacion en Play. Los APK se mantienen fuera del repositorio.

## Artefacto final verificado

- Ruta: `entrega-pruebas/AlumVid-Hostinger-release.apk`.
- Tamano: 60 275 318 bytes (57,48 MiB).
- SHA-256 APK: `32d5d27181217e4a4137c4043e7b872c89955dfaf9712d01de440b0c2b64eb0d`.
- Firma APK v2 verificada mediante apksigner; RSA 3072.
- SHA-256 certificado: `CF:1D:CB:A7:9E:31:81:5E:82:A5:A4:48:92:55:DC:C2:EF:76:E9:93:BC:63:97:0F:15:F3:67:5E:6E:97:A9:F1`.
- applicationId `com.alumvid.mobile`; versionName 1.0.0; versionCode 20261203.
- minSdk 24, targetSdk/compileSdk 36; ARM32, ARM64, x86_64.
- Dominio HTTPS de produccion confirmado dentro de libapp.so compilada.
- Compilacion release final: exit 0.
- Instalacion de actualizacion en emulador: `INSTALL_FAILED_UPDATE_INCOMPATIBLE`
  debido a la firma anterior. No se desinstalo ni borro informacion. Arranque de
  esta APK en emulador pendiente; las pruebas de arranque widget si pasaron.

En un telefono sin la app anterior, abrir el APK y autorizar la instalacion desde
esa fuente. Si ya existe una version con otra firma, respaldar la informacion
local y decidir su desinstalacion antes de instalar. Tras esa migracion, todas
las siguientes actualizaciones usan esta nueva clave y `adb install -r`.

Prueba negativa Gradle: assembleRelease sin dart-defines rechaza la compilacion
con el mensaje obligatorio de API_BASE_URL HTTPS (ejecutada y verificada).
