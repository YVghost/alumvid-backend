# Variables de produccion

No cargar .env de desarrollo en la VPS. Copiar `.env.production.example` como referencia a Coolify. Los secretos con valor vacio fallan en Compose (`:?`); las JVM prod tambien validan presencia, longitud minima y origen HTTPS. No introducir placeholders como valores reales. Runtime de cada servicio usa SPRING_PROFILES_ACTIVE=prod fijado en Compose.

| Variable | Destino | Obligatoria | Formato / generacion | Fase / Coolify |
|---|---|---|---|---|
| DB_NAME | PostGIS y seis servicios | Si | Nombre SQL estable, ejemplo alumvid_db | Runtime, si |
| DB_USER | PostGIS y seis servicios | Si | Usuario inicial de la base; no root de Linux | Runtime, si |
| DB_PASSWORD | PostGIS y seis servicios | Si | Aleatoria >=16 caracteres; `openssl rand -hex 32` | Runtime secreto, si |
| DB_HOST / DB_PORT | seis servicios | Fijadas | postgres-postgis / 5432; no IP publica | Runtime Compose |
| DB_POOL_SIZE | seis servicios | Valor inicial 4 | Entero positivo; minimo idle=1 | Runtime Compose |
| JWT_SECRET | usuarios y logistica | Si | >=32 bytes aleatorios; `openssl rand -hex 32`; no reutilizar el ejemplo local | Runtime secreto, si |
| JWT_EXPIRATION_HOURS | usuarios | Default prod 12 | Horas positivas, revisar politica | Runtime, si |
| MASTER_IDENTIFICATION | usuarios | Si | Identificacion del administrador real | Runtime secreto/PII, si |
| MASTER_NAME | usuarios | Si | Nombre, no clave | Runtime, si |
| MASTER_PASSWORD | usuarios | Si | Aleatoria >=12 caracteres y <=72 bytes BCrypt; preferir >=16 | Runtime secreto, si |
| GOOGLE_MAPS_API_KEY | logistica | Si | Clave backend restringida en Google; APIs y VPS | Runtime secreto, si |
| CORS_ALLOWED_ORIGINS | gateway, usuarios, WS | Si | Origenes HTTPS exactos separados por coma; sin slash final ni wildcard | Runtime, si |
| AUTH_URL | servicios de negocio | Fijada | http://usuarios-service:8081 | Runtime Compose |
| PEDIDOS_URL | logistica | Fijada | http://pedidos-service:8085 | Runtime Compose |
| AUTH/INVENTARIO/LOGISTICA/RETAZOS/PEDIDOS/UBICACIONES_SERVICE_URL | gateway | Fijadas | Hostnames DNS del Compose y puertos reales | Runtime Compose |
| IMAGE_REGISTRY | Compose | Default GHCR repo | ghcr.io/yvghost/alumvid-backend; minusculas | Runtime despliegue, si |
| IMAGE_TAG | Compose | Si | sha-<SHA completo> o version vX.Y.Z del conjunto completo | Runtime despliegue, si |
| pg_data (no es variable de entorno) | Compose/Coolify | Declarado en Compose | Volumen persistente administrado; nombre fisico visible en Persistent Storage | No configurar POSTGRES_VOLUME en el primer despliegue |
| COOLIFY_NETWORK | Compose | Default coolify | Nombre de red externa existente | Runtime despliegue, si |
| API_BASE_URL | Flutter web y Android | Si produccion | https://api.mateovghost.com; origen, sin /api/v1 | Build, si para build desde fuente |
| WEB_BASE_URL | Flutter | Si produccion | https://app.mateovghost.com | Build |
| WS_BASE_URL | Flutter | Si produccion | wss://api.mateovghost.com; origen sin ruta | Build |
| APP_ENV | Flutter | production en prod | Valida URL web HTTPS; Android release siempre exige TLS | Build |
| API_HOST | Flutter web legado | No | Alias para desarrollo; API_BASE_URL tiene prioridad | Build legado |
| JAVA_TOOL_OPTIONS | JVM | Fijada por servicio | Heap/native/thread limits en Compose | Runtime; ajustar con metricas |
| PRODUCTION_PROJECT_NAME | scripts de backup | Si Coolify utiliza otro nombre | Etiqueta real com.docker.compose.project; no nombre supuesto | Operador, no frontend |
| PRODUCTION_ENV_FILE | scripts de backup | No | Ruta privada .env.production por defecto | Operador, no frontend |

Los argumentos de Flutter son publicos: no incluir DB_PASSWORD, MASTER_PASSWORD, JWT_SECRET, tokens Azure/GitHub ni clave backend Google. La web estatica no cambia endpoints al modificar una variable runtime: reconstruir imagen. El Dockerfile local conserva un target development con proxy de mismo origen; el target production es estatico y usa dominio API separado.

Bootstrap solo crea el primer master cuando no existe. Cambiar MASTER_PASSWORD despues no cambia su clave en la base; usar el flujo administrativo. No copiar usuarios ni secretos de demo a produccion. Guardar en gestor de contrasenas los valores generados y limitar acceso a Coolify.
