# Dashboards administrativos

La pantalla inicial de administracion web y Android ahora es Centro de control.
Siete vistas: General, Inventario, Retazos, Clientes, Proveedores, Pedidos y
Logistica. Empleados siguen entrando a su inicio operativo; no reciben estadisticas
administrativas. Se conserva DASHBOARD_READ como permiso exclusivo del rol admin.

## Fuentes y formulas

API GET /api/pedidos/dashboards: consultas de solo lectura, transaccion REPEATABLE
READ, sobre la BD compartida. Se amplia pedidos-service; no hay microservicio nuevo,
DDL, migracion ni escritura de negocio. Gateway y servicio exigen DASHBOARD_READ;
el controlador tambien exige rol ADMINISTRADOR. Usuarios se valida en cada llamada.

Cada tarjeta incluye definicion consultable y unidad. Su definicion tambien se
incluye en Excel/PDF. Frecuencia de refresco visual: 60 segundos, manual y por filtro.
Valores actuales y periodos historicos se distinguen expresamente.

| Indicador | Formula / fuente | Periodo y exclusiones |
| --- | --- | --- |
| Pedidos activos | count sale_order con estado no BORRADOR/ENTREGADO/CANCELADO/VENCIDO | Estado actual, todos los origenes temporales |
| Stock bajo | Productos activos stock <= min_stock | Estado actual; incluye agotados; minimo global de referencia |
| Retazos disponibles | piece DISPONIBLE cuya medida es menor al formato | Fisico actual; incluye reservados; tarjeta separada sin reserva |
| Entregas exitosas | despachos ENTREGADO | Cohorte por fecha de asignacion, no intentos pendientes como fallos |
| Rutas activas | rutas EN_CURSO | Estado actual |
| Ajustes pendientes | Sin fuente | Null hasta implementar solicitudes/aprobacion |
| Existencias | stock por categoria y unidad | Snapshot; nunca suma magnitudes incompatibles |
| Magnitudes fisicas | sum largo_m o ancho_cm*alto_cm/10000 | Piezas disponibles, m aluminio y m2 vidrio separados |
| Sin ubicacion | Referencia con piezas sin espacio o cantidad sin distribuir | Snapshot, conteo de referencias, no capacidad de bodega |
| Reservado | Referencias con stock_reservation ACTIVA y sum quantity por unidad | Con espacio solo reservas con pieza localizada verificable |
| Preparado | Referencias con fulfillment.quantity > delivered + returned | Incluye material en reparto; filtro por espacio del preparado |
| Antiguedad | Tramos 0-30,31-60,61-90,>90 desde created_at | Fecha de registro, no edad fisica previa al Excel |
| Sin salidas | Producto con stock sin movement delta negativo en rango | No acredita baja rotacion anterior a la carga |
| Retazos generados | Piezas menores al formato con parent_id | Creacion durante rango; excluye carga inicial sin padre |
| Cortes desde retazos | operation CORTE cuyo origen era menor al formato | Periodo de operacion; origen original conserva medidas |
| Proporcion de cortes desde retazos | cortes desde retazos / cortes auditados * 100 | Sin cortes: null; no equivale a porcentaje de area recuperada |
| Recuperacion | sum usedMeasure de cortes desde retazos | m aluminio y m2 vidrio separados |
| Merma | wasteMeasure / (usedMeasure + wasteMeasure) * 100 | Por magnitud en CORTE auditado; denominador cero: Sin datos; no cuenta remanente como merma |
| Clientes nuevos | client.created_at en rango | Altas reales |
| Recurrentes | Mas de un pedido no borrador por client_id en rango | No representa ingresos cobrados |
| Frecuencia | Promedio de dias entre pedidos sucesivos por cliente | Solo intervalos dentro de la cohorte, minimo dos pedidos |
| Proveedores referenciados | Nombres supplier distintos del catalogo | No acredita catalogo activo de proveedores ni compras |
| Parciales | Alguna linea entregada y algun saldo sin entregar | No usa estado PARCIAL como sinonimo de entrega parcial |
| Proximos a vencer | expires_at entre ahora y ahora+24h, no terminales | Estado actual |
| Vencidos | Pedidos estado VENCIDO | Cohorte por creacion |
| Preparacion | Primer fulfillment.created_at - confirmed_at | Espera transcurrida, no tiempo de trabajo ni preparacion completa |
| Entrega completa | updated_at - confirmed_at en ENTREGADO | Tiempo hasta estado final, no tiempo de conduccion |
| Evidencia completa | Entregadas con referencia foto y firma / entregadas * 100 | No verifica archivos externos; sin entregadas: null |
| Devolucion pendiente | Rutas distintas de envios RETORNO_PENDIENTE | No implica retorno obligatorio de vehiculo ni geocerca |
| Duracion de ruta | Promedio fecha_fin-fecha_inicio en COMPLETADA | Incluye atencion y espera; no solo conduccion |
| Desviacion GPS | Paradas con alerta_desviacion verdadera | Bandera registrada, no GPS continuo |

Los cortes del flujo de pedidos que no creen operation CORTE no estan cubiertos
por indicadores de merma/recuperacion; se indica en la pantalla y el reporte.
Solicitudes de ajuste, exactitud por conteo fisico, compras/recepciones, historial de
costos, variantes, vehiculos, intentos fallidos independientes, incidencias,
priorizacion auditable, distancias y retorno geocercado necesitan sus fuentes.
Se muestran como Sin datos o se documentan como insuficientes, nunca cifras de demo.
Las metas del PDF no se usan como resultados reales. No hay calculadora monetaria.

## Filtros y detalle

Hoy, semana de lunes a hoy, mes y rango personalizado; maximo dos anos. Backend
usa limites [inicio, fin+1) en America/Guayaquil para TIMESTAMPTZ. Las fechas antiguas
sin zona de logistica se interpretan en la zona del JVM de origen (produccion UTC),
configurable mediante DASHBOARD_LOGISTICS_ZONE si difiere de pedidos-service.
No se transforman ni reescriben timestamps almacenados.

Categoria, producto/codigo por coincidencia literal, proveedor y espacio. Cliente
por nombre para pedidos/clientes/logistica; chofer y estado en sus vistas. Al cambiar
de vista se limpian filtros incompatibles. Los inventarios no cambian por filtrar
un cliente; se indica el alcance por dominio. Estado actual no se oculta por haber
sido creado antes del rango. Proveedor es referencia del catalogo.

Existencias por espacio: piezas disponibles de ese espacio convertidas a equivalentes
y saldos placement para stock general. Reservas generales sin pieza carecen de
espacio verificable y no se atribuyen al espacio filtrado. Minimos son globales por
referencia, no minimos individuales por espacio. Sin ubicacion cuenta referencias
con alguna parte sin localizar, no la cantidad fisica dentro de otro espacio.

Tarjetas aplicables abren registros paginados (25): productos, stock bajo, agotados,
sin ubicar, retazos, retazos libres, pedidos activos/proximos/vencidos y rutas activas.
Los graficos permiten abrir su detalle. Rankings se limitan a 100 y lo advierten;
los conteos de tarjetas y series agregadas no se calculan tomando solo una pagina.

## Exportacion

GET /api/pedidos/dashboards/export/xlsx y /pdf con section y los mismos filtros.
Exporta el dashboard seleccionado: tarjetas, series/detalles visibles, definiciones,
filtros, zona horaria y generacion UTC. No exporta contactos, identificaciones,
contrasenas ni tokens. Es reporte resumido, no un volcado de toda la BD.

XLSX OOXML real (celdas inlineStr, sin formulas ejecutables por texto de usuario).
PDF paginado, fuente Helvetica y texto normalizado ASCII para portabilidad.
Web descarga archivo; Android ofrece selector nativo ACTION_CREATE_DOCUMENT sin
permisos amplios de almacenamiento; Windows guarda en Downloads. Cancelar selector
no genera error. APK conserva la firma/applicationId y usa codigo de version creciente.

## Validacion

Pruebas con PostgreSQL/PostGIS real: permisos de dashboard y export, separacion de
piezas completas/retazos, nulos sin denominador, filtros de espacio/categoria,
paginacion y fechas de Ecuador, incluidas fechas logisticas sin zona.
XLSX abierto por openpyxl y PDF por MuPDF, independientes del generador.
Flutter verifica denegacion antes de consultar a empleados, siete vistas, errores,
filtro Hoy y pantalla estrecha. Regresion web/movil y builds release se ejecutan
antes de publicacion. La prueba de campo GPS/FCM no forma parte de dashboards.

No se ejecuta el reset de datos al actualizar dashboards. Se conservan usuarios,
inventario y operaciones que el usuario haya registrado desde la carga anterior.

Resultado local antes de publicar: 65 pruebas backend de los dos servicios
modificados aprobadas (57 Pedidos, 8 Gateway); 47 pruebas web y 25 moviles
aprobadas; 2 integraciones moviles opcionales omitidas. Analisis Flutter limpio
y compilacion web release completada. Sin cambios de esquema ni migraciones.
