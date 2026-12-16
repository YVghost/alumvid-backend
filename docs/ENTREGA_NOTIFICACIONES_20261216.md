# Entrega 1.2.2-qa.1 / 20261216

Commit de codigo: `5d76802a5e7d256f9115cc0015e063015b3a8cc1`.
Rama: `feat/alumvid-v2-improvements`. Sin merge a main.

## Cambios incluidos

Se publican los cambios actuales de notificaciones, navegacion, dashboards y
reportes. Los informativos se retiran al revisarse; las acciones siguen hasta
resolverse y el seguimiento conserva una tarjeta por pedido/ruta. Las acciones
de Android incluyen aprobar/rechazar con motivo y aplicar cuando corresponda.
Con la app abierta tambien se utilizan avisos locales en la barra de Android.

La migracion V3 agrega tipo, asunto, accion, resolucion y la cola de retiradas;
elimina los avisos anteriormente revisados. No cambia usuarios, existencias,
pedidos ni otros datos comerciales. Hay respaldo completo previo en la VPS:
`/root/alumvid-notifications-20261216/before-notifications-v3.dump`.

## APK y trazabilidad

`entrega-pruebas/apks/1.2.2-qa.1+20261216/`:

- `AlumVid-production-release.apk`: https://api.mateovghost.com.
- `AlumVid-local-debug.apk`: emulador local, servidor configurable en el login.

Mismo paquete `com.alumvid.mobile`, misma firma anterior verificada.
Release SHA-256: `7ab0af7744b5dab8185ba08ed610d617b7502d35d26f0f8b31ff1f3c0fcbb8ba`.
Local SHA-256: `29ab538a371e9959a589eceab6b3d3824c30b56b8173e44217465b0c4fc409ef`.

Cada APK nueva tiene manifiesto con commit, version, servidor, fecha y hash.
Las siete APK anteriores se movieron a carpetas por version real, comprobando
sus hashes antes/despues. No se borraron ni sobrescribieron. El archivo contiene
nueve APK y un `index.json`; `historical-original-paths.json` registra las rutas
anteriores. El script de compilacion rechaza sobrescribir una entrega existente.
Las APK, manifiestos privados y credenciales se mantienen fuera de Git.

## Validacion local

- Backend: Notificaciones 7/7, Reportes 9/9.
- Web: 56 pruebas correctas. Android: 25 correctas, dos optativas omitidas.
- Analisis estatico limpio en web y Android.
- Compose de produccion valido; APK release y debug compiladas.
- Firma, version y receptor de acciones Android verificados en ambas APK.

## Despliegue

Desplegado y verificado en Coolify: `nevkszsesm0yhn5lemr1fe1x`.
GitHub Actions `49723094899` completo y correcto; 15 imagenes verificadas.
IMAGE_TAG: `sha-5d76802a5e7d256f9115cc0015e063015b3a8cc1`.
Los 16 contenedores estan saludables, V3 aplicada. Usuarios comparados por hash
completo; se conservan 4 usuarios, 15 productos, 77 piezas y el pedido existente.
PostGIS 3.4.3 y el volumen persistente se conservan.

Doce endpoints autenticados responden 200; PDF y Excel validos; las consultas
sin sesion revisadas devuelven 401. La API nueva conserva tipo/accion/asunto y
un aviso INFO propio se elimino al revisarlo. La credencial Firebase sigue
accesible en el volumen privado y el egreso de Notificaciones sigue restringido.

No habia dispositivos propios con sesion vigente durante la prueba. No se
reutilizaron ni vincularon tokens del telefono desde el servidor. Para comprobar
push real y botones, instalar la APK nueva e iniciar sesion para registrar el
dispositivo. Esta prueba de pantalla queda pendiente; no se afirma ejecutada.

## Prueba pendiente en telefono

Instalar la release sobre la anterior, iniciar sesion y permitir notificaciones.
Probar avisos con la app abierta, en segundo plano y cerrada, especialmente
Aprobar/Rechazar con motivo y la retirada al resolver desde otro dispositivo.
La compilacion y el acuse FCM no prueban la interaccion visual de estos botones.
