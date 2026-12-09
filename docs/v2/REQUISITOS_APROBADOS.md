# ALUMVID — EVOLUCIÓN INTEGRAL DEL SISTEMA EMPRESARIAL V2.0

Actúa como un equipo senior de desarrollo de software compuesto por arquitectos de software, ingenieros backend, desarrolladores frontend, especialistas Flutter, diseñadores UX/UI, ingenieros de bases de datos, especialistas DevOps y QA.

Tu objetivo es realizar una evolución integral de AlumVid a partir del feedback recibido durante el uso de la aplicación y del levantamiento de requisitos aprobado.

No quiero solamente recomendaciones, prototipos visuales o ejemplos de código. Necesito que inspecciones el proyecto real, comprendas su funcionamiento, implementes las modificaciones, ejecutes pruebas y prepares una versión estable para producción.

---

# 1. CONTEXTO DEL PROYECTO

Repositorio backend:

https://github.com/YVghost/alumvid-backend.git

El sistema cuenta con:

- Backend Spring Boot.
- Java 21.
- Arquitectura de microservicios.
- PostgreSQL 16.
- PostGIS 3.4.
- Hibernate ORM y Hibernate Spatial.
- Flyway.
- Autenticación JWT.
- Aplicación administrativa web.
- Aplicación móvil Flutter para Android.
- Google Maps.
- Seguimiento GPS de vehículos.
- Optimización logística mediante algoritmo Greedy.
- Docker Compose.
- GitHub Actions.
- GitHub Container Registry.
- Coolify.
- Traefik.
- Cloudflare.

Microservicios actuales:

- usuarios-service.
- inventario-service.
- retazos-service.
- pedidos-service.
- ubicaciones-service.
- logistica-service.
- gateway-service.
- admin-web.

Infraestructura de producción:

- Hostinger KVM 2.
- Ubuntu 24.04.
- 2 vCPU.
- 8 GB de RAM.
- 100 GB de almacenamiento.
- API: https://api.mateovghost.com
- Aplicación web: https://app.mateovghost.com
- Administración de infraestructura: https://deploy.mateovghost.com

La VPS también aloja otro proyecto independiente llamado Asset Management System. No debes modificarlo, detenerlo, acceder a su base de datos ni afectar su funcionamiento.

Actualmente AlumVid utiliza imágenes Docker precompiladas en GHCR con etiquetas inmutables IMAGE_TAG.

Mantén esta arquitectura.

---

# 2. DOCUMENTOS DE REFERENCIA

Utiliza los siguientes documentos adjuntos como referencia funcional:

1. AlumVid_Levantamiento_Correcciones_completo.docx.
2. AlumVid_Catalogo_Inventario.pdf.
3. Propuesta_Dashboard_AlumVid.pdf.

El Word contiene las respuestas y decisiones de negocio más recientes.

En caso de contradicción, aplica el siguiente orden de prioridad:

1. Requisitos definitivos de este prompt.
2. Respuestas del documento Word completado.
3. Propuestas funcionales de los PDF.
4. Comportamiento existente del código.

Los datos numéricos y capturas de los PDF son ejemplos ilustrativos, no información real de la empresa.

No utilices datos simulados como resultados reales de producción.

---

# 3. METODOLOGÍA DE TRABAJO OBLIGATORIA

Antes de modificar cualquier componente:

- Inspecciona el repositorio completo.
- Identifica las ramas actuales y el estado de Git.
- Inspecciona la aplicación móvil y administrativa.
- Revisa los contratos API existentes.
- Analiza entidades, DTOs, controladores, repositorios y servicios.
- Revisa las migraciones Flyway.
- Identifica las reglas actuales de negocio.
- Revisa los flujos de inventario y reservas.
- Inspecciona la fórmula existente de equivalencia de unidades y retazos.
- Identifica las implementaciones reales y las simuladas del GPS.
- Revisa las validaciones de seguridad.
- Analiza los permisos actuales.
- Identifica funcionalidades incompletas y errores existentes.

Crea una rama de desarrollo independiente, preferentemente:

feat/alumvid-v2-improvements

Parte de la versión más reciente y estable utilizada en producción, incorporando las correcciones existentes de PostGIS.

Si la aplicación móvil se encuentra en otro repositorio, crea una rama compatible en dicho repositorio y coordina los contratos API entre ambos proyectos.

Organiza los cambios por fases y genera commits independientes.

Mantén un documento de seguimiento que incluya:

- Requisito.
- Estado inicial.
- Solución implementada.
- Archivos afectados.
- Migraciones necesarias.
- Pruebas.
- Estado final.
- Problemas pendientes.

No realices merge automático ni despliegues directamente en producción.

---

# 4. REDISEÑO GENERAL UX/UI

## 4.1 Objetivo visual

Transformar AlumVid en una aplicación empresarial moderna, ordenada, intuitiva y profesional.

Conservar:

- Logotipo actual.
- Identidad visual.
- Paleta de colores corporativa.
- Funcionalidades existentes.

Mejorar todas las pantallas, tanto de la aplicación web como de Android.

No limitar el rediseño únicamente al inventario.

## 4.2 Sistema de diseño centralizado

Implementar un sistema de diseño reutilizable que controle:

- Colores primarios y secundarios.
- Fondos.
- Superficies.
- Bordes.
- Sombras.
- Tipografía.
- Tamaños de texto.
- Espaciados.
- Botones.
- Formularios.
- Tablas.
- Tarjetas.
- Menús.
- Pestañas.
- Diálogos.
- Alertas.
- Estados de carga.
- Gráficos.
- Mapas.
- Estados vacíos.

Evitar estilos duplicados y colores hardcodeados incompatibles con los temas.

Mantener una jerarquía visual coherente.

## 4.3 Aplicación web

Aprovechar correctamente el ancho de la pantalla.

Corregir el problema actual de módulos, especialmente inventario, que ocupan únicamente una franja central estrecha y desperdician espacio horizontal.

Implementar:

- Diseño responsive.
- Menú lateral organizado.
- Agrupación lógica de módulos.
- Encabezados consistentes.
- Tablas adaptables.
- Paginación.
- Filtros compactos.
- Acciones principales claramente identificadas.
- Acciones secundarias mediante menús contextuales.
- Formularios organizados por secciones.
- Estados vacíos con instrucciones útiles.

No saturar la interfaz con botones repetidos o información innecesaria.

## 4.4 Aplicación móvil Flutter

Organizar la navegación según los permisos efectivos de cada usuario.

Mantener una barra inferior con las funciones principales.

Agregar una pestaña independiente llamada “Más” para módulos adicionales autorizados.

Ejemplo:

Un vendedor con funciones adicionales de conducción podrá visualizar:

- Inicio.
- Pedidos.
- Inventario.
- Más.

Dentro de “Más” podrá acceder a compras, proveedores, rutas asignadas y las demás funciones autorizadas.

El perfil no debe utilizarse como menú de módulos empresariales.

Reservar el perfil para:

- Información personal.
- Configuración.
- Preferencias.
- Seguridad.
- Cambio de contraseña.
- Tema visual.
- Cierre de sesión.

Utilizar botones flotantes solamente cuando tengan una acción contextual clara y no dupliquen otros controles.

## 4.5 Tema claro, oscuro y automático

Implementar tres opciones:

- Claro.
- Oscuro.
- Automático según el sistema.

El control debe estar disponible exclusivamente dentro de Perfil y Configuración.

Eliminar selectores duplicados del tema en barras superiores, menús y otras pestañas.

Persistir la preferencia del usuario.

Revisar absolutamente todos los componentes para evitar fondos oscuros en modo claro o fondos blancos incorrectos en modo oscuro.

Verificar específicamente:

- Tablas.
- Formularios.
- Selectores.
- Calendarios.
- Ventanas emergentes.
- Menús desplegables.
- Gráficos.
- Mapas.
- Tarjetas.
- Notificaciones.
- Campos deshabilitados.
- Indicadores de estado.
- Pantallas de autenticación.

Realizar pruebas visuales en ambas plataformas y los tres modos.

---

# 5. VALIDACIONES Y MANEJO DE ERRORES

Actualmente existen formularios que no indican correctamente qué dato falta o cuál es incorrecto.

Realizar una auditoría completa de todas las pantallas y formularios.

Implementar validaciones en frontend y backend.

Cada error debe indicar:

- Campo afectado.
- Motivo del error.
- Formato esperado.
- Acción necesaria para corregirlo.

Mostrar el mensaje junto al campo correspondiente.

Si existen varios errores, mostrar un resumen cuando resulte útil y dirigir al usuario al primer campo incorrecto.

Conservar la información ya ingresada cuando ocurra un error.

Evitar mensajes genéricos como:

- Error.
- Datos incorrectos.
- No se pudo guardar.
- Solicitud inválida.

Preferir mensajes específicos:

- Seleccione un proveedor.
- El ancho debe ser mayor que cero.
- La fecha de retiro supera el plazo máximo de reserva.
- No existen unidades suficientes disponibles.
- El espacio seleccionado contiene material y no puede eliminarse.

Distinguir correctamente:

- Errores de validación.
- Errores de permisos.
- Errores de conexión.
- Errores del servidor.
- Conflictos de inventario.
- Registros duplicados.
- Sesiones expiradas.

Revisar teléfonos fijos y móviles en clientes, proveedores, usuarios y contactos.

Permitir formatos ecuatorianos válidos de telefonía fija y móvil, incluyendo códigos internacionales cuando corresponda.

No obligar a que todos los números sean celulares.

Normalizar los formatos sin perder la información original necesaria.

---

# 6. ROLES Y PERMISOS — PRIORIDAD CRÍTICA

## 6.1 Roles principales definitivos

AlumVid tendrá cuatro roles principales:

1. Administrador.
2. Ventas.
3. Bodeguero.
4. Chofer.

Eliminar Logística como rol principal independiente.

No eliminar las funcionalidades logísticas.

Transformarlas en grupos de permisos adicionales configurables.

No permitir crear roles personalizados.

Cada empleado tendrá una sola cuenta y un rol principal.

Solamente algunos vendedores realizan también funciones de chofer, por lo que no deben recibir esos permisos automáticamente.

## 6.2 Permisos adicionales

Implementar permisos adicionales permanentes hasta que el administrador principal los modifique o revoque.

No obligar al usuario a cerrar sesión, cambiar de cuenta o seleccionar otro rol para utilizar sus funciones adicionales.

Los permisos efectivos serán la combinación del rol principal y los permisos adicionales autorizados.

Agrupar permisos relacionados mediante opciones comprensibles.

Grupos iniciales:

**Conducción y entregas**

- Consultar ruta propia.
- Iniciar recorrido.
- Ejecutar ruta.
- Confirmar entregas.
- Registrar evidencias.
- Registrar incidentes.
- Reportar entregas fallidas.
- Confirmar regreso a bodega.
- Finalizar ruta.

**Coordinación logística**

- Crear rutas.
- Planificar rutas.
- Optimizar recorridos.
- Asignar choferes.
- Asignar vehículos.
- Modificar rutas.
- Reprogramar entregas.

**Monitoreo GPS**

- Consultar ubicación de choferes autorizados.
- Seleccionar y seguir vehículos.
- Consultar recorridos e incidencias conforme a permisos.

**Administración de catálogo**

- Crear productos.
- Editar características.
- Administrar variantes dimensionales.
- Actualizar fotografías.

Implementar permisos granulares en backend, aunque la interfaz permita asignarlos mediante grupos.

No conceder automáticamente permisos administrativos o acceso a costos al asignar una función adicional.

## 6.3 Administrador principal

El administrador principal será una cuenta protegida.

Solamente este administrador podrá:

- Asignar roles principales.
- Asignar permisos adicionales.
- Revocar permisos adicionales.
- Administrar autorizaciones críticas.
- Gestionar el acceso administrativo de otros empleados.

Otros administradores no podrán eliminar, desactivar, degradar ni modificar los permisos del administrador principal.

Impedir escalamiento de privilegios.

Auditar cualquier modificación de roles y permisos.

Los cambios de autorización deberán aplicarse a sesiones existentes sin depender exclusivamente de esperar la expiración del JWT. Implementar un mecanismo compatible con la arquitectura actual.

## 6.4 Matriz definitiva de permisos

Leyenda:

- Sí: permiso incluido por defecto.
- No: permiso no asignado.
- Extra: permiso adicional configurable.
- Propios: acceso exclusivo a registros asignados o propios.
- Solicitud: requiere aprobación administrativa.
- Limitado: sujeto a reglas del flujo operativo.

| Funcionalidad | Administrador | Ventas | Bodeguero | Chofer |
|---|---|---|---|---|
| Consultar inventario | Sí | Sí | Sí | No |
| Crear y editar productos | Sí | Extra | Sí | No |
| Administrar variantes | Sí | Extra | Sí | No |
| Desactivar o eliminar productos | Sí | No | No | No |
| Registrar compras | Sí | Sí | No | No |
| Gestionar proveedores | Sí | Sí | No | No |
| Consultar historial de compras | Sí | Sí | Limitado | No |
| Confirmar recepción física | Sí | No | Sí | No |
| Registrar recepción parcial | Sí | No | Sí | No |
| Ingresar stock mediante flujo autorizado | Sí | No | Sí | No |
| Ajustar stock directamente | Sí | No | No | No |
| Solicitar ajustes de inventario | Sí | No | Solicitud | No |
| Aprobar o rechazar ajustes | Sí | No | No | No |
| Administrar espacios físicos | Sí | No | Sí | No |
| Trasladar materiales | Sí | No | Sí | No |
| Crear pedidos y clientes | Sí | Sí | No | No |
| Consultar pedidos | Sí | Sí | Sí | Propios |
| Reservar materiales | Sí | Sí | Limitado | No |
| Cancelar pedidos | Sí | Limitado | No | No |
| Modificar pedidos | Sí | Limitado | No | No |
| Consultar estados | Sí | Sí | Sí | Propios |
| Cortar materiales | Sí | No | Sí | No |
| Registrar retazos | Sí | No | Sí | No |
| Buscar retazos compatibles | Sí | Sí | Sí | No |
| Registrar mermas y descartes | Sí | No | Sí | No |
| Preparar pedidos | Sí | No | Sí | No |
| Preparar despachos | Sí | No | Sí | No |
| Confirmar retiro en bodega | Sí | Sí | Sí | No |
| Registrar retiro parcial | Sí | Sí | Sí | No |
| Asignar rutas, choferes y vehículos | Sí | Extra | Extra | Extra |
| Planificar y optimizar rutas | Sí | Extra | Extra | Extra |
| Modificar rutas asignadas | Sí | Extra | Extra | Extra |
| Monitorear estados de pedidos a domicilio | Sí | Sí | Sí | Propios |
| Consultar GPS de otros choferes | Sí | Extra | Extra | Extra |
| Consultar ruta propia | Sí | Extra | Extra | Sí |
| Iniciar y ejecutar ruta | Sí | Extra | Extra | Sí |
| Confirmar entrega a domicilio | Sí | Extra | Extra | Sí |
| Registrar foto, firma y GPS | Sí | Extra | Extra | Sí |
| Registrar incidentes | Sí | Extra | Extra | Sí |
| Registrar entregas fallidas | Sí | Extra | Extra | Sí |
| Reportar material devuelto | Sí | Limitado | Sí | Propios |
| Confirmar recepción de devoluciones | Sí | No | Sí | No |
| Confirmar retorno a bodega | Sí | Extra | Extra | Sí |
| Finalizar ruta | Sí | Extra | Extra | Sí |
| Consultar costos | Sí | Sí | No | No |
| Consultar dashboards administrativos | Sí | No | No | No |
| Exportar reportes administrativos | Sí | No | No | No |
| Consultar bandeja operativa | Sí | Sí | Sí | Sí |
| Administrar usuarios y roles | Principal | No | No | No |
| Asignar permisos adicionales | Principal | No | No | No |
| Consultar auditoría general | Sí | No | No | No |
| Consultar historial propio autorizado | Sí | Sí | Sí | Sí |

Los permisos limitados nunca deben permitir saltarse reglas de negocio.

Por ejemplo, el administrador tampoco debe poder cancelar ordinariamente un pedido que se encuentra en una ruta activa si esto compromete la consistencia del inventario.

## 6.5 Migración de roles existentes

Inspeccionar los usuarios existentes y sus roles.

Diseñar una migración segura para retirar el rol Logística.

No convertir automáticamente a todos los antiguos usuarios de Logística en administradores.

Identificar qué permisos necesitan conservar y documentar cualquier asignación que requiera revisión manual.

Mantener trazabilidad de las cuentas existentes.

## 6.6 Seguridad efectiva

Los permisos deberán verificarse en:

- API Gateway.
- Microservicios correspondientes.
- Controladores.
- Servicios de negocio.
- Consultas de datos.
- WebSocket y conexiones de seguimiento.
- Frontend web.
- Aplicación móvil.

No utilizar únicamente botones ocultos como mecanismo de seguridad.

Implementar autorización por recurso.

Un chofer no podrá consultar rutas asignadas a otros empleados salvo que tenga expresamente el permiso correspondiente.

---

# 7. INVENTARIO Y CATÁLOGO VISUAL — PRIORIDAD CRÍTICA

## 7.1 Catálogo de productos

Transformar el inventario actual en un catálogo comercial visual sin eliminar ninguna funcionalidad operativa.

Implementar dos modos:

- Vista de tarjetas.
- Vista de tabla.

Cada tarjeta incluirá:

- Fotografía.
- Nombre.
- SKU.
- Categoría.
- Características principales.
- Variantes disponibles.
- Existencias.
- Disponibilidad.
- Material reservado.
- Retazos.
- Alerta de stock bajo.

La vista de tabla será más adecuada para administración y consultas masivas.

Permitir cambiar entre ambas vistas.

## 7.2 Categorías

Mantener las categorías existentes:

- Vidrio.
- Aluminio.
- Accesorios.

Conservar atributos técnicos específicos de cada material.

No mostrar campos de vidrio a productos que pertenecen a accesorios.

Adaptar formularios y filtros según la categoría.

## 7.3 Producto maestro y variantes dimensionales

Implementar una separación clara entre:

- Producto maestro.
- Variante dimensional.
- Existencia física.
- Pieza o retazo individual.

Un mismo producto puede tener diferentes medidas bajo la misma referencia comercial.

Ejemplo:

Producto maestro:

SKU: VID-TEM-001.

Variante A:

- Ancho: 3 m.
- Alto: 3 m.
- Cantidad: 3 unidades.

Variante B:

- Ancho: 5 m.
- Alto: 5 m.
- Cantidad: 3 unidades.

Ambas pertenecen al mismo producto comercial, pero representan existencias físicamente diferentes.

Utilizar identificadores internos únicos para las variantes.

No violar restricciones de unicidad del SKU.

Al registrar productos o compras, permitir:

- Seleccionar una medida existente.
- Registrar una medida nueva.
- Reutilizar medidas nominales.
- Consultar existencias por variante.

Validar la duplicación de variantes dimensionales equivalentes expresadas en diferentes unidades.

## 7.4 Unidades de inventario

Eliminar la posibilidad de registrar libremente tipos de unidades comerciales arbitrarias.

Todas las entradas físicas de productos deberán realizarse en cantidades de unidades completas.

Ejemplos:

- 10 planchas de vidrio.
- 15 perfiles de aluminio.
- 20 cerraduras.

Las unidades de medida de dimensiones físicas seguirán disponibles:

- Centímetros.
- Metros.

Conservar los atributos técnicos existentes que sean necesarios, incluyendo espesor cuando corresponda.

Para vidrio y aluminio, permitir registrar ancho y alto cuando representen correctamente el material. Revisar también las características de longitud y sección de perfiles para mantener la coherencia con el modelo real.

No confundir:

- Unidad física.
- Dimensión física.
- Área.
- Longitud.
- Equivalencia fraccionaria.

Normalizar las dimensiones internamente a una unidad canónica.

Utilizar precisión decimal adecuada, evitando errores de punto flotante en cálculos de inventario.

Mostrar las medidas al usuario en la unidad registrada o seleccionada según el flujo correspondiente.

## 7.5 Equivalencia de retazos

Inspeccionar exhaustivamente la fórmula existente en el backend.

El concepto funcional aprobado es que una pieza completa representa una unidad de inventario.

Ejemplo:

Plancha original:

30 × 30 cm = 900 cm² = 1 unidad.

Retazo restante:

27 × 30 cm = 810 cm².

Equivalencia:

810 / 900 = 0,9 unidades de la plancha original.

Conservar la fórmula existente si cumple correctamente las reglas de negocio.

Si necesita ajustes por la introducción de variantes, implementarlos de manera comprobada.

No calcular equivalencias mezclando planchas de dimensiones originales diferentes sin mantener su referencia.

No utilizar únicamente la equivalencia de área para determinar si un retazo es compatible.

Una pieza debe cumplir las dimensiones físicas solicitadas.

## 7.6 Fotografías

Cada producto maestro tendrá una fotografía principal.

Permitir cargarla desde:

- Cámara de Android.
- Galería del dispositivo.
- Selector de archivos de la aplicación web.

Permitir sustituirla cuando corresponda.

Implementar:

- Validación de formato.
- Validación de tamaño.
- Compresión.
- Generación de miniaturas.
- Carga diferida.
- Control de acceso.
- Imagen predeterminada cuando no exista fotografía.

Mantener las fotografías en almacenamiento persistente.

No incluir archivos de usuarios dentro de imágenes Docker efímeras.

Evaluar la solución existente antes de añadir infraestructura adicional.

Los backups deberán contemplar también este almacenamiento.

## 7.7 Filtros de inventario

Organizar filtros de manera clara.

Filtros principales:

- Todos.
- Vidrio.
- Aluminio.
- Accesorios.
- Disponible.
- Stock bajo.
- Agotado.

Filtros adicionales:

- SKU.
- Nombre.
- Variante dimensional.
- Espesor.
- Color.
- Tipo de material.
- Proveedor.
- Ubicación.
- Estado.
- Retazos disponibles.

Mostrar filtros técnicos únicamente cuando correspondan a la categoría seleccionada.

Incluir:

- Búsqueda.
- Contador de resultados.
- Filtros activos.
- Limpiar filtros.
- Paginación.
- Ordenamiento.

## 7.8 Ficha del producto

Al abrir un producto, mostrar:

- Información general.
- Fotografía.
- SKU.
- Características.
- Variantes.
- Existencias por ubicación.
- Unidades completas.
- Equivalencias disponibles.
- Retazos.
- Material reservado.
- Material preparado.
- Historial de movimientos.
- Historial de compras.
- Proveedores asociados.
- Pedidos relacionados.

Restringir información económica a administradores y Ventas.

## 7.9 Consistencia de inventario

Definir una única fuente de verdad para las existencias.

Conservar integridad entre inventario, retazos, ubicaciones y pedidos.

Evitar:

- Stock negativo.
- Doble descuento.
- Doble ingreso.
- Reservas simultáneas inconsistentes.
- Retazos duplicados.
- Conversión incorrecta de unidades.
- Pérdida de genealogía de piezas.
- Material disponible que realmente está reservado.
- Material contabilizado como disponible después de ser entregado.

Realizar operaciones idempotentes y transaccionalmente consistentes según la arquitectura existente.

---

# 8. COMPRAS Y PROVEEDORES

## 8.1 Registro reutilizable de proveedores

Crear o mejorar el módulo de proveedores.

Debe funcionar de manera similar al registro de clientes.

Información requerida:

- RUC o identificación aplicable.
- Nombre o razón social.
- Teléfono fijo o móvil.
- Correo electrónico.
- Persona de contacto.
- Dirección cuando sea necesaria.
- Estado del proveedor.

Permitir buscar y seleccionar proveedores existentes al registrar una compra.

No exigir repetir todos sus datos.

Evitar proveedores duplicados.

Un producto puede estar asociado a múltiples proveedores.

## 8.2 Historial de proveedores

La ficha de cada proveedor incluirá:

- Compras realizadas.
- Productos adquiridos.
- Fechas.
- Cantidades.
- Costos autorizados.
- Recepciones.
- Entregas parciales.
- Compras pendientes.
- Incidencias.
- Devoluciones cuando correspondan.

## 8.3 Flujo de compras

Ventas registra la compra.

Bodega confirma la recepción física del material.

El inventario aumenta únicamente cuando el material ha sido recibido físicamente y registrado correctamente.

Permitir recepciones parciales.

Ejemplo:

Compra de 20 planchas.

Primera recepción: 12 planchas.

Segunda recepción: 8 planchas.

El sistema deberá reflejar lo realmente recibido y lo pendiente.

Registrar:

- Proveedor.
- Fecha.
- Número de comprobante.
- Productos.
- Variantes.
- Cantidad comprada.
- Cantidad recibida.
- Costo.
- Ubicación asignada.
- Usuario responsable.

No duplicar ingresos al confirmar nuevamente una recepción.

## 8.4 Estados de compras

Implementar estados comprensibles y compatibles con el flujo actual:

- Registrada.
- Pendiente de recepción.
- Recibida parcialmente.
- Recibida completamente.
- Cancelada.
- Con incidencias.

Reutilizar estados existentes cuando sean equivalentes.

No incorporar facturación ni contabilidad completa dentro del alcance de esta actualización.

---

# 9. BODEGA Y ESPACIOS FÍSICOS

## 9.1 Estructura de almacenamiento

Actualmente existe una bodega con varios espacios físicos utilizables.

Conservar la posibilidad de compartir espacios entre diferentes productos.

Permitir administrar:

- Zonas.
- Racks.
- Estanterías.
- Espacios individuales.

Adaptar estos niveles al modelo existente sin introducir jerarquías innecesarias.

## 9.2 Administración de espacios

Permitir al bodeguero y administrador:

- Crear espacios.
- Editar espacios.
- Modificar sus características.
- Consultar materiales almacenados.
- Trasladar materiales.
- Desactivar o eliminar espacios permitidos.

Cada espacio tendrá:

- Código único.
- Nombre.
- Descripción.
- Tipo.
- Dimensiones físicas configurables.
- Capacidad configurable.
- Estado.
- Materiales almacenados.

## 9.3 Eliminación segura

No permitir eliminar espacios que contengan:

- Productos.
- Retazos.
- Material reservado.
- Pedidos preparados.
- Movimientos pendientes.

Mostrar exactamente qué material debe trasladarse antes de eliminar el espacio.

Preferir la desactivación cuando existan referencias históricas.

Conservar auditoría e historial.

## 9.4 Plano interactivo

Implementar dos vistas:

- Listado de espacios.
- Plano esquemático interactivo.

El plano permitirá visualizar gráficamente racks y zonas.

Al seleccionar un espacio, mostrar:

- Nombre.
- Código.
- Materiales existentes.
- Unidades.
- Retazos.
- Reservas.
- Capacidad.
- Estado.

Permitir configurar la disposición esquemática de los espacios sin necesidad de desarrollar un sistema CAD ni un plano arquitectónico avanzado.

Mostrar diferencias de disponibilidad mediante indicadores visuales accesibles.

No calcular porcentajes de ocupación ficticios.

Si la capacidad física no puede determinarse con los datos existentes, mostrar la capacidad configurada y la información conocida, indicando que falta información para calcular una ocupación fiable.

No mezclar dimensiones incompatibles de vidrio, perfiles y accesorios para generar un porcentaje engañoso.

## 9.5 Traslados

Registrar:

- Espacio de origen.
- Espacio de destino.
- Producto y variante.
- Pieza o retazo.
- Cantidad.
- Fecha y hora.
- Usuario responsable.
- Motivo cuando corresponda.

Un traslado no modifica la existencia total del producto.

Validar compatibilidad, disponibilidad y capacidad cuando exista una regla verificable.

---

# 10. AJUSTES DE INVENTARIO CON APROBACIÓN

El bodeguero no podrá modificar libremente las cantidades existentes.

Los cambios ordinarios deben producirse mediante:

- Recepciones.
- Cortes.
- Preparación.
- Retazos.
- Traslados.
- Devoluciones.
- Descartes autorizados.
- Entregas.

Para diferencias físicas o errores de inventario, implementar una solicitud de ajuste.

El formulario incluirá:

- Producto.
- Variante.
- Ubicación.
- Existencia registrada.
- Existencia física encontrada.
- Diferencia.
- Motivo obligatorio.
- Evidencia opcional.
- Usuario solicitante.
- Fecha.

Crear una bandeja administrativa de solicitudes.

Estados:

- Pendiente.
- Aprobada.
- Rechazada.
- Aplicada.
- Cancelada, cuando corresponda.

El administrador podrá aprobar o rechazar indicando una justificación.

No aplicar modificaciones al stock antes de la aprobación.

Al aprobar, verificar nuevamente la existencia actual para evitar aplicar un ajuste obsoleto.

Impedir aprobaciones duplicadas.

Registrar todos los cambios en auditoría.

---

# 11. PEDIDOS Y CLIENTES

## 11.1 Registro de pedidos

Ventas será responsable de crear los pedidos.

Los vendedores podrán consultar todos los pedidos y clientes de la empresa.

Mantener las modalidades:

- Retiro en bodega.
- Entrega a domicilio.

Permitir seleccionar clientes existentes.

Conservar historial de pedidos por cliente.

## 11.2 Material solicitado

Permitir pedidos de:

- Unidades completas.
- Material cortado a medida.

Para cortes, solicitar las dimensiones necesarias.

Mantener la unidad de medida correspondiente a la variante seleccionada y realizar conversiones internamente cuando sean necesarias.

Mostrar:

- Material solicitado.
- Cantidad.
- Variante.
- Medidas del corte.
- Disponibilidad.
- Retazos compatibles.
- Ubicación sugerida.

## 11.3 Priorización obligatoria de retazos

Cuando exista un retazo físicamente compatible y disponible, el sistema deberá priorizarlo sobre una pieza completa.

La selección debe realizarse según las reglas reales del backend.

Considerar:

- Categoría.
- Producto.
- Variante o características compatibles.
- Dimensiones.
- Espesor.
- Color.
- Acabado.
- Disponibilidad.
- Reserva.
- Ubicación.
- Merma de corte cuando aplique.

No permitir utilizar ordinariamente una plancha nueva si existe un retazo compatible.

Mostrar al bodeguero la pieza recomendada y su ubicación física.

Revalidar la disponibilidad al preparar el pedido.

No prometer una pieza continua sumando retazos incompatibles.

## 11.4 Preparación

El bodeguero podrá consultar los pedidos pendientes y prepararlos.

Permitir preparación completa o parcial.

Registrar qué materiales fueron seleccionados y preparados.

Antes de marcar como listo un pedido que incluye cortes de vidrio o aluminio, exigir el registro del material sobrante.

Opciones obligatorias:

- Existe retazo sobrante.
- No existe retazo sobrante.

Si existe:

- Registrar dimensiones reales.
- Calcular equivalencia.
- Vincularlo con la pieza original.
- Asignar ubicación.
- Registrar responsable y fecha.

Todo retazo físicamente existente se considera reutilizable, independientemente de su tamaño, salvo que sea identificado como merma o material inutilizable de acuerdo con el proceso.

No imponer un tamaño mínimo arbitrario.

No permitir avanzar sin completar el registro correspondiente.

Si no existe sobrante, registrar expresamente dicha condición.

Conservar el balance entre pieza original, material consumido, sobrante y merma.

## 11.5 Reservas de 72 horas

Mantener el plazo de reserva de tres días establecido por la empresa.

Mostrar:

- Fecha de creación.
- Fecha de vencimiento.
- Tiempo restante.
- Fecha prevista de retiro cuando aplique.

La fecha prevista de retiro debe respetar el plazo máximo vigente.

Implementar alertas de vencimiento.

No permitir que una operación automática duplique liberaciones de inventario.

Resolver la interacción entre vencimientos y pedidos en preparación, despachados o parcialmente entregados.

## 11.6 Estados y filtros

Simplificar la navegación de pedidos.

Filtros principales visibles:

- Todos.
- Pendientes.
- En preparación.
- Listos.
- Por retirar.
- En reparto.
- Entregados.
- Cancelados.

Incorporar búsqueda y filtros adicionales por fecha y cliente.

Los pedidos parciales deben identificarse mediante estados o indicadores claros.

Distinguir estados técnicos internos de los grupos visuales de filtros.

Estados funcionales a considerar:

- Pendiente de material.
- Reservado.
- En preparación.
- Preparado parcialmente.
- Preparado.
- Pendiente de retiro.
- Pendiente de asignación logística.
- En reparto.
- Entregado parcialmente.
- Entregado completamente.
- Cancelado.

Revisar los estados existentes antes de modificar las enumeraciones.

Evitar romper compatibilidad entre microservicios y aplicaciones.

## 11.7 Retiro en bodega

Cuando un cliente retire su pedido:

- Registrar los materiales entregados.
- Registrar cantidades entregadas.
- Registrar cantidades pendientes.
- Registrar fecha y responsable.
- Mantener historial de entregas.

Permitir múltiples retiros parciales.

El pedido seguirá activo hasta que se entregue completamente o expire/cancele su saldo pendiente.

No exigir que se entreguen todos los productos en una sola operación.

## 11.8 Entregas parciales

Crear una vista detallada del progreso.

Por cada línea de pedido, mostrar:

- Cantidad solicitada.
- Cantidad reservada.
- Cantidad preparada.
- Cantidad entregada.
- Cantidad pendiente.
- Cantidad cancelada, cuando aplique.

Impedir entregas superiores a las cantidades autorizadas.

Registrar cada entrega como un evento independiente.

No descontar nuevamente material que ya fue descontado en otra etapa del flujo.

## 11.9 Cancelaciones

Ventas y Administrador podrán cancelar pedidos dentro de las reglas autorizadas.

Solicitar motivo obligatorio.

Aplicar los siguientes comportamientos:

**Pedido reservado sin preparar**

Liberar las reservas correspondientes.

**Pedido cortado**

El material recuperable deberá regresar al inventario como retazo, conservando sus dimensiones reales y genealogía.

**Pedido preparado**

Reintegrar el material físicamente recuperado al inventario mediante el flujo de devolución correspondiente.

**Pedido en ruta activa**

No permitir cancelación ordinaria.

Gestionar incidencias, entregas fallidas, retornos y reprogramaciones mediante el flujo logístico.

**Pedido parcialmente entregado**

Cancelar únicamente el saldo pendiente autorizado.

No revertir entregas ya realizadas.

**Vencimiento automático**

Al cumplir las 72 horas, cancelar o liberar únicamente el saldo pendiente elegible.

Si existe material físicamente preparado, aplicar el flujo de devolución correspondiente y no registrarlo como disponible antes de que sea reintegrado físicamente.

Conservar todas las operaciones históricas.

No eliminar el pedido de la base de datos.

## 11.10 Despacho, entrega y finalización de ruta

Mantener estos conceptos diferenciados:

Despacho: salida física del material de bodega.

Entrega: recepción del material por parte del cliente.

Finalización de ruta: regreso del vehículo a bodega y cierre del recorrido.

No utilizar estos conceptos como sinónimos.

El despacho puede conservarse como entidad o evento operativo sin duplicar innecesariamente los estados visibles del pedido.

Un pedido puede tener varios despachos y varias entregas parciales.

---

# 12. LOGÍSTICA, VEHÍCULOS Y RUTAS

## 12.1 Gestión de vehículos

Implementar un catálogo de vehículos de la empresa.

Campos:

- Placa.
- Identificación o nombre.
- Modelo.
- Estado.
- Disponibilidad.

No incorporar capacidad de carga, combustible, kilometraje ni mantenimiento dentro del alcance actual.

Permitir asignar un vehículo a una ruta.

Impedir asignaciones simultáneas incompatibles del mismo vehículo o chofer.

Conservar historial de asignaciones.

## 12.2 Coordinación logística

Los administradores y usuarios con permiso adicional de coordinación logística podrán:

- Consultar pedidos listos para despacho.
- Crear rutas.
- Seleccionar pedidos.
- Asignar chofer.
- Asignar vehículo.
- Optimizar recorridos.
- Modificar rutas autorizadas.
- Reprogramar entregas.
- Consultar incidencias.

Un bodeguero con permisos de coordinación y conducción podrá asignarse una ruta a sí mismo.

No exigir un rol independiente de Logística.

## 12.3 Optimización de rutas

Conservar y revisar el algoritmo Greedy existente.

No reemplazarlo por una solución diferente sin justificar técnicamente la necesidad.

Validar:

- Punto de salida.
- Destinos.
- Orden de paradas.
- Punto de retorno.
- Distancias.
- Tiempos estimados.
- Paradas pendientes.
- Incidencias.
- Reoptimización cuando corresponda.

Registrar la secuencia original y la optimizada.

Diferenciar ahorro estimado de ahorro real medido.

No presentar la heurística Greedy como garantía de óptimo global.

## 12.4 Ejecución de ruta

El chofer consultará exclusivamente sus rutas asignadas, salvo permisos adicionales explícitos.

Podrá:

- Consultar vehículo.
- Consultar paradas.
- Iniciar ruta.
- Visualizar recorrido.
- Registrar llegada.
- Registrar entrega.
- Registrar entrega parcial.
- Registrar entrega fallida.
- Registrar incidentes.
- Reportar material pendiente de devolución.
- Iniciar retorno a bodega.
- Confirmar retorno.
- Finalizar ruta.

Implementar una interfaz móvil cómoda y segura, evitando interacciones innecesarias mientras conduce.

## 12.5 Retorno obligatorio a bodega

Una ruta no podrá finalizar únicamente porque se completaron todas las entregas.

Después de finalizar las paradas, el vehículo deberá regresar obligatoriamente a bodega.

Flujo:

1. Ruta asignada.
2. Salida de bodega.
3. Ruta en ejecución.
4. Entregas realizadas o intentos registrados.
5. Retorno a bodega.
6. Llegada a bodega.
7. Cierre definitivo de ruta.

Los pedidos podrán estar entregados completamente mientras la ruta permanezca activa.

Implementar una geocerca configurable alrededor de la bodega.

Utilizar inicialmente 100 metros como valor predeterminado.

Validar el retorno con datos GPS reales, recientes y suficientemente precisos.

No finalizar automáticamente una ruta por una coordenada antigua o simulada.

Mostrar al chofer el resultado de la validación.

Las excepciones, por ejemplo una avería, deberán ser justificadas y gestionadas por un administrador autorizado, conservando auditoría.

No liberar el vehículo para otra ruta mientras la anterior permanezca abierta, salvo una excepción administrativa controlada.

---

# 13. MAPAS Y SELECCIÓN DE DESTINOS

## 13.1 Dirección de entrega

Eliminar la duplicación de campos de dirección durante la creación de pedidos a domicilio.

La ubicación seleccionada en el mapa será la fuente principal de coordenadas.

Mostrar la dirección obtenida mediante geocodificación inversa cuando esté disponible.

No exigir volver a escribirla manualmente.

Permitir:

- Buscar una ubicación.
- Navegar por el mapa.
- Colocar el marcador.
- Modificar el marcador.
- Confirmar la ubicación.

Si el servicio de geocodificación falla, conservar las coordenadas válidas y mostrar el estado correspondiente.

## 13.2 Selección mediante doble toque

En Android, implementar selección manual del destino mediante doble toque.

En web, implementar el equivalente mediante doble clic.

Evitar conflictos con el zoom predeterminado del mapa.

El doble toque deberá colocar o mover el marcador.

No guardar automáticamente la dirección.

Exigir una confirmación explícita.

Mantener una forma alternativa accesible de seleccionar la ubicación.

## 13.3 Contacto de entrega

Al registrar un pedido a domicilio, solicitar el contacto previsto para recibirlo.

Registrar los datos necesarios para comunicarse con esa persona.

Permitir consultar o llamar al contacto desde la aplicación móvil de manera segura.

Al confirmar la entrega, registrar quién recibió realmente el material:

- Nombres.
- Teléfono.
- Cédula.

Conservar tanto el contacto previsto como el receptor real.

No sobrescribir el contacto original.

Mostrar en el historial del pedido si la persona que recibió coincide con la inicialmente registrada o si fue una persona distinta.

Validar los datos de identificación conforme a las reglas aplicables, sin inventar información.

## 13.4 Monitoreo de choferes

Al seleccionar un chofer en el mapa:

- Centrar automáticamente su ubicación.
- Realizar zoom adecuado.
- Resaltar su vehículo.
- Mostrar información relevante.
- Previsualizar su ruta.
- Activar seguimiento automático continuo.

Permitir salir del seguimiento y volver a la vista general.

Si el usuario manipula manualmente el mapa, proporcionar una opción clara para retomar el seguimiento.

Mostrar:

- Ubicación.
- Última actualización.
- Estado de conexión.
- Ruta.
- Vehículo.
- Próxima parada.
- Entregas realizadas.
- Incidencias.

Restringir el acceso al administrador y usuarios con permiso GPS.

---

# 14. GPS REAL Y SEGUIMIENTO DE VEHÍCULOS — PRIORIDAD CRÍTICA

Actualmente el movimiento de los choferes parece automático o simulado, en lugar de corresponder correctamente al GPS del celular.

Investigar la causa real antes de implementar correcciones.

Revisar:

- Fuentes de coordenadas.
- Datos simulados.
- Timers.
- Interpolación de posiciones.
- Animaciones.
- WebSocket.
- Actualizaciones de estado.
- Permisos Android.
- Geolocalización en segundo plano.
- Fecha de las coordenadas.
- Precisión GPS.
- Identificación de usuario.
- Identificación de ruta.
- Persistencia backend.

Eliminar movimientos simulados en producción.

No utilizar coordenadas generadas a partir de una ruta planificada como si fueran la posición real del vehículo.

Distinguir visualmente:

- Ruta planificada.
- Recorrido real.
- Posición actual observada.
- Última posición conocida.
- Estado sin señal.

## 14.1 Seguimiento en segundo plano

El seguimiento GPS deberá funcionar durante rutas activas, incluso cuando la pantalla del celular esté apagada.

Implementar el mecanismo adecuado para las versiones Android soportadas.

Revisar:

- Permisos de ubicación.
- Permisos de segundo plano cuando correspondan.
- Foreground service de ubicación.
- Notificación persistente.
- Restricciones de batería.
- Ciclo de vida de la aplicación.
- Recuperación de sesiones de ruta.

Informar claramente al empleado cuando el seguimiento esté activo.

El seguimiento deberá limitarse a las rutas laborales activas autorizadas.

No rastrear empleados fuera de sus funciones logísticas.

Al finalizar la ruta, detener el seguimiento correspondiente.

## 14.2 Optimización de datos y batería

Implementar una estrategia eficiente de muestreo y envío de posiciones.

Evaluar:

- Frecuencia de actualización.
- Distancia mínima entre posiciones.
- Velocidad.
- Estado de movimiento.
- Precisión.
- Disponibilidad de Internet.
- Consumo de batería.

Utilizar intervalos adaptativos o una estrategia equivalente técnicamente justificada.

Evitar transmitir coordenadas idénticas o innecesarias continuamente.

No sacrificar la calidad del seguimiento operativo.

Documentar la estrategia elegida y sus parámetros configurables.

## 14.3 Funcionamiento sin Internet

Si el dispositivo pierde conexión, deberá continuar registrando la ruta localmente.

Implementar una cola persistente de coordenadas pendientes.

Cada registro incluirá:

- Identificador único.
- Ruta.
- Fecha y hora de captura.
- Latitud.
- Longitud.
- Precisión.
- Información adicional necesaria.

Cuando se restablezca Internet:

- Sincronizar posiciones pendientes.
- Mantener el orden cronológico.
- Evitar registros duplicados.
- Conservar la fecha original de captura.
- Distinguir posiciones históricas recibidas con retraso de la posición actual.

No sustituir posiciones antiguas por datos inventados.

Mostrar al usuario si existen registros pendientes de sincronizar.

Revisar también qué evidencias e incidencias pueden almacenarse localmente de forma segura para evitar pérdida de información.

## 14.4 Retención de historial

Conservar el historial detallado de recorridos GPS durante un año.

Implementar un mecanismo controlado de retención.

No eliminar indebidamente las evidencias de entrega, auditorías o registros de pedidos que deban conservarse por otras razones.

Permitir mantener indicadores agregados históricos cuando no requieran conservar coordenadas individuales.

Optimizar índices, consultas y almacenamiento para no afectar los recursos de la VPS.

## 14.5 Alertas GPS

Conservar la alerta de desviación superior a 150 metros entre el destino y la evidencia de entrega, según el requisito existente.

La alerta deberá registrarse sin bloquear automáticamente la entrega únicamente por superar esa distancia.

Mostrar las alertas a:

- Administrador.
- Ventas.
- Usuarios con permiso de coordinación logística.

Ventas podrá conocer la existencia de una incidencia del pedido sin necesariamente tener acceso al mapa de seguimiento en tiempo real.

El acceso a coordenadas y seguimiento continuo seguirá sujeto al permiso GPS.

Agregar alertas de:

- Dispositivo sin señal.
- Posición desactualizada.
- Baja precisión.
- Incidencias durante la entrega.
- Retorno pendiente.
- Entrega fallida.

Evitar alertas falsas o repetitivas.

---

# 15. EVIDENCIAS DE ENTREGA

Al confirmar una entrega a domicilio, conservar:

- Fotografía.
- Firma.
- Coordenadas GPS.
- Fecha y hora.
- Chofer.
- Ruta.
- Vehículo.
- Pedido.
- Material entregado.
- Cantidad.
- Identificación de quien recibe.

Los datos del receptor real incluirán:

- Nombres.
- Teléfono.
- Cédula.

Permitir entregas parciales.

Mostrar claramente qué productos fueron recibidos y cuáles permanecen pendientes.

Registrar incidencias y motivos de entregas fallidas.

Mantener fotografías y firmas en almacenamiento persistente y protegido.

No almacenar datos personales innecesarios en logs.

Restringir el acceso a evidencias según los permisos.

No generar evidencias ficticias ni coordenadas falsas.

---

# 16. DASHBOARDS ADMINISTRATIVOS

## 16.1 Objetivo

Crear un módulo integral de inteligencia empresarial que permita al administrador tomar decisiones con información real, actual e histórica.

Los dashboards serán exclusivos del administrador.

No mostrar indicadores financieros, estadísticas administrativas o reportes empresariales completos a empleados no autorizados.

Implementar una pantalla inicial administrativa y un módulo específico de navegación para explorar los diferentes dashboards.

No incluir:

- Historias de usuario del proyecto.
- Sprints.
- Cobertura de código.
- Métricas académicas.
- Calidad del software.
- Resultados de pruebas de programación.
- Indicadores del Capstone como si fueran datos empresariales.

Conservar comparaciones históricas reales del negocio.

## 16.2 Dashboard general

Mostrar inicialmente seis indicadores principales:

- Pedidos activos.
- Productos con stock bajo.
- Retazos disponibles.
- Entregas exitosas.
- Rutas activas.
- Solicitudes de ajuste pendientes.

Agregar:

- Evolución de pedidos.
- Alertas importantes.
- Compras pendientes.
- Situación general de inventario.
- Resumen logístico.

Priorizar información accionable.

## 16.3 Dashboard de inventario

Incluir:

- Productos activos.
- Existencias por categoría.
- Existencias por variante.
- Stock bajo.
- Agotados.
- Material sin ubicación.
- Material reservado.
- Material preparado.
- Movimientos de inventario.
- Antigüedad del material.
- Productos de baja rotación.
- Exactitud de inventario.
- Recepciones y ajustes.

Mostrar magnitudes separadas:

- Unidades físicas.
- Unidades equivalentes.
- Metros cuadrados de vidrio.
- Magnitudes correspondientes a aluminio.
- Unidades de accesorios.

No sumar indiscriminadamente magnitudes incompatibles.

## 16.4 Dashboard de retazos

Incluir:

- Retazos disponibles.
- Retazos generados.
- Retazos reutilizados.
- Antigüedad.
- Material recuperado.
- Aprovechamiento.
- Merma.
- Cumplimiento de priorización.
- Distribución por categoría.
- Distribución por producto.
- Evolución histórica.

Clasificar antigüedad:

- 0–30 días.
- 31–60 días.
- 61–90 días.
- Más de 90 días.

Distinguir métricas basadas en número de piezas de métricas basadas en área o longitud.

## 16.5 Dashboard de clientes

Incluir:

- Clientes activos.
- Clientes nuevos.
- Clientes recurrentes.
- Número de pedidos por cliente.
- Frecuencia de pedidos.
- Productos solicitados.
- Pedidos completados.
- Pedidos cancelados.
- Entregas parciales.
- Pedidos pendientes de retiro.
- Preferencias de retiro o domicilio.
- Evolución histórica de demanda.

Permitir identificar clientes y productos relevantes.

No denominar ingresos o ventas monetarias a datos que no representen transacciones económicas reales registradas.

## 16.6 Dashboard de proveedores

Incluir:

- Proveedores activos.
- Historial de compras.
- Compras por proveedor.
- Productos suministrados.
- Cantidades compradas.
- Recepciones pendientes.
- Recepciones parciales.
- Compras completadas.
- Incidencias.
- Devoluciones.
- Tiempos de recepción.
- Costos históricos cuando existan.

Medir cumplimiento de fechas únicamente cuando se disponga de una fecha comprometida verificable.

No inventar porcentajes de cumplimiento sin datos suficientes.

## 16.7 Dashboard de pedidos

Incluir:

- Pedidos activos.
- Pendientes de material.
- Pendientes de preparación.
- Preparados.
- Por retirar.
- En reparto.
- Entregados parcialmente.
- Entregados completamente.
- Cancelados.
- Reservas vencidas.
- Reservas próximas a vencer.
- Tiempo de preparación.
- Tiempo de entrega.
- Motivos de cancelación.
- Pedidos pendientes de asignación logística.

Permitir analizar cuellos de botella operativos.

## 16.8 Dashboard de logística

Incluir:

- Rutas activas.
- Rutas finalizadas.
- Rutas pendientes de retorno.
- Entregas exitosas.
- Entregas fallidas.
- Entregas parciales.
- Incidencias.
- Alertas GPS.
- Vehículos disponibles.
- Vehículos asignados.
- Entregas por chofer.
- Entregas por jornada.
- Tiempo promedio por parada.
- Tiempo promedio de entrega.
- Duración de rutas.
- Tiempo de retorno a bodega.
- Distancia planificada.
- Distancia real cuando pueda medirse.
- Reducción estimada de distancia.
- Reducción estimada de tiempo.
- Evidencias digitales completas.

Diferenciar:

- Tiempo de conducción.
- Tiempo de atención en destino.
- Tiempo total de entrega.
- Tiempo total de ruta.
- Tiempo de retorno.

Registrar eventos de inicio y finalización necesarios para obtener estos indicadores.

No asumir que la diferencia entre dos posiciones GPS representa automáticamente el tiempo de atención al cliente.

## 16.9 Indicadores y fórmulas

Implementar los indicadores aprobados en el documento Word.

Entre ellos:

- Aprovechamiento de retazos.
- Merma.
- Exactitud de inventario.
- Material sin ubicación.
- Pedidos completados.
- Pedidos pendientes.
- Reservas vencidas.
- Tiempos de preparación.
- Entregas exitosas.
- Entregas fallidas.
- Evidencia digital.
- Desviación GPS.
- Optimización de rutas.

Documentar para cada indicador:

- Nombre.
- Definición.
- Fórmula.
- Numerador.
- Denominador.
- Unidad.
- Fuente de datos.
- Periodo.
- Exclusiones.
- Frecuencia de actualización.

Evitar divisiones por cero.

Mostrar “Sin datos” o “Información insuficiente” cuando no exista una base válida de cálculo.

Las metas indicadas en los PDF son referencias propuestas, no resultados empresariales verificados.

Permitir configurarlas cuando se encuentre justificado dentro del modelo existente.

## 16.10 Filtros y navegación

Permitir:

- Hoy.
- Semana.
- Mes.
- Rango personalizado.

Filtros según dashboard:

- Categoría.
- Producto.
- Variante.
- Proveedor.
- Cliente.
- Bodega.
- Espacio.
- Chofer.
- Vehículo.
- Estado.

Utilizar la zona horaria correspondiente a Ecuador para agrupaciones operativas, conservando timestamps consistentes en backend.

Cada indicador debe permitir navegar hacia el listado filtrado de registros que lo componen cuando corresponda.

## 16.11 Exportaciones

Permitir exportar reportes en:

- Excel.
- PDF.

Las exportaciones deberán respetar:

- Filtros seleccionados.
- Periodo.
- Permisos.
- Unidades.
- Definiciones de indicadores.
- Fecha de generación.

No incorporar información sensible de usuarios o clientes que no sea necesaria para el reporte.

## 16.12 Ahorro económico pendiente

No implementar todavía una calculadora definitiva de ahorro monetario por reutilización de retazos.

Dejar documentada esta funcionalidad como pendiente de definición de:

- Costo de reposición.
- Método de valoración.
- Sustitución efectiva de material.
- Metas económicas.

Se pueden implementar las métricas físicas de material recuperado.

No presentar estimaciones monetarias ficticias.

---

# 17. PANTALLAS INICIALES OPERATIVAS POR ROL

Los empleados no tendrán acceso a dashboards administrativos completos.

Implementar bandejas operativas personalizadas según sus permisos.

## 17.1 Ventas

Mostrar:

- Pedidos activos.
- Pedidos por retirar.
- Entregas parciales.
- Reservas próximas a vencer.
- Pedidos con incidencias.
- Compras pendientes.
- Accesos rápidos para registrar pedidos, clientes y compras.

Permitir consultar todos los pedidos de la empresa.

## 17.2 Bodeguero

Mostrar:

- Pedidos pendientes de preparación.
- Compras por recibir.
- Recepciones parciales.
- Despachos pendientes.
- Material por devolver.
- Alertas de inventario.
- Solicitudes de ajuste propias.
- Accesos rápidos a espacios, movimientos y retazos.

## 17.3 Chofer

Mostrar:

- Ruta asignada.
- Vehículo asignado.
- Próxima entrega.
- Entregas pendientes.
- Entregas realizadas.
- Incidencias.
- Estado GPS.
- Estado de sincronización.
- Retorno pendiente a bodega.

## 17.4 Permisos adicionales

Cuando un empleado tenga permisos adicionales, incorporar únicamente los accesos y tareas correspondientes.

No crear varias sesiones o exigir cambiar de rol.

---

# 18. NOTIFICACIONES INTERNAS Y PUSH

Implementar un centro de notificaciones internas en web y Android.

Incluir notificaciones push en Android.

Eventos prioritarios:

- Nuevo pedido.
- Pedido pendiente de preparación.
- Pedido listo.
- Pedido pendiente de retiro.
- Reserva próxima a vencer.
- Reserva vencida.
- Compra pendiente de recepción.
- Stock bajo.
- Ajuste de inventario solicitado.
- Ajuste aprobado.
- Ajuste rechazado.
- Ruta asignada.
- Ruta modificada.
- Entrega completada.
- Entrega fallida.
- Incidencia registrada.
- Alerta GPS.
- Retorno pendiente.
- Retazos antiguos.

Enviar cada notificación únicamente a usuarios autorizados.

Permitir:

- Marcar como leída.
- Consultar historial.
- Acceder al registro relacionado.
- Distinguir tipos de notificación.
- Gestionar preferencias cuando corresponda.

Evitar notificaciones duplicadas.

Implementar las notificaciones push utilizando una solución compatible con Android y la arquitectura existente, preferentemente Firebase Cloud Messaging si no existe ya otra solución adecuada.

Documentar las credenciales o configuraciones externas necesarias.

No incorporar credenciales privadas del servicio de notificaciones en el código de la aplicación.

No declarar que las notificaciones push funcionan si no se dispone de las configuraciones externas y no se han realizado pruebas reales.

---

# 19. AUDITORÍA Y TRAZABILIDAD

Registrar operaciones críticas:

- Cambios de usuarios.
- Cambios de roles.
- Cambios de permisos.
- Creación y edición de productos.
- Modificación de variantes.
- Compras.
- Recepciones.
- Movimientos.
- Ajustes.
- Aprobaciones.
- Reservas.
- Cancelaciones.
- Cortes.
- Retazos.
- Despachos.
- Entregas.
- Incidencias.
- Asignaciones de rutas.
- Retornos.
- Cierres de ruta.
- Excepciones administrativas.

Cada registro deberá incluir, cuando corresponda:

- Usuario.
- Fecha.
- Entidad.
- Acción.
- Identificador.
- Valores relevantes anteriores y posteriores.
- Motivo.
- Resultado.

Proteger la auditoría contra modificaciones no autorizadas.

No almacenar contraseñas, JWT ni secretos.

Permitir consultas administrativas mediante filtros.

---

# 20. MIGRACIONES Y DATOS DE PRUEBA

Actualmente parte de la información del inventario corresponde a datos de prueba.

Existe autorización funcional para identificar y sustituir los datos de prueba incompatibles con la nueva estructura de inventario.

Esto no constituye autorización para borrar indiscriminadamente la base de datos de producción.

Antes de modificar datos:

- Identificar registros conflictivos.
- Clasificar datos reales y datos de prueba.
- Analizar relaciones.
- Identificar dependencias entre servicios.
- Diseñar una estrategia de migración.
- Generar un respaldo antes de operaciones destructivas autorizadas.
- Documentar qué registros necesitan sustitución.

Implementar nuevas migraciones Flyway.

No modificar migraciones ya aplicadas ni sus checksums.

No inventar dimensiones físicas de productos existentes.

Cuando no sea posible convertir un registro correctamente, marcarlo para revisión o incluirlo en un procedimiento explícito de sustitución de datos de prueba.

Crear un seeder de prueba coherente con el nuevo modelo.

Debe permitir probar:

- Vidrios con diferentes variantes.
- Perfiles de aluminio.
- Accesorios.
- Proveedores.
- Clientes.
- Compras.
- Recepciones parciales.
- Bodega.
- Espacios compartidos.
- Retazos.
- Reservas.
- Pedidos.
- Cortes.
- Entregas parciales.
- Rutas.
- Vehículos.
- Usuarios con permisos adicionales.
- Solicitudes de ajuste.
- Notificaciones.

El seeder deberá ser reproducible y no sobrescribir automáticamente información existente.

No habilitarlo automáticamente en producción.

---

# 21. COMPATIBILIDAD CON POSTGIS Y PRODUCCIÓN

Conservar la corrección existente de Hibernate Spatial y PostgreSQL JDBC.

La base de datos actual de producción tiene PostGIS instalado dentro del esquema logistica.

La solución implementada permite utilizar:

currentSchema=logistica,public

Mantener:

- Hibernate ddl-auto=validate.
- Compatibilidad con PostGIS en logistica.
- Compatibilidad con PostGIS en public para instalaciones nuevas.
- Migraciones históricas.
- Callback Flyway correspondiente.
- Validación de tipos espaciales.
- Geometrías Point con SRID 4326.
- Índices espaciales.
- Funciones geoespaciales.

No trasladar la extensión PostGIS innecesariamente.

No ejecutar:

- DROP EXTENSION postgis CASCADE.
- Flyway clean.
- Flyway repair para ocultar incompatibilidades.
- ddl-auto=create-drop.
- Eliminación de volúmenes.
- Modificaciones directas de catálogos PostgreSQL.

Revisar que los cambios logísticos mantengan el funcionamiento correcto de las geometrías y las consultas espaciales.

---

# 22. RENDIMIENTO Y RECURSOS

La VPS dispone de 2 vCPU y 8 GB de RAM y aloja dos proyectos empresariales.

Evitar introducir infraestructura innecesaria.

Preferir ampliar los microservicios existentes antes de crear nuevos servicios para dashboards o notificaciones.

Implementar:

- Consultas paginadas.
- Agregaciones SQL eficientes.
- Índices adecuados.
- Carga diferida.
- Miniaturas.
- Optimización de imágenes.
- Caché controlada cuando sea segura.
- Reducción de polling innecesario.
- Reutilización de conexiones.
- Límites de consultas.
- Manejo eficiente de WebSocket.
- Control de frecuencia de telemetría GPS.
- Retención de datos.

Evitar descargar listas completas repetidamente.

No bloquear la aplicación mientras se calculan reportes complejos.

No almacenar grandes cantidades de datos simulados.

Conservar los presupuestos de memoria actuales salvo que existan pruebas que justifiquen cambios.

Medir:

- Memoria RAM por servicio.
- CPU.
- Tiempos de respuesta.
- Consumo de almacenamiento.
- Rendimiento de consultas.
- Reinicios.
- OOMKilled.
- Rendimiento de sincronización GPS.

---

# 23. PRUEBAS OBLIGATORIAS

## 23.1 Backend

Ejecutar pruebas unitarias, de integración y regresión.

Utilizar PostgreSQL y PostGIS reales para funcionalidades dependientes de estas tecnologías.

Verificar:

- Roles.
- Permisos adicionales.
- Protección del administrador principal.
- Revocación de permisos.
- Restricciones de acceso.
- Variantes.
- Conversión de dimensiones.
- Equivalencias.
- Recepciones parciales.
- Reservas.
- Cortes.
- Retazos.
- Ajustes.
- Aprobaciones.
- Cancelaciones.
- Entregas parciales.
- Retorno obligatorio.
- Asignación de vehículos.
- Sincronización GPS.
- Indicadores.
- Auditoría.

## 23.2 Casos críticos de inventario

Probar expresamente:

1. Dos variantes con diferente tamaño bajo un producto maestro.
2. Registro de medidas equivalentes expresadas en cm y m.
3. Compra de unidades completas.
4. Recepción parcial.
5. Corte de una pieza.
6. Registro de retazo.
7. Equivalencia correcta.
8. Priorización de un retazo compatible.
9. Ausencia de retazos compatibles.
10. Cancelación de pedido cortado.
11. Devolución de material preparado.
12. Liberación de reserva.
13. Vencimiento de saldo pendiente.
14. Prevención de doble descuento.
15. Operaciones concurrentes.
16. Aprobación de ajuste sin duplicación.

## 23.3 Casos críticos de logística

Probar:

- Vendedor con permiso adicional de chofer.
- Bodeguero con permiso de coordinación.
- Autoasignación autorizada.
- Chofer sin acceso a rutas ajenas.
- Vehículo ocupado.
- Entrega parcial.
- Entrega fallida.
- Incidente.
- Última entrega completada con ruta todavía activa.
- Intento de finalizar fuera de la geocerca.
- Retorno válido.
- Coordenadas desactualizadas.
- GPS con baja precisión.
- Dispositivo sin Internet.
- Registro local de ruta.
- Sincronización posterior.
- Prevención de coordenadas duplicadas.
- Detención del seguimiento al finalizar la ruta.

## 23.4 Pruebas web

Probar todas las pantallas en:

- Escritorio.
- Tablet.
- Pantallas pequeñas.
- Tema claro.
- Tema oscuro.
- Tema automático.

Verificar formularios, filtros, navegación, permisos y exportaciones.

## 23.5 Pruebas Android

Ejecutar:

flutter pub get

flutter analyze

flutter test

flutter build apk --release

Utilizar las variables y parámetros de compilación reales del proyecto.

La versión de producción debe conectarse exclusivamente al API Gateway:

https://api.mateovghost.com

Conservar:

- applicationId.
- Configuración de firma.
- Keystore existente.
- Compatibilidad con futuras actualizaciones.
- Configuración segura HTTPS.

Incrementar versionCode y versionName de manera coherente cuando corresponda.

Realizar pruebas reales en un dispositivo o emulador Android.

El seguimiento con pantalla apagada, la precisión GPS y las notificaciones push deberán verificarse en dispositivos compatibles.

No afirmar que estos casos se superaron si no pudieron ejecutarse.

## 23.6 Pruebas de seguridad

Verificar:

- Acceso directo a endpoints no autorizados.
- Escalamiento de privilegios.
- Acceso a rutas ajenas.
- Acceso a costos sin permiso.
- Modificación del administrador principal.
- Acceso a documentos y fotografías.
- JWT inválidos.
- JWT expirados.
- Revocación de permisos.
- Carga de archivos maliciosos.
- Validación de datos.
- Exposición accidental de información personal.

---

# 24. PLAN DE IMPLEMENTACIÓN POR FASES

## Fase 0 — Auditoría

Inspeccionar código, arquitectura, datos y funcionalidades existentes.

Generar un diagnóstico y mapa de dependencias.

## Fase 1 — Sistema visual y validaciones

- Sistema de diseño.
- Tema claro/oscuro/automático.
- Organización general.
- Validaciones.
- Navegación web y Android.

## Fase 2 — Roles y permisos

- Cuatro roles principales.
- Permisos adicionales.
- Protección del administrador principal.
- Migración de usuarios.
- Autorización backend.
- Navegación dinámica.

## Fase 3 — Inventario

- Producto maestro.
- Variantes.
- Dimensiones.
- Unidades.
- Catálogo.
- Fotografías.
- Filtros.
- Equivalencias.

## Fase 4 — Compras, proveedores y bodega

- Proveedores.
- Historial.
- Recepciones.
- Espacios físicos.
- Plano interactivo.
- Traslados.
- Ajustes con aprobación.

## Fase 5 — Pedidos y retazos

- Reservas.
- Preparación.
- Priorización.
- Registro de sobrantes.
- Entregas parciales.
- Retiro.
- Cancelaciones.
- Consistencia de inventario.

## Fase 6 — Logística

- Vehículos.
- Permisos logísticos.
- Rutas.
- Optimización.
- Mapas.
- Seguimiento GPS real.
- Segundo plano.
- Sincronización sin Internet.
- Retorno obligatorio.
- Evidencias.

## Fase 7 — Dashboards

- General.
- Inventario.
- Retazos.
- Clientes.
- Proveedores.
- Pedidos.
- Logística.
- Filtros.
- Reportes.

## Fase 8 — Bandejas y notificaciones

- Pantallas operativas.
- Notificaciones internas.
- Push Android.
- Historial.
- Auditoría.

## Fase 9 — QA y producción

- Pruebas integrales.
- Regresión.
- Seguridad.
- Rendimiento.
- Migraciones.
- Imágenes Docker.
- APK.
- Documentación.

Puedes reorganizar tareas dentro de las fases cuando existan dependencias técnicas justificadas.

No omitir requisitos silenciosamente.

---

# 25. DESPLIEGUE Y VERSIONAMIENTO

Conservar GitHub Actions y GHCR.

Construir las imágenes Docker mediante runners alojados por GitHub.

No compilar todos los microservicios directamente en la VPS.

Utilizar una etiqueta inmutable común:

sha-SHA_COMPLETO_DEL_COMMIT

Verificar la publicación de las ocho imágenes de aplicación antes de recomendar un redeploy.

Conservar:

- compose.prod.yaml.
- Configuración de redes privadas.
- Volumen persistente PostgreSQL.
- Dominios existentes.
- Configuración de Coolify.
- Configuración de Traefik.
- Variables de entorno productivas.

Documentar nuevas variables solamente cuando sean necesarias.

Preparar un procedimiento de actualización que indique:

1. Backup.
2. Verificación de compatibilidad.
3. Publicación de imágenes.
4. Etiqueta IMAGE_TAG.
5. Migraciones pendientes.
6. Actualización en Coolify.
7. Verificación de servicios.
8. Pruebas web.
9. Instalación de APK.
10. Estrategia de rollback.

No ejecutar el despliegue automáticamente.

---

# 26. RESTRICCIONES ABSOLUTAS

- No eliminar funcionalidades existentes sin una justificación y sustitución aprobadas.
- No borrar indiscriminadamente bases de datos.
- No eliminar volúmenes persistentes.
- No modificar Asset Management System.
- No acceder a su base de datos.
- No modificar dominios.
- No abrir puertos innecesarios.
- No exponer PostgreSQL.
- No incorporar secretos en GitHub.
- No incluir credenciales privadas dentro de la APK.
- No desactivar HTTPS.
- No desactivar validaciones de seguridad.
- No omitir autorización del backend.
- No modificar migraciones Flyway aplicadas.
- No romper la corrección de PostGIS.
- No introducir estadísticas ficticias.
- No simular movimientos GPS en producción.
- No rastrear empleados fuera de rutas laborales activas.
- No sobrescribir entregas realizadas.
- No duplicar existencias.
- No realizar merge automático.
- No desplegar automáticamente.
- No declarar pruebas exitosas si no fueron realmente ejecutadas.

---

# 27. ENTREGABLES FINALES

Al finalizar, entregar:

1. Diagnóstico inicial del sistema.
2. Plan de implementación actualizado.
3. Matriz definitiva de roles y permisos.
4. Sistema visual aplicado a web y Android.
5. Código backend actualizado.
6. Código frontend actualizado.
7. Código Flutter actualizado.
8. Migraciones Flyway nuevas.
9. Modelo de datos actualizado.
10. Contratos API actualizados.
11. Documentación de reglas de inventario.
12. Documentación de equivalencias y retazos.
13. Flujo completo de pedidos.
14. Flujo completo de compras.
15. Administración de espacios.
16. Flujo de rutas y vehículos.
17. Estrategia de GPS en segundo plano.
18. Estrategia de sincronización sin Internet.
19. Documentación de indicadores.
20. Configuración de notificaciones.
21. Resultados de pruebas reales.
22. Capturas de pantallas actualizadas.
23. Medición de rendimiento.
24. Listado de archivos modificados.
25. Historial de commits.
26. Imágenes Docker verificadas localmente.
27. APK release, si existen los requisitos de firma.
28. Ruta exacta de la APK.
29. Procedimiento de publicación en GHCR.
30. Procedimiento de despliegue en Coolify.
31. Variables adicionales necesarias.
32. Procedimiento de backup y rollback.
33. Limitaciones y funcionalidades pendientes.
34. Checklist de aceptación final.

---

# 28. CRITERIO FINAL DE ACEPTACIÓN

La nueva versión de AlumVid debe permitir que una empresa pequeña opere con empleados que cumplen varias funciones sin duplicar cuentas ni otorgar permisos administrativos innecesarios.

Debe permitir registrar compras, recibir unidades físicas, organizar el almacenamiento, crear pedidos, priorizar retazos, preparar materiales, realizar entregas parciales, coordinar rutas, monitorear GPS real, exigir el retorno de los vehículos a bodega y analizar el estado histórico y actual del negocio.

Todo ello mediante una interfaz moderna, organizada y consistente tanto en web como en Android.

La implementación debe conservar la integridad de los datos, la seguridad y el funcionamiento de la infraestructura de producción.

Comienza con la auditoría completa del código real y continúa con la implementación organizada por fases. Utiliza los documentos proporcionados y este prompt como requisitos de negocio.

No sustituyas funcionalidades reales por prototipos, datos simulados o componentes visuales sin integración.

Cuando exista una decisión técnica que no esté especificada, selecciona una solución razonable, documenta la decisión y conserva las reglas de negocio aprobadas.