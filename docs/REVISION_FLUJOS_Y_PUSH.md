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
