# Evolucion AlumVid V2: seguimiento

Fecha: 2026-12-09. Rama: feat/alumvid-v2-improvements.
Base local e4fd6ec, que incluye 28921ea (PostGIS) y la firma Android existente.
No se ha consultado ni modificado la VPS, Coolify ni Asset Management. No se
puede afirmar que este SHA coincida con IMAGE_TAG productivo sin inspeccionar
ese despliegue. No hay push, merge ni despliegue autorizado automatico.

## Fuentes y prioridades

Requisito completo conservado en REQUISITOS_APROBADOS.md. Word completado leido
con extraccion de su XML desde Downloads/AlumVid_Levantamiento_Correcciones_completo.docx.
Los dos PDF no fueron localizados. Prevalece el prompt: bodeguero edita catalogo,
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
  aleatorio o simulador en codigo productivo inspeccionado; esto no descarta
  causas externas. Movil obtiene Geolocator con timeout 4s y timer 3s en pantalla;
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
| 0 Auditoria | Sin trazabilidad V2 | Este informe, requisitos, inventario de archivos | No | Auditoria inicial completada; PDFs y version productiva no verificados |
| 1 Tema | Dos modos, controles duplicados | apariencia.dart; tres modos persistentes, observador de brillo y ajuste exclusivo de perfil/configuracion | No | Analisis limpio; pruebas de persistencia, sistema y preferencia manual aprobadas |
| 1 Navegacion y layout | Roles seleccionables, perfil duplicado en Mas, ancho limitado | home_shell.dart, admin_dashboard_screen.dart e inventario_modulo.dart; union de accesos actuales, Mas separado, ancho completo | No | 23 pruebas moviles (2 omitidas); 40 web; 25 responsive en los 3 modos y 4 tamanos. Migracion backend de permisos aun pendiente |
| 1 Validaciones | Reglas parciales por formulario; telefonos ya admiten fijo/movil en usuarios | Pendiente auditoria de todos los formularios | No | Pendiente |
| 2 Autorizacion | Multirol, sin extras | Rol principal, permisos granulares, master, recursos, sesiones/WS, UI | Usuarios nueva; sin modificar V1 | Pendiente |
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
