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

FROM nginx:1.27-alpine
ENV GATEWAY_UPSTREAM=http://gateway-service:8080 \
    LOGISTICA_UPSTREAM=http://logistica-service:8083
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
HEALTHCHECK --interval=10s --timeout=3s --retries=5 \
    CMD wget -q --spider http://127.0.0.1/ || exit 1
