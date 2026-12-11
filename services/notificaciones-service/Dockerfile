FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /build
COPY pom.xml .
COPY src src
RUN --mount=type=cache,target=/root/.m2,id=alumvid-production-maven,sharing=locked mvn -B -ntp package -DskipTests
FROM eclipse-temurin:21-jre-alpine
RUN apk add --no-cache wget && addgroup -S app && adduser -S app -G app
WORKDIR /app
COPY --from=build /build/target/notificaciones-service-1.0.0.jar app.jar
HEALTHCHECK --interval=30s --timeout=5s --start-period=120s --retries=5 CMD wget -q --spider http://127.0.0.1:8091/actuator/health || exit 1
USER app
EXPOSE 8091
ENTRYPOINT ["java", "-jar", "app.jar"]
