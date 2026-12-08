# OliveConnect backend - production image (Railway / Render compatible)
# - Maven dependency layer cached separately
# - JVM capped for small containers (tune via JAVA_TOOL_OPTIONS)
# - listens on $PORT (injected by Railway/Render), defaults to 8080

# ---- build stage -----------------------------------------------------------
FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /app

COPY pom.xml ./
RUN mvn -B -q dependency:go-offline

COPY src/ src/
RUN mvn -B -q -DskipTests package

# ---- runtime stage ---------------------------------------------------------
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app

RUN addgroup -S oliveconnect && adduser -S -G oliveconnect oliveconnect
COPY --from=build /app/target/oliveconnect.jar /app/app.jar
RUN mkdir -p /app/logs && chown -R oliveconnect:oliveconnect /app/logs

USER oliveconnect
ENV PORT=8080
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=90s --retries=5 \
  CMD wget -qO- "http://127.0.0.1:${PORT}/actuator/health" || exit 1

ENTRYPOINT ["sh", "-c", "exec java -jar /app/app.jar --server.port=${PORT:-8080}"]
