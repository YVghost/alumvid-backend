# Actualizacion 16-12-2026: notificaciones y APK por version

Despliegue verificado en Coolify: `nevkszsesm0yhn5lemr1fe1x`, commit
`5d76802a5e7d256f9115cc0015e063015b3a8cc1`. Los 16 contenedores saludables;
migracion V3 aplicada. Sin merge a main ni reinicializacion de datos comerciales.

APK actual: `entrega-pruebas/apks/1.2.2-qa.1+20261216/AlumVid-production-release.apk`.
Alternativa local en la misma carpeta. Siete APK anteriores conservadas por
version, nueve artefactos en total. Cada entrega nueva lleva manifiesto y hash;
el script rechaza sobrescribirla. Ver [informe de entrega](ENTREGA_NOTIFICACIONES_20261216.md).

Pruebas: backend modificado 16/16, web 56/56, Android 25 correctas y dos omitidas;
analisis limpio. Pendiente probar botones de la barra en telefono con la APK
nueva y sesion vigente; durante la verificacion no habia un dispositivo propio
con sesion activa. El aviso informativo se elimina al revisarlo en la API real.

El contenido siguiente conserva entregas anteriores como historial.

---

## Revision desplegada el 11-12-2026

Backend y web en Coolify, commit `82a0da97fca1aa5bf8d0cce61b91794a95cec9c2`,
despliegue `nihonhnixxp4qwpcoqayyzf0`. GitHub Actions `48731367770` exitoso:
15 imagenes verificadas. Los 16 contenedores estan saludables. No se hizo merge
a main ni se modifico Asset Management.

- Inventario y catalogo unificados; recepciones e historial dentro de Inventario,
  con seleccion/alta de proveedor. Los servicios de Compras y Proveedores siguen independientes.
- Rutas visibles al confirmar la transaccion; consultas de rutas independientes
  de pedidos pendientes; vehiculo obligatorio y disponibilidad visible.
- Despachos distinguen material pendiente, preparado en bodega, en reparto,
  entregado y retorno pendiente; admiten carga/entrega parcial.
- Dashboards con navegacion por area, filtros separados, metricas y graficos resumidos.
- Retazos de vidrio y recepciones admiten ancho y alto reales dentro del formato;
  seleccion de cortes compatible con la altura real.
- Avisos limitados a situaciones operativas relevantes. Android conserva la
  campana y elimina la entrada separada de Notificaciones.
- Egreso de Notificaciones restringido por proxy a OAuth/FCM. Conexion externa
  directa bloqueada, dominios ajenos rechazados, sin puertos nuevos en PostgreSQL.
- Credencial Firebase instalada en volumen privado de solo lectura. El envio de
  prueba fue aceptado por FCM: ENVIADO, un intento, sin error. La recepcion visual
  con la aplicacion cerrada sigue pendiente de confirmacion en telefono real.
- Carga ficticia: 15 productos (V01-V06, A01-A04, E01-E05), 15 fotos con creditos,
  77 piezas, 5 espacios, 2 proveedores, 3 vehiculos, 15 compras y 35 recepciones
  aplicadas. No se crearon pedidos ni usuarios. Los 4 usuarios se compararon
  completos antes/despues y se conservaron exactamente; PostGIS 3.4.3 intacto.
- Respaldos privados en VPS: `/root/alumvid-review-20261210/before-deploy.dump`
  y `before-demo.dump`. Se reanudo la carga tras corregir Compras, sin repetir reset.
- Pruebas HTTP: 12 endpoints autenticados, PDF/XLSX validos y 401 sin sesion.
  Regresion de Compras: cinco pruebas sin fallos, incluida altura parcial.
- APK 1.2.1-qa.1 (20261214), misma firma: `entrega-pruebas/AlumVid-centralizado-release.apk`
  y copia identica `entrega-pruebas/android/AlumVid.apk`. Alternativa local:
  `entrega-pruebas/AlumVid-pruebas-local.apk`. Los binarios/secretos no se suben a Git.

Pendiente del usuario: instalar la APK y comprobar push fuera de la app;
configurar el punto GPS real de bodega para validar el regreso de las rutas.
No se inventaron coordenadas de bodega. Verificacion manual completa de flujos
con personas y telefono real sigue siendo necesaria; no se presenta como ejecutada.

---

# AlumVid V2: entrega y despliegue

Estado al 10 de diciembre de 2026 (Ecuador): publicado y desplegado en Coolify desde
feat/alumvid-v2-improvements, commit bc777d436bdc6081567b56a55fded7de722cee6f.
Se conservaron los cambios y las eliminaciones de documentacion del usuario.
No se vaciaron datos de produccion ni se hizo merge a main.

## Servicios

Se conservan Usuarios, Inventario, Retazos, Pedidos, Ubicaciones, Logistica y Gateway.
Se agregan Proveedores (8087), Compras (8088), Ajustes (8089), Flota (8090),
Notificaciones (8091) y Reportes (8092), cada uno con proyecto, esquema, imagen,
autorizacion y proceso independientes. El gateway mantiene una entrada comun.
No se reincorpora backend-unificado.

- Proveedores: RUC, contactos, activacion, productos asociados e historial.
- Compras: proveedor, comprobante/referencia, lineas, costos restringidos y recepciones
  parciales. Guardar una compra no cambia stock. Aplicar una recepcion utiliza las
  APIs propietarias con comandos estables; una respuesta perdida se puede recuperar.
- Ajustes: solicitud, aprobacion/rechazo administrativo y aplicacion recuperable.
  El conteo obsoleto no sobrescribe un movimiento posterior. La UI esta en ambos clientes.
- Flota: placa, modelo, disponibilidad, asignacion exclusiva y liberacion. No inventa
  capacidad de carga. La salida exige vehiculo cuando REQUIRE_ROUTE_VEHICLE=true.
- Notificaciones: bandeja por usuario, lectura, dispositivos ligados a sesiones,
  proyecciones operativas y FCM con reintentos. Los push contienen solo un aviso
  generico; los detalles se consultan autenticados. Fuente de proyeccion es de solo
  lectura sobre los esquemas compartidos; no es todavia un bus de eventos distribuido.
- Reportes: se extrajeron los dashboards y exportaciones de Pedidos. Se conserva
  /api/pedidos/dashboards mediante el gateway y se ofrece /api/reportes/dashboards.
  Compras, proveedores y flota ya alimentan sus indicadores. Reutilizacion se calcula
  por material usado y por tipo, separando area de vidrio y longitud de aluminio.

## Operacion e interfaces

Catalogo maestro con SKU, referencias/variantes operativas, fotografia unica desde
camara/galeria, miniaturas, tarjetas, tabla y filtros. Los IDs, saldos y codigos
anteriores se conservan; las familias antiguas se pueden reagrupar manualmente.
Las variantes sin medidas quedan identificables para revision, sin fabricar formatos.
Los nuevos productos e ingresos generales se registran por unidades fisicas enteras;
los saldos decimales historicos siguen conservandose.

Preparacion: mide el sobrante de cada corte o confirma expresamente que no queda.
Una medida distinta al corte reservado bloquea la operacion; no se elimina material
silenciosamente. Los cortes medidos se auditan y alimentan Reportes. Se conserva
la prioridad de retazos, entregas parciales, devoluciones y renovacion de reservas.
No se cancelan pedidos despachados ni se disfraza el reparto mediante un retraso.
Se registran retiro programado, receptor previsto y datos del receptor real.

Bodega: espacios compartidos, alta/edicion, capacidad nominal y unidad configurables,
plano seleccionable y contenidos. La eliminacion requiere solicitud y decision de
administrador, comprueba que no exista material y conserva historial. No se calculan
pesos o utilizacion de capacidad sin datos fisicos fiables.

GPS Android: capturador de ruta independiente de la pantalla de navegacion, servicio
en primer plano con aviso visible, cola offline separada por usuario, fechas reales,
rechazo de simulaciones y muestras imprecisas. Las rechazadas se conservan para
revision; no se sustituyen por posiciones de una ruta dibujada. Historial en servidor
hasta 365 dias, consulta paginada y mapa. La presencia en vivo exige posicion reciente.

Con REQUIRE_WAREHOUSE_RETURN=true, terminar las paradas no libera al chofer hasta
regresar a la geocerca configurada. Una cancelacion tras salir mantiene retorno
pendiente y bloquea la liberacion del vehiculo. Recibir material devuelto en bodega
sigue siendo una operacion fisica separada; el GPS no incrementa inventario.

## Firebase y redes

Los archivos cliente Android/web, la VAPID y la cuenta de servicio estan configurados
localmente. Los archivos privados y los APK estan ignorados por Git. El JSON Admin
se monta de solo lectura mediante compose.fcm.yaml; nunca se incorpora a la APK,
al frontend ni a una imagen. La bandeja interna no depende de que FCM este habilitado.

La red base de produccion sigue cerrada. compose.egress.test.yaml es un opt-in
TEMPORAL autorizado para pruebas. Debe retirarse al terminar: ver
[PROPUESTA_EGRESO_FCM.md](PROPUESTA_EGRESO_FCM.md). No se modifico ninguna red de la VPS.
Sin ese egreso, el servidor no puede enviar FCM ni consultar APIs externas de rutas.

## Artefactos

- entrega-pruebas/AlumVid-centralizado-release.apk: servidor de produccion HTTPS.
- entrega-pruebas/AlumVid-pruebas-local.apk: QA, servidor configurable desde el login.
- entrega-pruebas/AlumVid-v2.local.json: version, firma y hashes de los artefactos.

La APK de produccion conserva su servidor fijo y la firma existente. La variante
QA permite preparar pruebas locales antes del despliegue; ambas usan el mismo
identificador Android y no se instalan como aplicaciones distintas simultaneamente.
No contienen usuarios, contrasenas ni la cuenta de servicio del servidor.

## Pruebas manuales antes de desplegar

1. Levantar el backend de QA con las migraciones nuevas; no probar funciones nuevas
   contra el backend viejo de produccion. Registrar espacios, capacidad y punto real
   de bodega; registrar vehiculo y proveedor.
2. Compra general y de material con medidas: recibir por partes, comprobar espacio,
   cantidades, costos segun permiso y recuperacion de recepcion pendiente.
3. Solicitar ajuste desde bodega; aprobar/rechazar desde administracion y verificar
   que un conteo desactualizado no modifica el saldo nuevo.
4. Pedido confirmado: consultar disponibilidad antes de crearlo, reservar, iniciar,
   medir sobrantes, preparar por partes, retirar/entregar por partes y revisar historial.
5. Asignar vehiculo, salir, entregar con receptor real y evidencia, cancelar/incidencia,
   recibir devoluciones y confirmar regreso con la geocerca. No inventar coordenadas
   de bodega para que pase una prueba.
6. En telefono real: permiso push, recepcion abierta/segundo plano/cerrada, cambio de
   usuario y cierre de sesion. Verificar GPS con pantalla apagada, red interrumpida,
   sincronizacion posterior y restricciones de bateria del fabricante.
7. Validar web, permisos, dashboards/exportaciones y presupuesto RAM/CPU junto a los
   otros contenedores antes de publicar las imagenes y desplegar.
8. Cerrar el egreso temporal al terminar las pruebas autorizadas.

El despliegue y las consultas HTTPS se verificaron en la VPS. Las pruebas de campo
y el envio real FCM siguen pendientes; FCM_ENABLED permanece false en produccion.
La bandeja interna esta activa. No se presentan pruebas de telefono como comprobadas
por compilar una APK.
No se implementan pagos/facturacion tributaria ni ahorro monetario sin definicion.

## Verificacion automatica

Backend: 191 casos registrados, 190 ejecutados sin fallos y 1 omitido por su condicion previa. PostgreSQL/PostGIS de QA, sin conexion a produccion.
Los ultimos cambios se verificaron por modulo; se conservaron las comprobaciones
de stock decimal historico, migraciones espaciales y permisos.

Web: analisis sin incidencias y suite de 47 pruebas superada. Android: analisis
sin incidencias, 25 pruebas superadas y 2 pruebas optativas de backend real omitidas.
Los registros de compilacion y hashes de APK quedan locales en .cache y entrega-pruebas.

La campana compartida muestra avisos sin leer, refresca la bandeja y presenta un
aviso dentro de la app al recibir push en primer plano. Tocar un push abre la
bandeja despues de autenticar; su recepcion real se comprobara en telefono.

## Verificacion del despliegue del 10 de diciembre de 2026

- GitHub Actions 48690465830 completo: 14 imagenes publicadas y verificadas con
  IMAGE_TAG=sha-bc777d436bdc6081567b56a55fded7de722cee6f. El fallo temporal
  HTTP 429 de Maven Central se resolvio reintentando Proveedores.
- Coolify: oeep4zvfqrwsusezkh6atcxr, estado finished. Quince contenedores
  saludables, sin reinicios. Actualizaciones automaticas de este recurso pausadas;
  la publicacion de imagenes no provoca despliegues no verificados.
- Web, API health y service worker Firebase: HTTP 200 desde la VPS.
- Login, consultas de los seis modulos nuevos, maestros, plano, retazos, logistica,
  dashboards nuevos y ruta compatible: HTTP 200. Exportaciones XLSX y PDF validas.
  Compras, Notificaciones y Reportes sin sesion: HTTP 401.
- Cuatro usuarios conservados, incluidos hashes de contrasena, roles y estado.
  1382 productos, 12140 piezas, 10 espacios y 0 pedidos conservados; saldo agregado
  exactamente igual al previo. Mismo volumen PostgreSQL/PostGIS.
- Respaldo pg_dump validado y comprobaciones privadas conservados exclusivamente
  en /root/alumvid-v2-deploy-20261210 en la VPS.
- RAM disponible aproximada tras el arranque: 3.6 GiB; sin consumo relevante de swap.
  Asset Management conserva sus tres contenedores saludables.
- No se abrio test-egress ni se activo FCM. Logistica conserva su egreso anterior;
  Coolify incorpora su red de recurso. No se afirma aislamiento total de Internet.
- La APK centralizada ya generada apunta a https://api.mateovghost.com y queda en
  entrega-pruebas/AlumVid-centralizado-release.apk (version 1.2.0-qa.1, 20261213).
  Instalacion y recepcion push/GPS en un telefono real pendientes.
