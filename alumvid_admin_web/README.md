# AlumVid — Centro de Control y Monitoreo Logístico (Panel web del administrador)

Aplicación **web** (Flutter Web) para la supervisión y gestión en tiempo real de inventario, pedidos, piezas y retazos, bodega, rutas, paradas, telemetría de choferes y comprobantes de entrega (**e-PoD**) de **AlumVid**. Se usa desde el navegador; no requiere instalar nada en el equipo del administrador.

La app de los choferes sigue siendo la app móvil Android (`alumvid_mobile`), que reutiliza modelos y servicios de este paquete.

---

## 1. Características principales

* **Mapa en tiempo real:** capas de calles, satélite, híbrido y terreno; trazado vial entre la bodega y cada destino; geocercas de tolerancia alrededor de las paradas; marcadores de los choferes con velocidad y rumbo.
* **Diseño adaptable (teléfono, tableta y computador):** en pantallas de menos de 700 px el menú lateral pasa a un menú desplegable (☰) y la cabecera se compacta; entre 700 y 1080 px el menú muestra solo íconos; los detalles se abren como página completa en el teléfono y como panel lateral en pantallas anchas.
* **Control operativo:** creación de rutas multi-destino con optimización del orden de paradas, paradas imprevistas, reordenamiento y reasignación de choferes, inicio y cancelación de rutas con auditoría.
* **Auditoría e-PoD:** fotografía de la entrega, firma del receptor y desviación respecto a la parada.
* **Inventario con retazos integrados:** al abrir un vidrio o un perfil de aluminio se ve el desglose de **planchas/perfiles completos** (agrupados por medida y ubicación) y de **retazos**, con su área (m² y cm²) o longitud y el % respecto a una unidad completa. Cada pieza abre su ficha, con la fórmula aplicada, la pieza de la que salió y sus cortes derivados. La pestaña **Buscar retazos** busca piezas por medida mínima en todos los materiales.
  * Fórmula (igual que `retazos-service`): vidrio → área = ancho × alto (cm²); % = área × 100 ÷ (ancho completo × alto completo). Aluminio → % = largo × 100 ÷ largo del perfil completo.
* **Módulos de negocio:** inventario y retazos, pedidos y clientes, bodega y traslados, usuarios y roles.

---

## 2. Cómo se conecta con el backend

El contenedor `admin-web` (ver `Dockerfile` y `nginx/default.conf.template`) sirve la app compilada y hace de proxy en el **mismo origen**:

| Ruta del navegador | Destino |
|---|---|
| `/` | App Flutter compilada |
| `/api/**`, `/platform-info` | API Gateway (`gateway-service:8080`) |
| `/ws-logistica`, `/ws-telemetria` | WebSocket de logística (`logistica-service:8083`) |

Por eso la app usa automáticamente el origen de la página como servidor: abriendo `http://localhost:8090` o `http://<IP-de-la-PC>:8090` funciona sin configurar nada. El botón **Configurar servidor** del login permite fijar otro host; dejarlo vacío vuelve a la detección automática.

Orden de prioridad del host: `--dart-define=API_HOST=...` → host guardado en el login → origen de la página.

---

## 3. Ejecución

### Con Docker (recomendado)

Desde la raíz del repositorio:

```powershell
docker compose -f compose.yaml up -d --build
```

Abrir `http://localhost:8090`. El puerto se cambia con `ADMIN_WEB_PORT` en `.env`. La clave de Maps se toma de `GOOGLE_MAPS_API_KEY` en `.env` al construir la imagen.

### En desarrollo (Chrome, recarga en caliente)

Con el backend levantado:

```powershell
.\scripts\iniciar-admin.ps1
```

Ejecuta `flutter run -d chrome` con `API_HOST=http://localhost:8080` (el gateway acepta CORS) y, si existe, la configuración privada `config/flutter.local.json`.

### Compilar manualmente

```powershell
cd alumvid_admin_web
flutter build web --release --dart-define-from-file=../config/flutter.local.json
```

El resultado queda en `build/web/` y puede publicarse en cualquier servidor estático que haga el mismo proxy de `/api` y `/ws-logistica`.

---

## 4. Credenciales de acceso

* **Identificación:** `MASTER_IDENTIFICATION` de tu `.env` local
* **Contraseña:** `MASTER_PASSWORD` de tu `.env` local

El usuario y la contraseña se ingresan manualmente; una contraseña temporal exige cambio antes de administrar.

---

## 5. Pruebas

```powershell
cd alumvid_admin_web
flutter test
```

Prueba de integración en Chrome contra el backend real (requiere `chromedriver` en el PATH; lee las credenciales del `.env`, ingresa, recorre pedidos, piezas y bodega y cierra sesión sin modificar datos):

```powershell
.\scripts\test-admin-web.ps1
```
