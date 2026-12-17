# syntax=docker/dockerfile:1
# Image de l'API Spring Boot (Lab 13). Le jar est construit DANS Docker :
# l'image ne depend plus d'un "mvn package" lance avant sur la machine.

# ---- Etape 1 : compilation avec le wrapper Maven (meme outil que la CI) ----
FROM eclipse-temurin:25-jdk-alpine AS build
WORKDIR /src
# wrapper et pom d'abord pour garder les dependances en cache
COPY .mvn .mvn
COPY mvnw pom.xml ./
# securite si mvnw arrive avec des fins de ligne CRLF ou sans bit x
RUN sed -i 's/\r$//' mvnw && chmod +x mvnw \
 && ./mvnw -B -q -ntp dependency:go-offline
COPY src src
# les tests tournent dans la CI (mvn verify), pas dans le build de l'image
RUN ./mvnw -B -q -ntp package -DskipTests
# finalName=app dans le pom : un seul fichier possible (target/app.jar)
RUN java -Djarmode=tools -jar target/app.jar extract --layers --launcher --destination extracted \
 && mkdir -p extracted/snapshot-dependencies

# ---- Etape 2 : image d'execution, JRE seulement ----
FROM eclipse-temurin:25-jre-alpine AS runtime
# correctifs de securite des paquets Alpine, puis utilisateur non root
RUN apk upgrade --no-cache \
 && addgroup -S app && adduser -S app -G app
WORKDIR /app
# jar en couches : dependances (changent rarement) puis code (change souvent)
COPY --from=build --chown=app:app /src/extracted/dependencies/ ./
COPY --from=build --chown=app:app /src/extracted/spring-boot-loader/ ./
COPY --from=build --chown=app:app /src/extracted/snapshot-dependencies/ ./
COPY --from=build --chown=app:app /src/extracted/application/ ./
USER app
# profil prod : datasource fournie par SPRING_DATASOURCE_URL / USERNAME / PASSWORD
ENV SPRING_PROFILES_ACTIVE=prod
EXPOSE 8080
# l'image alpine n'a pas curl : wget de busybox sur /api/health
HEALTHCHECK --interval=10s --timeout=3s --start-period=60s --retries=5 \
  CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/api/health"]
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "org.springframework.boot.loader.launch.JarLauncher"]
