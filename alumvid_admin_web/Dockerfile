# Panel web del administrador AlumVid.
# 1) Compila la app Flutter para web.
# 2) La sirve con nginx, que ademas hace de proxy hacia el API Gateway y el
#    WebSocket de logistica, para que el navegador use un unico origen (sin CORS).
ARG FLUTTER_VERSION=3.44.0

FROM ghcr.io/cirruslabs/flutter:${FLUTTER_VERSION} AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
ARG GOOGLE_MAPS_API_KEY=""
RUN flutter build web --release \
    --dart-define=GOOGLE_MAPS_API_KEY=${GOOGLE_MAPS_API_KEY}

FROM nginx:1.27-alpine AS development
ENV GATEWAY_UPSTREAM=http://gateway-service:8080 \
    LOGISTICA_UPSTREAM=http://logistica-service:8083
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
    CMD wget -q --spider http://127.0.0.1/ || exit 1

# Production target: isolated static SPA; the API and WSS use their own public origin.
FROM build AS production-build
ARG API_BASE_URL=https://api.mateovghost.com
ARG WEB_BASE_URL=https://app.mateovghost.com
ARG WS_BASE_URL=wss://api.mateovghost.com
RUN flutter build web --release --dart-define=APP_ENV=production \
    --dart-define=API_BASE_URL=${API_BASE_URL} \
    --dart-define=WEB_BASE_URL=${WEB_BASE_URL} \
    --dart-define=WS_BASE_URL=${WS_BASE_URL}
FROM nginxinc/nginx-unprivileged:1.27-alpine AS production
COPY nginx/production.conf /etc/nginx/conf.d/default.conf
COPY --from=production-build /app/build/web /usr/share/nginx/html
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD wget -q --spider http://127.0.0.1:8080/healthz || exit 1
