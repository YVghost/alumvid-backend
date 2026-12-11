# Revision de flujos, inventario y avisos

Estado: implementacion local en feat/alumvid-v2-improvements; pendiente publicar
las imagenes y ejecutar la actualizacion de produccion de esta revision.

- Rutas: avisos WebSocket despues del commit, errores de broker no revierten rutas;
  monitoreo sin filtro inicial que oculte pendientes/fechas anteriores; recarga HTTP.
  Una falla de la bandeja de pedidos no oculta las rutas existentes.
- Vehiculos: seleccion obligatoria en el formulario, disponibilidad visible,
  asignacion recuperable sin duplicar rutas y vehiculo visible en el detalle.
- Despachos parciales: cantidades elegidas antes de cargar cada ruta; resumen de
  entregado, listo en bodega, asignado al chofer y pendiente de preparar. Asignacion
  de ruta no equivale a confirmacion del receptor. Retiros mantienen cantidades parciales.
- Inventario unico: productos con foto y stock, retazos, recepciones e historial.
  Proveedor elegible y formulario reutilizado para nuevos proveedores autorizados.
- Dashboards: areas con tarjetas e iconos, filtros plegables, cuatro indicadores
  principales y dos graficos iniciales; detalle ampliable, distribucion por estado.
- Retazos: ancho y alto reales en cm; aluminio en m. Los cortes siguen siendo
  franjas por ancho y conservan la altura de la pieza seleccionada. La disponibilidad
  solo ofrece retazos de la altura solicitada; no promete una geometria incompatible.
- Avisos: recepciones, autorizaciones, retrasos, vencimientos, cancelaciones,
  estados de entrega y asignaciones utiles. Se omiten consultas de disponibilidad,
  alta rutinaria de pedidos/compras y ediciones administrativas de vehiculos.
  Stock bajo avisa una vez por episodio; puede volver a avisar tras reponerse.
- Movil: bandeja accesible desde la campana; sin modulo independiente en el menu.
  Canal Android de prioridad alta para avisos operativos.

## Salida de Firebase

Autorizada expresamente para permanecer activa en produccion. Proxy CONNECT TLS
solo a oauth2.googleapis.com:443 y fcm.googleapis.com:443; rechaza IP privadas,
otros dominios y puertos. No termina TLS ni registra contenidos/tokens.
El contenedor no publica puertos y usa usuario sin privilegios y sistema de archivos
solo lectura. La cuenta de servicio se monta en volumen privado de solo lectura;
nunca se incluye en Git ni en imagenes.

Coolify agrega una red de recurso: pertenecer a private no basta para afirmar
que no hay salida directa. scripts/production/restrict-fcm-egress.py limita
Notificaciones en DOCKER-USER: solo PostgreSQL, autenticacion y proxy; rechaza
las otras conexiones. Retira exclusivamente de Notificaciones las redes no internas
inyectadas por Coolify, conservando private y la comunicacion con el proxy. Se instala como servicio systemd y reconcilia cambios de IP.
Debe instalarse y comprobarse antes de copiar la cuenta/activar FCM. No altera
las conexiones de otros proyectos ni la salida previa de Logistica.

Las comprobaciones pendientes en la VPS son: dominios admitidos/rechazados,
conexion directa bloqueada, token OAuth sin exponerlo, confirmacion de envio FCM,
salud del backend y recepcion visual en telefono real. El acuse FCM no sustituye
la confirmacion de pantalla del usuario.

## Carga ficticia

Ver docs/demo/README.md y catalogo-ficticio.json. Respaldo obligatorio antes del
reemplazo; se preservan usuarios, dispositivos y configuracion real de retorno.

## Validacion previa a publicar

- Backend: 194 casos, 193 ejecutados sin fallos y uno optativo omitido.
  La politica final de notificaciones se volvio a verificar con sus cinco pruebas.
- Web: 50 pruebas sin fallos; Android: 25 pruebas sin fallos y dos optativas omitidas.
  Analisis estatico de ambos clientes sin incidencias.
- Proxy: cinco pruebas, incluidos transporte opaco, destinos prohibidos y DNS privado.
- Compose de produccion y su override de construccion validados sin mostrar secretos.
- En la VPS la politica ya esta instalada: Notificaciones solo conserva private,
  autenticacion y salud responden UP y la conexion directa a Internet esta bloqueada.
  El emisor FCM sigue pendiente de habilitar con la imagen nueva y su credencial.
- APK prevista: 1.2.1-qa.1, codigo 20261214, misma firma existente.
