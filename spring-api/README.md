# spring-api

API produits en Spring Boot 3.5 (Java 21), reprise du Lab 11 et adaptee au Lab 13 (CI/CD). Le contrat commun est decrit dans le README a la racine.

## Lancer en local

```bash
export DB_HOST=localhost DB_PORT=3306 DB_DATABASE=products_spring DB_USERNAME=root DB_PASSWORD=... API_KEY=...
./mvnw spring-boot:run          # profil dev par defaut, port 8080 (PORT pour changer)
```

Les variables `SPRING_DATASOURCE_URL`, `SPRING_DATASOURCE_USERNAME` et `SPRING_DATASOURCE_PASSWORD` passent avant les valeurs du profil dev (c'est ce qu'utilisent la CI et Docker).

## Tests

```bash
./mvnw -B -ntp verify
```

- `ProductControllerTest` (surefire) : MockMvc sur H2, toujours lance, rapport dans `target/surefire-reports/`.
- `ProductMysqlIT` (failsafe) : lance seulement si `SPRING_DATASOURCE_URL` commence par `jdbc:mysql:`, rapport dans `target/failsafe-reports/`.

## Docker

```bash
docker build -t spring-api:local .
```

Build multi-stage (le jar est construit dans l'image), JRE Temurin 21 alpine, utilisateur `app`, HEALTHCHECK sur `/api/health`.
