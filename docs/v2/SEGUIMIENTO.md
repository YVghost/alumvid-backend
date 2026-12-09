# Evolucion AlumVid V2: seguimiento

Fecha: 2026-12-09. Rama: feat/alumvid-v2-improvements.
Base local e4fd6ec, que incluye 28921ea (PostGIS) y la firma Android existente.
No se ha consultado ni modificado la VPS, Coolify ni Asset Management. No se
puede afirmar que este SHA coincida con IMAGE_TAG productivo sin inspeccionar
ese despliegue. No hay push, merge ni despliegue autorizado automatico.

## Fuentes y prioridades

Requisito completo conservado en REQUISITOS_APROBADOS.md. Word completado leido
con extraccion de su XML desde Downloads/AlumVid_Levantamiento_Correcciones_completo.docx.
Los dos PDF se localizaron junto al Word en Downloads y se extrajo su texto (11 y 10 paginas). Se revisaron sus ejemplos, formulas y limites; no se importan sus cifras. Prevalece el prompt: bodeguero edita catalogo,
ajustes requieren aprobacion, no ahorro monetario ni metricas academicas.
No se extraen datos ni credenciales de produccion.

## Diagnostico inicial basado en codigo

- Un monorepo, siete aplicaciones Java y dos Flutter; movil importa el paquete web.
- Una base compartida, esquemas por dominio; inventario, retazos y pedidos usan
  transacciones y accesos explicitos a tablas de stock, no bases independientes.
- Usuarios: cuatro roles en enum, sin LOGISTICA; acepta varios roles por cuenta.
  No existe modelo de permisos adicionales ni rol principal persistido. La UI
  movil filtra roles mediante selector; contradice V2. Administradores secundarios
  aun pueden asignar roles no administrativos: corregir durante fase 2.
- Los servicios consultan usuarios por HTTP para autenticar sesiones; existe
  registro auth_session y revocacion. Aprovechar este mecanismo, no depender de
  claims JWT antiguos. Cada AuthClient debe recibir permisos efectivos actuales.
- Inventario: catalogo paginado, unidades libres, proveedor de texto, no producto
  maestro con variantes ni fotos. InventarioModulo limita su ancho a 1100.
- Retazos: medidas BigDecimal, unidades equivalentes, genealogia e idempotencia;
  referencia unica e inmutable por producto. Vidrio por ancho con alto fijo;
  aluminio por longitud. No migrar referencias a variantes inventando dimensiones.
- Equivalencia: longitud/longitud nominal o area/area nominal; se suma magnitud
  antes de redondear. Mantener la referencia de cada variante futura.
- Pedidos: disponibilidad sin venta, prioridad de retazos por medida, bloqueos,
  reservas, preparacion/entrega parcial, expiracion renovable 72h y devoluciones.
  Preparado en bodega vuelve automaticamente al cancelar: revisar frente a V2,
  que exige recepcion fisica antes de ofrecerlo. No cambiar aisladamente estados.
- Ubicaciones: espacios y movimientos compartidos; faltan plano, capacidad y
  atributos fisicos. No calcular ocupacion sin una magnitud compatible conocida.
- Logistica: rutas, despachos, POD, Greedy y telemetria. No se encontro generador
  aleatorio en Java. Se encontro simulacion en el cliente movil: avance de la
  posicion por OSRM cada 3s, fallback fijo Quito y velocidad ficticia. EPOD
  tambien sustitui­a GPS fallido por el destino. Causa identificada y corregida
  en esta rama; no se ha desplegado. Movil obtiene Geolocator con timeout 4s y timer 3s en pantalla;
  no hay servicio foreground ni cola offline persistente. No afirmar background.
- Temas: paleta compartida claro/oscuro; sin opcion sistema y controles duplicados
  en login, barra, menu lateral, perfil y Mas. Corregir primero en ambas apps.
- Compras/proveedores relacionales, vehiculos, ajustes aprobables, notificaciones,
  push FCM, variantes y dashboards V2 requieren contratos/migraciones nuevos.
- PostGIS: V1/V2 historicas, callback beforeMigrate y V3 de verificacion; conservar
  currentSchema=logistica,public, ddl-auto=validate y Point SRID4326.
- Git: dos eliminaciones previas del usuario (FLUJO_PEDIDOS_Y_RUTAS.md y
  VALIDACION_PREPARACION_RUTAS.md), preservadas fuera de los commits V2.

## Mapa de dependencias

```mermaid
flowchart LR
  Android --> Gateway
  Web --> Gateway
  Android --> Compartido[Modelos, permisos y modulos Flutter compartidos]
  Web --> Compartido
  Gateway --> Usuarios
  Gateway --> Inventario
  Gateway --> Retazos
  Gateway --> Pedidos
  Gateway --> Ubicaciones
  Gateway --> Logistica
  Retazos --> Stock[Ledger PostgreSQL compartido]
  Pedidos --> Stock
  Inventario --> Stock
  Logistica --> Pedidos
  Usuarios --> Sesiones[Sesiones y autorizacion actuales]
```

## Plan y estado real

| Fase / requisito | Estado inicial | Implementacion / archivos | Migracion | Pruebas / estado final |
| --- | --- | --- | --- | --- |
| 0 Auditoria | Sin trazabilidad V2 | Este informe, requisitos, inventario de archivos | No | Auditoria inicial completada; Referencias leidas; version productiva no verificada |
| 1 Tema | Dos modos, controles duplicados | apariencia.dart; tres modos persistentes, observador de brillo y ajuste exclusivo de perfil/configuracion | No | Analisis limpio; pruebas de persistencia, sistema y preferencia manual aprobadas |
| 1 Navegacion y layout | Roles seleccionables, perfil duplicado en Mas, ancho limitado | home_shell.dart, admin_dashboard_screen.dart e inventario_modulo.dart; union de accesos actuales, Mas separado, ancho completo | No | 23 pruebas moviles (2 omitidas); 40 web; 25 responsive en los 3 modos y 4 tamanos. Migracion backend de permisos aun pendiente |
| 1 Validaciones | Reglas parciales por formulario; telefonos ya admiten fijo/movil en usuarios | Pendiente auditoria de todos los formularios | No | Pendiente |
| 2 Autorizacion | Multirol, sin extras | Implementado para endpoints existentes: rol unico, grupos, master, recursos, costos y sesiones/WS; ver ROLES_Y_PERMISOS.md | Usuarios V2 nueva; V1 y PostGIS intactos | 143 backend aprobadas, 1 omitida; 25 movil y 43 web aprobadas; funciones de fases posteriores pendientes |
| 3 Catalogo | Producto y referencia unica | Maestros, variantes canonicas, foto persistente, catalogo/tabla, filtros | Inventario/retazos nuevas | Pendiente |
| 4 Compras/bodega | Proveedor texto, espacios basicos | Proveedores, compras, recepciones parciales, plano, traslados, ajustes aprobables | Nuevas por dominio | Pendiente |
| 5 Pedidos/retazos | Parciales e idempotencia existentes | Variantes, sobrante explicito, cancelacion/retorno fisico, filtros y saldos | Pedidos/retazos nuevas | Pendiente |
| 6 Logistica | Rutas/POD/Greedy y GPS foreground | Vehiculos, retorno geocerca100m, frescura/precision, offline/foreground, retencion1ano | Logistica nueva | Pendiente |
| 7 Dashboards | Indicadores actuales parciales | Siete paneles, formulas, sin datos, filtros Ecuador, exportaciones | Indices/eventos necesarios | Pendiente |
| 8 Bandejas/notificaciones | Pantallas operativas parciales | Bandejas, notificacion interna idempotente, push FCM con credenciales externas | Nueva dentro de servicio existente | Pendiente |
| 9 QA/produccion | Pruebas y CI existentes | Seeder opt-in, regresion PostgreSQL/PostGIS, rendimiento, capturas, APK misma firma, rollback | Sin clean/repair | Pendiente |

## Criterios que bloquean una declaracion de V2 lista

Todas las filas pendientes deben resolverse y probarse. Cambiar botones no
implementa autorizacion. No declarar push funcionando sin Firebase configurado
y pruebas reales. No declarar GPS de pantalla apagada sin dispositivo. No
publicar imagenes ni recomendar redeploy sin verificar las ocho etiquetas.
Los requisitos detallados de las secciones 4 a 23 del documento aprobado siguen
vigentes aun cuando esta tabla agrupe sus tareas.

## Actualizacion y rollback previstos (no ejecutados)

1. Backup verificado de BD y almacenamiento de fotos/evidencias de AlumVid.
2. Revisar filas conflictivas, firmas, migraciones aditivas y compatibilidad.
3. Publicar ocho imagenes en runners GitHub con sha-SHA_COMPLETO_DEL_COMMIT.
4. Verificar cada manifiesto GHCR antes de cambiar IMAGE_TAG en Coolify.
5. Aplicar migraciones aditivas conservando checksums, PostGIS y volumen.
6. Actualizar mediante Coolify manualmente; verificar salud y trazas.
7. Pruebas web y APK con misma clave y version creciente.
8. Ante fallo revertir imagenes solo si esquema mantiene compatibilidad; si no,
   restaurar backup de AlumVid en ventana coordinada. No tocar el otro proyecto.

## Entrega incremental: base visual, no V2 terminada

Esta entrega no habilita en produccion el nuevo modelo de permisos. Hasta fase 2
la navegacion sigue respetando la union de los roles previamente autorizados por
el backend. No se deducen permisos nuevos ni se cambia la autorizacion mediante
botones. Por compatibilidad se conserva el metodo Sesion.vista para consumidores
existentes; HomeShell ya no lo usa ni lee la preferencia antigua de selector.

Tema de sistema predeterminado en instalaciones sin preferencia; valores dark y
light guardados conservan su significado. El observador actualiza AppColors al
cambiar brillo del sistema. La configuracion empresarial ya no muestra como
estado real una lista fija de microservicios/puertos: esos textos no comprobaban
su disponibilidad. Se conservan la configuracion y las acciones funcionales.

Pruebas ejecutadas en esta fase: pub get, analyze y test de ambos Flutter.
No se ejecutan escrituras en produccion. No se ejecutan pruebas backend nuevas
porque esta fase no modifica Java, SQL ni infraestructura; toda la regresion
backend V2 continua pendiente. Las pruebas de permisos existentes prueban el
modelo heredado, no el modelo V2 aun sin implementar.

Las pruebas responsive usan datos simulados aislados SOLO dentro del proceso de
tests. No son registros ni indicadores empresariales reales. Se verifico el
ancho del inventario superior a 1100px en viewport1440, sin estrechar detalles y
formularios de lectura. Son pruebas de renderizado, no capturas de produccion.

## Adelanto justificado de fase 6: retirar GPS ficticio

La auditoria encontro una causa concreta, no una suposicion: navegacion_destino_screen
movia el vehiculo por puntos OSRM y enviaba esas coordenadas cada tres segundos.
Tambien forzaba coordenadas de Quito si el GPS estaba fuera de una caja geografica
o fallaba; imponia velocidad 24.5/28/32.5 sin medicion. api_service incluia una
ruta vial fija de respaldo; EPOD sustituia lecturas fallidas por coordenadas del
destino. Se retiraron todas estas sustituciones.

Ahora se comprueba ruta activa mediante el contrato obtenerRutaPorId, se muestra
ruta planificada sin convertirla en posicion observada, y solo se envian lecturas
Geolocator recientes (30s; tolerancia reloj futuro5s), no mock y precision<=100m.
No se descartan posiciones reales por estar fuera de Quito. Vehiculo parado envia
velocidad cero. Cadencia minima de envio5s, sensor distanceFilter5m, una peticion
simultanea y deduplicacion de la misma captura. Se conserva timestamp del sensor.
Los errores HTTP ya no se ocultan como si se hubiera recibido la muestra.

EPOD exige GPS real valido; al fallar conserva el formulario, foto y firma y
muestra el error. Nunca completa una entrega con coordenadas inventadas.

Esto NO completa fase6: faltan foreground service, cola persistente offline,
validacion server-side de precision/frescura/route ownership de telemetria,
retencion anual, vehiculos y geocerca de retorno. El endpoint actual distribuye
telemetria en memoria; no se afirma historial persistente ni segundo plano.
Se conservan migraciones y correcciones PostGIS intactas.

## Verificacion ejecutada de esta entrega incremental

- Flutter pub get y analyze de web y movil: exit0, sin incidencias de analisis.
- Movil tras corregir GPS: 28 pruebas aprobadas, 2 integraciones opcionales
  omitidas. GPS de prueba construido dentro de tests; no se envio a produccion.
- Web: 40 pruebas aprobadas. Suite responsive adicional: 25 aprobadas; comprueba
  cuatro tamanos, los tres temas, tablas, navegacion, detalles y ancho de escritorio.
- flutter build web release: exit0; artefacto local alumvid_admin_web/build/web.
- flutter build apk release: exit0, misma clave privada existente verificada.
- Paquete com.alumvid.mobile, version 1.1.0-dev.1, versionCode20261209.
- Emulador independiente AlumVid_V2_QA (API35, puerto5560): instalacion exit0,
  dos arranques frios Status:ok (1672ms claro, 1023ms oscuro); crash buffer vacio.
  Son tiempos de arranque observados localmente, no rendimiento de la VPS.
- Capturas reales revisadas: capturas/android-login-claro.png y
  capturas/android-login-oscuro.png. No contienen credenciales ni datos de clientes.
- No se inicio sesion de produccion ni se probaron entregas reales. Seguimiento
  fisico, pantalla apagada, offline, notificaciones y flujos comerciales pendientes.
- No se publicaron ni verificaron ocho imagenes Docker V2. Sin push ni despliegue.

APK incremental de revision: `entrega-pruebas/AlumVid-V2-fase1-release.apk`.
Tamano: 60275466 bytes (57.48 MiB).
SHA256: `0d4935c75d7b64ad4e9f09da5a83a496b671aabe708d204c90a4d2a7254668f6`.
No es la V2 final ni un reemplazo aprobado para produccion. Conservar la keystore
actual y usar versionCode mayor a20261209 para las siguientes actualizaciones.
Para instalar en un telefono con esta misma firma:

```powershell
adb install -r entrega-pruebas/AlumVid-V2-fase1-release.apk
```

Los archivos jks/key.properties y APK siguen excluidos de Git. En un telefono con
firma antigua, no desinstalar sin respaldar y decidir la perdida de datos locales.
La instalacion anterior del usuario se mantuvo intacta: se utilizo otro AVD.

## Checklist de aceptacion vigente

- [x] Rama independiente, requisitos y mapa inicial documentados.
- [x] Word y PDF localizados y leidos; prioridad del prompt conservada.
- [x] Tres temas, configuracion central y sin selectores duplicados.
- [x] Mas separado del perfil, sin selector de rol en HomeShell.
- [x] Ancho de inventario y regresion de escritorio comprobados.
- [x] Posicion y evidencia inventadas retiradas del cliente movil.
- [x] Compilaciones web/APK y arranque Android ejecutados.
- [ ] Auditoria exhaustiva y correccion de todos los formularios y pantallas.
- [ ] Roles/permisos V2 completos en todos los servicios, WS y clientes.
- [ ] Producto maestro, variantes, foto persistente y migracion de stock.
- [ ] Compras, proveedores, recepciones y ajustes con aprobacion.
- [ ] Plano, capacidad verificable y restricciones de eliminacion de espacios.
- [ ] Pedidos y devolucion fisica adaptados al modelo V2.
- [ ] Vehiculos, retorno obligatorio y geocerca con pruebas servidor.
- [ ] GPS foreground/background, cola offline, persistencia y retencion anual.
- [ ] Dashboards reales, indicadores, filtros y exportaciones Excel/PDF.
- [ ] Bandejas, notificaciones internas y FCM verificado en dispositivo.
- [ ] Seeder V2 opt-in, migraciones nuevas y regresion PostgreSQL/PostGIS.
- [ ] Mediciones VPS, imagenes verificadas, UAT y aceptacion final.

Historial incremental: 0a959e1 auditoria; dbfec5b base visual. El siguiente commit
registra la correccion GPS y esta evidencia. Ninguna fila pendiente equivale a
funcionalidad implementada por existir en el documento de requisitos.

## Continuacion: fase 2 implementada para los modulos existentes

El estado vigente de roles/permisos, migracion, contratos, limites y pruebas esta
en [ROLES_Y_PERMISOS.md](ROLES_Y_PERMISOS.md). Los apartados de la entrega visual
anterior describen su estado en ese momento; la navegacion actual ya consume los
permisos efectivos y no la union de varios roles como modelo nuevo.

Permanecen pendientes las fases 3 a 9 y la parte restante de validaciones/redisenos.
No se presenta la V2 completa como terminada ni se recomienda un redeploy todavia.

La fase 2 incluye una APK de revision firmada e instalada en el AVD de QA;
version, hash y limites de validacion en ROLES_Y_PERMISOS.md. Las funcionalidades
de permisos correspondientes a modulos futuros no se consideran implementadas.

## Dashboards administrativos

Centro de control en web y Android: implementado sobre las fuentes existentes.
Ver [DASHBOARDS.md](DASHBOARDS.md) para formulas, filtros, exportaciones y fuentes
pendientes. Esto no completa compras, vehiculos ni seguimiento GPS de las fases
anteriores. La actualizacion no vuelve a cargar ni vacia datos operativos.
