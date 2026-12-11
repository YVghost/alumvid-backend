# AlumVid V2: entrega local para pruebas

Estado: cambios locales en feat/alumvid-v2-improvements. No se desplego en la VPS,
no se publicaron imagenes y no se hizo push. Se conservaron los cambios y las
eliminaciones de documentacion del usuario. No se vaciaron datos de produccion.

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

Las pruebas de campo, el envio real FCM, el consumo en la VPS y el despliegue siguen
pendientes deliberadamente. No se presentan como comprobados por compilar una APK.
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
