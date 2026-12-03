> Correccion PostGIS/Hibernate Spatial para instalaciones nuevas y existentes: [informe y redeploy](docs/POSTGIS_FIX.md).

> Preparacion Hostinger/Coolify: [guia de produccion](docs/DEPLOYMENT.md), [variables](docs/ENVIRONMENT_VARIABLES.md), [seguridad](docs/SECURITY.md) y [checklist](docs/PRODUCTION_CHECKLIST.md). Desarrollo local conserva compose.yaml; produccion usa compose.prod.yaml.

# Plataforma Integral AlumVid

[Guia de inicio y apagado seguro](README_INICIO_Y_APAGADO.md): abrir el emulador, ejecutar la app y cerrar el entorno conservando los datos.

> **Proyecto de Titulación - Ingeniería de Software (UDLA)**
> **Tema:** Plataforma de control y monitoreo en tiempo real para la optimización de inventario muerto y rutas logísticas en una microempresa de vidrios y aluminios (**AlumVid**).
> **Autores:** Anthonny Jossue Mosquera Rivadeneira & Mateo Michael Ortega Vacas.


## Estado actual

Esta versión usa siete servicios Spring Boot independientes, PostgreSQL con PostGIS y dos aplicaciones Flutter: la app móvil Android (choferes y operación) y el panel web del administrador. Se conservan los módulos compartidos, las validaciones de Ecuador y las entregas gestionadas desde pedidos.

- [Paquetes y datos para pruebas manuales](entrega-pruebas/README.md).
- [Inicio y apagado local](README_INICIO_Y_APAGADO.md).

## Arranque local

Completar `.env` usando `.env.example` sin reemplazar las credenciales de una base ya creada. Abrir Docker Desktop:

```powershell
docker compose -f compose.yaml up -d --build
```

El gateway está en `http://localhost:8080` y el panel web del administrador en `http://localhost:8090`. En un teléfono real usar la IP de la PC y la misma red Wi-Fi. Los accesos al sistema usan las cuentas de la base seleccionada; el principal se configura con `MASTER_IDENTIFICATION` y `MASTER_PASSWORD`. No publicar `.env` ni `entrega-pruebas/CREDENCIALES.local.md`.

| Servicio | Puerto local |
|---|---:|
| Panel web admin | 8090 |
| Gateway | 8080 |
| Usuarios | 8081 |
| Inventario | 8082 |
| Logística | 8083 |
| Retazos | 8084 |
| Pedidos | 8085 |
| Ubicaciones | 8086 |
| PostgreSQL/PostGIS | 5433 |

La base y los esquemas son compartidos. Las migraciones pertenecen a cada servicio. Los datos persisten en `alumvid_pg_data`; `docker compose -f compose.yaml down` conserva el volumen. No usar `-v` para apagar normalmente.

## Aplicaciones

Los paquetes se generan sin subir binarios ni secretos al historial Git:

```powershell
cd alumvid_mobile
flutter build apk --release
cd ..
```

- Android: `entrega-pruebas/android/AlumVid.apk`. Configurar la IP local del backend desde el login; el teléfono debe estar en la misma red Wi-Fi que la PC.
- Panel web del administrador: lo compila y sirve el contenedor `admin-web` de `compose.yaml` (`http://localhost:8090`, o `http://<IP-de-la-PC>:8090` desde otro equipo de la red). Para desarrollo con recarga en caliente: `.\scripts\iniciar-admin.ps1` (abre Chrome contra el gateway 8080). Detalles en [alumvid_admin_web/README.md](alumvid_admin_web/README.md).

## Verificaciones

```powershell
. .\scripts\mobile-env.ps1
.\scripts\test-all.ps1
.\scripts\test-admin-web.ps1
```

La prueba web del administrador necesita Chrome y `chromedriver` en el PATH. El backend local de pruebas debe estar levantado.

## Ramas

`main` es la versión principal. `develop_back`, `develop_app`, `develop_web` y `tests` se crean como copias exactas del mismo commit inicial. Los cambios posteriores pueden desarrollarse por separado y revisarse antes de incorporarlos a main.
