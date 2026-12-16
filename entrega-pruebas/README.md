> Entrega de notificaciones 1.2.2-qa.1, compilacion 20261216.
> Las APK se guardan en `apks/<version>+<compilacion>/` y no se sobrescriben.
> Para produccion: `apks/1.2.2-qa.1+20261216/AlumVid-production-release.apk`.
> Para pruebas locales: `apks/1.2.2-qa.1+20261216/AlumVid-local-debug.apk`.
> Cada APK nueva incluye un `.manifest.json` con commit, servidor y SHA-256.
> Las siete APK anteriores estan archivadas por su version real; la relacion
> de rutas originales figura en `apks/historical-original-paths.json`.
> Los nombres antiguos mencionados mas abajo son referencias historicas.
> Instala la nueva release sobre la anterior, inicia sesion y permite avisos.
> Prueba aprobar/rechazar con motivo desde la barra, con la app cerrada.

> Actualizacion 11-12-2026: `AlumVid-centralizado-release.apk` y
> `android/AlumVid.apk` son la misma APK 1.2.1-qa.1 (20261214), firmada con la
> llave existente y conectada inicialmente a https://api.mateovghost.com.
> `AlumVid-pruebas-local.apk` permite pruebas locales; selecciona el servidor
> correspondiente en el login. Los ejemplos DEMO antiguos mas abajo son
> historicos: la nueva carga usa V01-V06, A01-A04 y E01-E05; no crea usuarios ni
> pedidos. Usa las cuentas existentes. Las notificaciones se abren desde la
> campana; permite notificaciones y vuelve a iniciar sesion para registrar el
> dispositivo. La recepcion visible con la app cerrada requiere prueba en telefono.

# Entrega para pruebas manuales (teléfono real + navegador)

```
entrega-pruebas/
├── android/AlumVid.apk               App Android (todos los roles)       ← local, no se sube a Git
├── DATOS_DEMO.json                   IDs de los datos ficticios creados
├── CREDENCIALES.local.md             Usuarios y contraseñas demo        ← local, no se sube a Git
└── estado.local.json                 Estado del script de datos demo    ← local, no se sube a Git
```

El APK y las contraseñas están en `.gitignore`. Para regenerarlos ver "Recompilar" abajo.

## 1. Encender el backend (PC)

1. Ejecutar `iniciar_todo.bat` en la raíz del proyecto (Docker Desktop abierto).
2. Ejecutar `mostrar_ip_servidor.bat` (en la raíz del proyecto): indica si el backend responde y la dirección a usar desde el teléfono
   (por ejemplo `http://192.168.1.31:8080`).
3. Solo la primera vez, si el teléfono no conecta: abrir PowerShell **como administrador** y permitir el puerto 8080:
   ```powershell
   New-NetFirewallRule -DisplayName "AlumVid Gateway 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private,Public
   ```

## 2. Panel web del administrador

Abrir `http://localhost:8090` en el navegador (o `abrir_admin_web.bat`). Desde otro equipo o un teléfono de la misma
red se abre con `http://<IP-PC>:8090`. El panel usa el mismo origen para llegar al backend; no hay que configurar nada.

## 3. App móvil en un teléfono Android real

1. Copiar `android/AlumVid.apk` al teléfono e instalarlo (permitir "instalar apps de origen desconocido").
2. Conectar el teléfono **a la misma Wi‑Fi que la PC**.
3. En el login, la línea superior muestra el servidor actual. Si cambiaste de red:
   - **Servidor → Buscar automáticamente**: la app recorre la red Wi‑Fi y encuentra la PC con el backend.
   - O escribir a mano la dirección que muestra `mostrar_ip_servidor.bat`.
4. Si inicias sesión y el servidor guardado no responde (porque cambió la IP), la app busca el servidor sola y reintenta.

> Las redes de invitados, universidades o algunos hotspots aíslan a los dispositivos entre sí; ahí ni la búsqueda ni la IP manual funcionan. Usa un hotspot del propio teléfono o una red doméstica.

### Qué ve cada rol (el panel web y Android usan los mismos módulos)

| Rol | Módulos |
|---|---|
| ADMINISTRADOR | Monitoreo GPS, Rutas, Pedidos, Inventario (con retazos), Bodega, Usuarios (+ auditoría) |
| Cuenta maestra | Además gestiona a otros administradores y otorga ese rol |
| VENDEDOR | Pedidos y clientes; consulta Inventario, Piezas y Bodega |
| BODEGUERO | Preparar y entregar pedidos, recepciones de compra, traslados en bodega, descartar piezas |
| CHOFER | Entra directo a "Mis rutas": ve qué lleva en cada parada, entrega con foto y firma |

Todos pueden **cambiar su contraseña** desde el perfil (móvil) o el menú de usuario (panel web).

### Recorrido sugerido (valida el feedback)

1. **Pedido → ruta automática.** Con `DEMO-…-VENTAS` crea un pedido *A domicilio* (marca la ubicación buscando la
   dirección). Aparece en **Rutas → Por asignar** como "En preparación".
2. **Preparar (movimiento automático).** Con `DEMO-…-BODEGA` abre el pedido y pulsa **Preparar**: el stock baja solo
   (Inventario → Movimientos muestra la salida con el motivo del pedido).
3. **Crear ruta (separado de agregar).** Con el administrador, en *Por asignar* marca los pedidos listos (#16, #28, #29)
   y pulsa **Crear ruta**. Solo puedes elegir choferes **disponibles**: CHOFER2 aparece "En ruta" y no se puede elegir.
4. **Modificar carga / quitar / ver ubicación.** En el detalle de la ruta, cada parada tiene esos botones.
5. **Reglas de chofer.** Intenta cambiar el chofer de la ruta en curso de CHOFER2: no se permite.
6. **Entrega.** Inicia sesión en el teléfono con el chofer de la ruta, inicia la parada y entrégala con foto y firma.
   La ruta se cierra sola al terminar y el pedido queda **Entregado**.
7. **Inventario + piezas.** Abre *DEMO Perfil aluminio 6.40 m*: unidades completas, retazos por medida y ubicación,
   y la ficha de cada pieza (medidas, ubicación, de qué pieza salió, pedido que la reserva).
8. **Bodega.** Busca "aluminio" (muestra dónde está). En *Espacios* abre A3, marca varias cosas y **traslada en masa**.
9. **Usuarios.** Con `DEMO-…-ADMIN` (no maestro) edita, desactiva y restablece la clave de un vendedor; revisa la
   **Auditoría de seguridad** (incluye intentos de acceso fallidos).

## 4. Usuarios de prueba

Las contraseñas están en `CREDENCIALES.local.md` (solo en la PC que generó los datos).

| Usuario | Rol | Para probar |
|---|---|---|
| DEMO-729717-ADMIN | ADMINISTRADOR | Panel web: usuarios, inventario, pedidos, rutas |
| DEMO-729717-VENTAS | VENDEDOR | Crear y consultar pedidos |
| DEMO-729717-BODEGA | BODEGUERO | Preparar pedidos, retazos, ubicaciones |
| DEMO-729717-CHOFER1 | CHOFER | App móvil: ruta pendiente de iniciar |
| DEMO-729717-CHOFER2 | CHOFER | App móvil: ruta en curso |
| DEMO-729717-MULTI | VENDEDOR, BODEGUERO, CHOFER | Usuario con varios roles |
| DEMO-729717-TEMP | CHOFER | Obliga a cambiar la contraseña en el primer ingreso |
| DEMO-729717-INACTIVO | VENDEDOR | Desactivado: el login debe rechazarse |

## 5. Datos ficticios

Todo lleva el prefijo `DEMO-729717` y no reemplaza datos existentes.

- **Clientes:** DEMO Ana Pruebas, DEMO Constructora Ejemplo, DEMO Carlos Demostración.
- **Productos:** DEMO Tornillos, DEMO Silicona (stock bajo), DEMO Cerradura (sin stock),
  DEMO Vidrio marrón 183 x 244 cm, DEMO Perfil aluminio 6.40 m (con retazos).
- **Ubicaciones:** DEMO-729717-A3, B3, C1.

**Pedidos por escenario** (número de pedido → estado):

| Nº | Escenario | Estado |
|---|---|---|
| 12 | Reservado | RESERVADO |
| 13 | Falta material | PENDIENTE_MATERIAL |
| 14 | Retiro en local listo | LISTO |
| 15 | Retiro parcial | PARCIAL |
| 16 | Listo para despachar | LISTO |
| 17 | Ruta asignada a CHOFER1 sin iniciar | EN_REPARTO |
| 18 | Ruta en curso de CHOFER2 | EN_REPARTO |
| 19 | Reparto cancelado, retorno pendiente | CANCELADO |
| 20 | Retrasado | RETRASADO |
| 21 | Entregado por retiro | ENTREGADO |
| 22 | Corte cancelado, devuelto al inventario | CANCELADO |
| 23 | Reserva vencida | VENCIDO |
| 24 | Entregado por logística (con evidencia) | ENTREGADO |
| 28 | Listo para ruta (zona norte) | LISTO |
| 29 | Listo para ruta (zona sur, vidrio cortado) | LISTO |
| 30 | En preparación: bodega debe prepararlo | RESERVADO |

## Recompilar

```powershell
. .\scripts\mobile-env.ps1
# APK (la IP es solo el valor inicial; luego se cambia desde la app)
cd alumvid_mobile;        flutter build apk --release --dart-define=API_BASE_URL=http://<IP-PC>:8080/api/v1 --dart-define-from-file=..\config\flutter.local.json
# Panel web (se publica con el contenedor admin-web)
cd ..; docker compose up -d --build admin-web
```

Datos demo: `python scripts/seed-demo.py` (idempotente; `--nuevo-lote` crea otro conjunto con prefijo nuevo).
