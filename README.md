# Lab 13 : pipeline CI/CD pour applications backend avec GitHub Actions

Ce depot contient trois API produits (Spring Boot, Express, Laravel) reprises du Lab 11 et les workflows GitHub Actions qui les testent, construisent leurs images Docker, les publient sur GitHub Container Registry (GHCR) et les deploient dans une demo. J'ai aussi ajoute les pratiques DevSecOps demandees (droits minimaux, Dependabot, scan Trivy) et les trois exercices (Trivy, canary, notification Slack).

Important : je n'ai pas pousse le depot. Les workflows ont ete valides en local (actionlint, yamllint, memes commandes que la CI contre un vrai MySQL 8, builds Docker, demo compose, smoke tests, Trivy), mais aucun n'a tourne sur GitHub. Les etapes a faire a la main sont dans [docs/PUSH_AND_VERIFY.md](docs/PUSH_AND_VERIFY.md).

## Structure

```
backend-cicd-lab/
  spring-api/                Spring Boot 3.5, Java 21, Maven wrapper, JUnit 5 + MockMvc
  express-api/               Express 5 (CommonJS), Jest + Supertest + jest-junit, ESLint
  laravel-api/               Laravel 12, PHP 8.3, PHPUnit, image Apache
  .github/workflows/
    spring-ci.yml            "Spring Boot CI"
    express-ci.yml           "Express.js CI"
    laravel-ci.yml           "Laravel CI"
    docker-build.yml         "Docker Build" (build, Trivy, push GHCR)
    cd-demo.yml              "CD Demo" (deploiement demo + smoke tests, VPS optionnel)
    notify-slack.yml         workflow reutilisable (exercice 3)
  .github/dependabot.yml
  docker-compose.demo.yml    les trois images + MySQL, utilise par la CD
  deploy/mysql-init/         creation des trois bases de la demo
  scripts/smoke-test.sh      smoke test (BASE_URL, API_KEY)
  scripts/canary.sh          pilotage du canary (exercice 2)
  canary/                    compose + nginx du canary
  docs/PUSH_AND_VERIFY.md    checklist pour pousser et verifier sur GitHub
```

## Prerequis (etape 1)

| Outil | Demande par le lab | Utilise ici |
|---|---|---|
| Git / GitHub | oui | Git local, aucun remote |
| JDK | 21 | Temurin 21.0.13 en local, Temurin 21 dans la CI et l'image |
| Maven | 3.9+ | wrapper `./mvnw` (pas de Maven installe), meme commande en CI et dans le Dockerfile |
| Node | 20+ | 22.15 en local, **20** dans la CI et l'image (j'ai aussi lance la CI Express dans `node:20`) |
| PHP | 8.2+ | 8.4 en local, **8.3** dans la CI et l'image (voir plus bas) |
| Composer | oui | 2.11 en local, `composer:2` dans l'image |
| Laravel | 10+ | 12 |
| Docker | oui | 29.2, Compose v2 |
| MySQL | 8 | `mysql:8.0` (service container de la CI, demo, canary) |

**PHP 8.3 au lieu de 8.2.** Composer refuse Laravel 10 et 11 (avis de securite non corriges sur ces versions en fin de vie), j'ai donc garde Laravel 12 du Lab 11. Son `composer.lock` est resolu pour la plateforme PHP 8.3 (`config.platform.php = 8.3.30`) et contient des paquets de dev qui demandent PHP 8.3 au minimum : avec `php-version: 8.2`, `composer install` echouerait dans la CI. Le workflow et l'image utilisent donc PHP 8.3.

## CI, livraison continue, deploiement continu (etape 2)

- **Integration continue (CI)** : a chaque push ou pull request, le code est compile, lint et teste automatiquement. Le but est de valider la qualite le plus tot possible : un commit qui casse un test est signale tout de suite.
- **Livraison continue (continuous delivery)** : apres une CI verte, on prepare automatiquement un artefact deployable (ici une image Docker taguee et publiee sur GHCR). La mise en production reste une decision humaine.
- **Deploiement continu (continuous deployment)** : l'artefact valide est deploye automatiquement, sans intervention. Ici le workflow `CD Demo` deploie sur le runner (demo jetable) et, si les secrets existent, sur un VPS.

GitHub Actions orchestre tout cela : un **evenement** Git (push, pull_request, fin d'un autre workflow) declenche un **workflow** (fichier YAML dans `.github/workflows/`). Le workflow contient des **jobs** qui tournent sur des **runners** (machines virtuelles `ubuntu-latest`), chaque job est une suite de **steps** (commandes shell ou actions reutilisables). Les jobs peuvent produire des **artefacts** (rapports JUnit, rapports Trivy) et utiliser des **secrets** chiffres. `workflow_run` permet d'enchainer les workflows.

## Architecture (etape 3)

```mermaid
flowchart LR
    dev[Developpeur] -->|git push sur main / pull request| gh[(GitHub)]

    subgraph CI["CI par API (on: push, pull_request, filtres de chemins)"]
        sci["Spring Boot CI<br/>mvnw verify + MySQL"]
        eci["Express.js CI<br/>npm ci, lint, Jest + MySQL"]
        lci["Laravel CI<br/>composer, migrate, PHPUnit + MySQL"]
    end

    gh --> sci & eci & lci
    sci & eci & lci -->|artefacts| junit[[Rapports JUnit]]

    subgraph DB["Docker Build (on: workflow_run, conclusion success)"]
        sel[select : API dont la CI a reussi] --> pub["publish : build, Trivy, push"]
    end

    sci & eci & lci -->|completed sur main| sel
    pub -->|sha-xxxxxxx, latest| ghcr[(GHCR<br/>ghcr.io/owner/*-api)]
    pub -->|artefact| trivy[[Rapports Trivy]]

    subgraph CD["CD Demo (on: workflow_run Docker Build)"]
        demo["deploy-demo : pull, compose up,<br/>smoke tests, down"] --> vps["deploy-vps : SSH<br/>(si secrets)"]
    end

    pub -->|completed| demo
    ghcr --> demo
    secrets{{Secrets : GITHUB_TOKEN, API_KEY,<br/>SLACK_WEBHOOK_URL, DEPLOY_*}} -.-> pub & demo & vps
    CI & DB & CD -.->|if failure| slack[notify-slack]
```

Chaine complete : **push sur main -> CI de l'API modifiee -> Docker Build (cette API seulement) -> CD Demo**. Chaque job tourne sur un runner `ubuntu-latest` neuf ; les jobs CI demarrent un conteneur de service MySQL 8 sur ce runner.

## Le depot (etape 4)

Les trois API viennent du Lab 11 (copiees, pas deplacees ; le dossier `lab11` n'a pas ete modifie). Je les ai adaptees :

| | Spring | Express | Laravel |
|---|---|---|---|
| Ajout de `GET /api/health` (public, 200 `{"status":"UP"}`) | oui, `/health` garde | oui, `/health` garde | oui, `/health` garde |
| Tests | JUnit 5 + MockMvc (H2) + test d'integration MySQL (failsafe) | Mocha remplace par **Jest + Supertest**, jest-junit, pool simule + test d'integration MySQL | PHPUnit (Feature), sur MySQL dans la CI |
| Lint | | **ESLint** 10 (config flat) | |
| Variables BD | `SPRING_DATASOURCE_*` (le profil dev lit aussi `DB_*`) | `DB_HOST`, `DB_PORT`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` | idem + `DB_CONNECTION` |
| Dockerfile | multi-stage, build dans Docker | `node:20-alpine` | **Apache** (`php:8.3-apache`), plus PHP-FPM + nginx |

Contrat commun : `Product {id, name, price}`, `GET/POST/PUT/DELETE /api/products`, `PATCH /api/products/{id}/price` (Lab 11), `GET /health` et `GET /api/health`. Les routes `/api/products/**` demandent `Authorization: Bearer <API_KEY>` (exercice du Lab 11), les routes de sante sont publiques.

Le depot a ete cree avec `git init -b main` (et `git branch -M main` au cas ou la branche par defaut serait `master`). Il n'y a **aucun remote** : les commandes `git remote add` et `git push` sont uniquement dans `docs/PUSH_AND_VERIFY.md`. `.gitattributes` force les fins de ligne LF (important pour `mvnw`, les scripts shell et les YAML, car ma config Git Windows a `core.autocrlf=true`) et `mvnw` est enregistre avec le bit executable (`git update-index --chmod=+x`, mode 100755). `package-lock.json` et `composer.lock` sont versionnes (necessaires a `npm ci` et a une installation reproductible).

## Les workflows CI (etapes 5 a 12)

Points communs aux trois fichiers :

- `on: push` (main) et `pull_request` (vers main) avec un filtre `paths` sur le dossier de l'API et sur le fichier du workflow, plus `workflow_dispatch` ;
- `concurrency` par workflow et par ref, avec `cancel-in-progress: true` ;
- `permissions: contents: read` au niveau du workflow ;
- `defaults.run.working-directory` sur le dossier de l'API ;
- un service `mysql:8.0` avec `MYSQL_ROOT_PASSWORD`, `MYSQL_DATABASE: test_db`, `ports: 3306:3306` et un healthcheck **avec identifiants** (`mysqladmin ping -h 127.0.0.1 -uroot -proot`, interval 10s, timeout 5s, retries 10, start-period 20s) ;
- une etape "Attendre MySQL" (boucle `mysqladmin ping`) en filet de securite ;
- les rapports JUnit publies avec `actions/upload-artifact` et `if: always()` (meme si les tests echouent) ;
- un job `notify-failure` (exercice 3).

Le mot de passe `root` des services MySQL est celui d'un conteneur jetable qui n'existe que pendant le job : ce n'est pas un secret, je l'ai indique en commentaire.

### Spring Boot CI (`spring-ci.yml`)

`actions/setup-java` (Temurin 21, `cache: maven` avec `cache-dependency-path: spring-api/pom.xml`), puis une seule commande `./mvnw -B -ntp verify` : compilation, tests unitaires (surefire), package, tests d'integration (failsafe). Le lab lancait `mvn package` puis `mvn test`, donc les tests tournaient deux fois.

- `ProductControllerTest` (8 tests MockMvc) tourne toujours sur H2 : `@TestPropertySource` passe avant les variables d'environnement, donc meme avec `SPRING_DATASOURCE_URL` defini il reste sur H2.
- `ProductMysqlIT` (2 tests) n'est actif que si `SPRING_DATASOURCE_URL` commence par `jdbc:mysql:` : il verifie que la datasource est bien MySQL et fait un aller-retour creation / lecture / suppression.
- Artefact `spring-junit-reports` : `target/surefire-reports/` et `target/failsafe-reports/`. Un tableau recapitulatif est ecrit dans `$GITHUB_STEP_SUMMARY` (sans action tierce).

### Express.js CI (`express-ci.yml`)

`actions/setup-node` (Node 20, `cache: npm`, `cache-dependency-path: express-api/package-lock.json`), `npm ci`, `npm run lint` **avant** les tests, puis `npm test -- --ci`. Jest ecrit `reports/junit.xml` avec jest-junit (artefact `express-junit-report`).

- `test/products.test.js` : les routes avec un depot en memoire ;
- `test/productRepository.test.js` : le depot MySQL avec un pool simule (`jest.mock('../src/db')`) ;
- `test/mysql.integration.test.js` : vrai MySQL, actif seulement si `DB_HOST` est defini (`describe.skip` sinon).

ESLint 10 avec une configuration flat (`eslint.config.js`, `@eslint/js` recommended + globales Node et Jest), scripts `lint` et `lint:fix`. Je n'ai pas mis `continue-on-error: false` : c'est deja la valeur par defaut.

### Laravel CI (`laravel-ci.yml`)

`shivammathur/setup-php@v2` (PHP 8.3, extensions `mbstring, pdo_mysql, zip`, `tools: composer:v2`, `coverage: none`), cache Composer, `cp .env.example .env`, `composer install --no-interaction --prefer-dist --no-progress`, `php artisan key:generate`, `php artisan migrate --force` sur le MySQL du service, puis `php artisan test --log-junit reports/junit.xml` (artefact `laravel-junit-report`).

Le lab utilise `--working-dir=laravel-api` sur `php artisan` : cette option n'existe pas pour artisan (seulement pour composer), d'ou `defaults.run.working-directory`. Le lab active xdebug pour la couverture, ce qui ralentit beaucoup les tests : j'ai mis `coverage: none` (il faudrait `pcov` si on voulait un rapport de couverture).

Les variables `DB_CONNECTION=mysql`, `DB_DATABASE=test_db`... sont definies au niveau du job. Dans `phpunit.xml`, les `<env>` (sqlite en memoire) n'ont pas `force="true"`, donc ils n'ecrasent pas une variable deja definie : en local les tests tournent sur SQLite, dans la CI sur MySQL, sans changer le code.

### Variables d'environnement (etape 11)

| | Spring | Express | Laravel |
|---|---|---|---|
| Hote | dans `SPRING_DATASOURCE_URL` | `DB_HOST=127.0.0.1` | `DB_HOST=127.0.0.1` |
| Port | dans l'URL (3306) | `DB_PORT=3306` | `DB_PORT=3306` |
| Base | dans l'URL (`test_db`) | `DB_DATABASE=test_db` | `DB_DATABASE=test_db` |
| Utilisateur | `SPRING_DATASOURCE_USERNAME=root` | `DB_USERNAME=root` | `DB_USERNAME=root` |
| Mot de passe | `SPRING_DATASOURCE_PASSWORD=root` | `DB_PASSWORD=root` | `DB_PASSWORD=root` |
| Autre | | | `DB_CONNECTION=mysql` |

Chaque application a des valeurs par defaut pour le dev local. Pour Express, j'ai aligne les noms sur Laravel (`DB_USERNAME`, `DB_DATABASE`) ; les anciens noms du Lab 11 (`DB_USER`, `DB_NAME`) sont encore acceptes en repli.

### Cache (etape 12)

- Maven : `cache: maven` de `setup-java` (cle sur `spring-api/pom.xml`). La version manuelle du lab (`actions/cache` sur `~/.m2/repository`) est gardee en commentaire dans `spring-ci.yml`, avec la cle limitee a `hashFiles('spring-api/pom.xml')` au lieu de `**/pom.xml`.
- npm : `cache: npm` de `setup-node` (cle sur `express-api/package-lock.json`).
- Composer : `actions/cache` sur le dossier donne par `composer config cache-files-dir`, cle `hashFiles('laravel-api/composer.lock')` et `restore-keys`.
- Docker : `cache-from` / `cache-to` `type=gha` par image (scope).

## Secrets (etape 13)

Configuration : **Settings > Secrets and variables > Actions** (secrets du depot) ou dans un environnement (`demo`, `production`).

| Secret | Obligatoire | Utilisation |
|---|---|---|
| `GITHUB_TOKEN` | fourni automatiquement | login GHCR, lecture des paquets dans la CD |
| `API_KEY` | non | cle passee aux trois API dans la CD (sinon cle aleatoire jetable) ; exemple de verification dans `spring-ci.yml` |
| `SLACK_WEBHOOK_URL` | non | notification d'echec |
| `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY`, `DEPLOY_KNOWN_HOSTS` | non | deploiement VPS par SSH |

L'exemple du lab fait `echo "Using key $API_KEY"`, ce qui ecrit le secret dans les logs (GitHub le masque, mais il ne faut jamais compter la-dessus). Mon exemple verifie seulement que le secret existe (`[ -n "$API_KEY" ]`) et le passe a l'application par `env`. Dans la CD, les valeurs generees sont masquees avec `::add-mask::` et ecrites dans un fichier de `$RUNNER_TEMP`, supprime a la fin.

Un secret ne peut pas etre teste directement dans un `if:`. Je le copie dans une variable d'environnement du job et je teste `env.SLACK_WEBHOOK_URL != ''`. Sans les secrets optionnels, tous les workflows restent verts : les etapes concernees sont ignorees avec une notice.

## Images Docker (etapes 14 a 16)

| Image | Base | Points principaux |
|---|---|---|
| `spring-api` | `eclipse-temurin:21-jdk-alpine` (build) puis `eclipse-temurin:21-jre-alpine` | le jar est construit **dans** Docker (`./mvnw package -DskipTests`), `finalName=app` donc un seul `target/app.jar` possible, jar extrait en couches, utilisateur `app`, `EXPOSE 8080`, HEALTHCHECK `wget` sur `/api/health` |
| `express-api` | `node:20-alpine` | `npm ci --omit=dev` (`--only=production` est obsolete), `USER node`, `EXPOSE 3000`, HEALTHCHECK `wget`, `CMD ["node","server.js"]` |
| `laravel-api` | `php:8.3-apache` | Composer copie depuis `composer:2`, `pdo_mysql`, `a2enmod rewrite`, DocumentRoot et `<Directory>` sur `public/`, `composer install --no-dev --no-scripts --no-autoloader` puis `dump-autoload --optimize` apres la copie du code, droits sur `storage` et `bootstrap/cache`, Apache sur 8080 en `www-data`, migrations au demarrage (entrypoint) et pas au build, `APP_KEY` fournie par l'environnement, HEALTHCHECK `curl` sur `/api/health` |

J'ai pris les variantes alpine de Temurin (le lab dit `21-jdk` / `21-jre`) parce qu'elles sont plus petites et contiennent `wget` pour le healthcheck. Chaque API a un `.dockerignore` (`.env`, `node_modules`, `vendor`, `target`, tests, rapports).

Images construites sur ma machine (Docker 29.2, `docker images` : taille compressee du contenu / espace disque) :

| Image | Contenu | Disque | Build |
|---|---|---|---|
| `spring-api` | 137 MB | 429 MB | OK |
| `express-api` | 57,9 MB | 237 MB | OK |
| `laravel-api` | 198 MB | 836 MB | OK (la base `php:8.3-apache` Debian est lourde, et la couche `apt-get upgrade` ajoute du volume) |

hadolint passe sur les trois Dockerfiles (seule l'info DL3066 sur les noms d'utilisateur non numeriques reste ; DL3008 et DL3005 sont ignores explicitement avec un commentaire qui explique pourquoi).

## Docker Build et GHCR (etapes 17 et 18)

`docker-build.yml` corrige plusieurs defauts de la version du lab :

1. **Quelle CI ?** `workflow_run` se declenche a la fin de n'importe lequel des trois workflows, quelle que soit sa conclusion. Je ne construis rien si `conclusion != success`, et seulement l'API dont la CI vient de finir. Le lab propose `if: ... github.event.workflow_run.name == matrix.workflow` au niveau du job, mais le contexte `matrix` n'est pas disponible dans le `if:` d'un job (il est evalue avant l'expansion de la matrice, actionlint le signale). J'ai donc un petit job `select` qui calcule la matrice (avec `jq`) et les jobs suivants l'utilisent via `fromJSON`. Resultat identique : une seule image construite par run.
2. **Quel commit ?** `actions/checkout` avec `ref: ${{ github.event.workflow_run.head_sha }}` : on construit le commit qui a ete teste, pas la derniere version de main.
3. **Quelles images ?** Les trois (matrice), plus seulement Spring.
4. **Nom des images** : `ghcr.io/<owner>/spring-api`, `express-api`, `laravel-api`. Le proprietaire est mis en minuscules (`${OWNER,,}`) car GHCR refuse les majuscules ; `docker/metadata-action` produit les tags `sha-<court>` et `latest` et les labels OCI, dont `org.opencontainers.image.source` qui relie le paquet au depot.
5. **Push** : job `publish` uniquement sur `workflow_run` (donc main, apres une CI reussie), avec `permissions: contents: read, packages: write` sur ce seul job. Login avec `docker/login-action` sur `ghcr.io`, `username: ${{ github.actor }}`, `password: ${{ secrets.GITHUB_TOKEN }}`. Contrairement a ce que dit le lab, `GITHUB_TOKEN` n'est pas reserve aux depots prives : il est cree automatiquement pour chaque run, dans tous les depots.
6. **Pull requests** : le job `validate` construit et scanne les trois images sans push et sans droit d'ecriture, pour valider les Dockerfiles avant la fusion.
7. Cache `type=gha` (un scope par image).

`workflow_run` ne fonctionne qu'avec la version du workflow presente sur la **branche par defaut** : modifier `docker-build.yml` ou `cd-demo.yml` dans une PR n'a aucun effet sur ce declencheur tant que la PR n'est pas fusionnee.

Le premier paquet publie sur GHCR est **prive**. Pour le rendre public : page du paquet > Package settings > Change visibility. Si le paquet n'apparait pas sur la page du depot : Package settings > Connect repository.

Tirer une image publiee :

```bash
docker pull ghcr.io/<owner>/spring-api:latest
docker pull ghcr.io/<owner>/express-api:sha-1a2b3c4
```

## CD Demo (etape 19)

Le lab se contente d'un `echo`. `cd-demo.yml` fait un vrai deploiement de demonstration sans compte externe :

1. declenche par `workflow_run` sur `Docker Build` (main), seulement si la conclusion est `success` et si ce run venait lui-meme d'une CI (donc a publie des images) ; `environment: demo` ;
2. login GHCR (`packages: read`), verification que les trois images `latest` existent (au premier push, les trois Docker Build tournent en parallele : si une image manque encore, le job s'arrete proprement avec une notice et le run suivant fera le deploiement) ;
3. generation des mots de passe, de la cle Laravel et (si le secret n'existe pas) d'une cle API jetable, masques dans les logs ;
4. `docker compose -f docker-compose.demo.yml up -d --wait` (MySQL + les trois API, healthchecks) ;
5. smoke tests sur les trois API ;
6. logs si echec, puis `down -v` dans tous les cas.

Le job `deploy-vps` est optionnel : il ne fait quelque chose que si `DEPLOY_HOST`, `DEPLOY_USER`, `DEPLOY_SSH_KEY` et `DEPLOY_KNOWN_HOSTS` existent. Il se connecte en SSH avec la cle d'hote epinglee (`StrictHostKeyChecking=yes` et un `known_hosts` fourni en secret) et lance `docker compose pull` puis `up -d --wait` dans `DEPLOY_PATH`. Aucun secret n'est affiche. Fly.io ou Render seraient des alternatives (deploiement d'une image depuis GHCR avec leur CLI ou un deploy hook), mais je ne les ai pas utilises pour ne dependre d'aucun compte.

`docker-compose.demo.yml` : ports de l'hote configurables (`SPRING_HOST_PORT`, `EXPRESS_HOST_PORT`, `LARAVEL_HOST_PORT`, valeurs par defaut 8080, 3000, 8000), MySQL non publie, une base par API creee par `deploy/mysql-init/01-databases.sh` avec un utilisateur `app` aux droits limites, healthcheck MySQL par une vraie requete, `depends_on: condition: service_healthy`. Tous les mots de passe viennent du fichier d'environnement (`${VAR:?message}` pour echouer clairement s'il en manque un).

### Rollback

Les images sont taguees `sha-<commit>` en plus de `latest`. Pour revenir a une version precedente :

```bash
# sur le serveur (ou en local avec la demo)
IMAGE_TAG=sha-1a2b3c4 docker compose -f docker-compose.demo.yml --env-file .env up -d --wait
```

Cote Git, un `git revert` du commit fautif sur main relance toute la chaine (CI, image, CD) avec le code precedent. Pour l'API Express, le script canary fait aussi un rollback automatique (exercice 2).

## Smoke tests (etape 20)

`scripts/smoke-test.sh` lit `BASE_URL` (par defaut `http://localhost:8080`) et `API_KEY`, utilise `curl --retry 10 --retry-delay 3 --retry-connrefused`, verifie que `GET /api/health` renvoie 200 avec `"status":"UP"` et que `GET /api/products` renvoie 200 avec un tableau JSON (`jq` si present, sinon premier caractere). Il sort avec un code non nul a la premiere erreur. L'URL `http://demo.example.com` du lab est un exemple qui ne repond pas : en CI j'utilise les ports de la demo, et `BASE_URL` pour un vrai serveur.

```bash
BASE_URL=http://localhost:8080 API_KEY=... ./scripts/smoke-test.sh
```

## DevSecOps (etape 21) et securite

- `permissions: contents: read` en tete de **chaque** workflow ; seuls le job `publish` (`packages: write`) et le job `deploy-demo` (`packages: read`) elargissent leurs droits.
- `.github/dependabot.yml` : Maven (`/spring-api`), npm (`/express-api`), Composer (`/laravel-api`), Docker (les trois Dockerfiles) et GitHub Actions, chaque semaine.
- Actions tierces epinglees au moins sur une version majeure (`@v7`, `@v2`...). J'ai pris les majeures actuelles plutot que les `@v4` du lab (les v4 tournent sur Node 20, runtime abandonne par les runners) ; Dependabot les fera evoluer. `aquasecurity/trivy-action` est epinglee sur un SHA complet (un tag peut etre deplace apres coup, un SHA non). L'epinglage par SHA de toutes les actions serait plus strict encore ; je ne l'ai pas fait pour les actions officielles `actions/*` et `docker/*`.
- Aucun secret dans les logs ; les valeurs du contexte `github` utilisees dans des scripts passent par `env:` (pas d'injection de commande).
- Pas de `pull_request_target` : les PR venant de forks tournent avec un token en lecture seule et sans secrets ; rien n'est publie depuis une PR.
- Images non root, `APP_DEBUG=false` et `ServerTokens Prod` dans l'image Laravel, `.env` jamais copie dans une image ni versionne (seulement des `.env.example` avec `change-me`).
- Scan Trivy des images (exercice 1) avec une porte sur les failles HIGH/CRITICAL corrigeables.

## Exercices (etape 22)

### 1. Trivy

Dans `docker-build.yml`, chaque image construite est scannee deux fois avec `aquasecurity/trivy-action` : un rapport SARIF complet (HIGH, CRITICAL) publie en artefact `trivy-<image>`, puis une porte `severity: HIGH,CRITICAL`, `ignore-unfixed: true`, `exit-code: 1` : si une faille corrigeable reste, le job echoue et l'image n'est pas poussee. Les failles acceptees sont listees, avec leur justification, dans le `.trivyignore` de chaque API (option `trivyignores`). J'ai choisi l'artefact plutot que l'onglet Security, qui demande `security-events: write` et, pour un depot prive, GitHub Advanced Security.

Scan reel des trois images construites en local (Trivy, image `aquasec/trivy`, severites HIGH et CRITICAL) :

| Image | Premier build | Apres correction | Porte (corrigeables, `.trivyignore`) |
|---|---|---|---|
| `express-api` | 51 : 14 HIGH Alpine (busybox, openssl) + 37 (35 HIGH, 2 CRITICAL) dans le npm embarque dans `node:20-alpine` | **0** | passe |
| `spring-api` | 25 : 12 HIGH Alpine + 13 (6 HIGH, 7 CRITICAL) dans les jars (jackson 2.21.4, tomcat 10.1.55, spring-webmvc 6.2.19) | **2 CRITICAL** (spring-webmvc) | passe |
| `laravel-api` | 299 (292 HIGH, 7 CRITICAL), tous des paquets Debian 13, dont 194 corrigeables | **66** (65 HIGH, 1 CRITICAL), aucun corrigeable pour l'instant | passe |

Corrections appliquees :

- Express : `apk upgrade` et suppression de npm, npx et corepack de l'image finale (inutiles a l'execution). Node 20 est en fin de vie depuis avril 2026, son image n'est plus reconstruite : je garde Node 20 parce que le lab le demande, mais il faudrait passer a Node 22 ou 24 LTS.
- Spring : `apk upgrade`, et dans le pom `jackson-bom.version` 2.21.10 et `tomcat.version` 10.1.63 (Spring Boot 3.5.16, la derniere 3.5, embarque des versions plus anciennes). Les deux failles de `spring-webmvc` 6.2.x ne sont corrigees que dans Spring Framework 7 (Spring Boot 4) : je les ai mises dans `spring-api/.trivyignore` avec la raison, la migration vers Boot 4 depassant ce lab.
- Laravel : `apt-get upgrade` et suppression des en-tetes de compilation (`linux-libc-dev`, `libc6-dev`) apres l'installation des extensions. Les 66 restantes n'ont pas encore de correctif Debian ; elles passent la porte grace a `ignore-unfixed` et seront corrigees par une reconstruction quand Debian publiera les paquets.

Ces chiffres datent de mon scan ; la base de failles evolue tous les jours, le resultat sur GitHub peut donc etre different.

### 2. Deploiement canary (Express)

`canary/docker-compose.canary.yml` lance MySQL, `express-stable` (`APP_VERSION=stable`), `express-canary` (`APP_VERSION=canary`) et un nginx devant. La configuration nginx est generee par `scripts/canary.sh` a partir de `canary/nginx/upstream.conf.tmpl` : `weight=9` pour la version stable et `weight=1` pour le canary, soit environ 10 % du trafic sur la nouvelle version. L'API Express ajoute l'en-tete `X-App-Version` a chaque reponse, ce qui permet de compter qui a repondu.

```bash
cp canary/.env.example canary/.env           # puis les change-me
docker tag ghcr.io/<owner>/express-api:sha-ancien express-api:stable
docker tag ghcr.io/<owner>/express-api:sha-nouveau express-api:canary
./scripts/canary.sh start                    # 90 / 10
./scripts/canary.sh check 200                # repartition et taux d'erreur
./scripts/canary.sh auto 200                 # promote si erreurs canary <= MAX_ERROR_RATE (1 %), sinon rollback
./scripts/canary.sh stop
```

`promote` retague l'image canary en stable, recree `express-stable`, envoie 100 % du trafic sur la version stable (rechargement de nginx sans coupure) et arrete le canary. `rollback` remet 100 % sur la version stable et arrete le canary. Pour simuler une version defectueuse, `CANARY_API_KEY` donne au canary une autre cle : ses reponses deviennent des 401.

Execution reelle sur ma machine (projet compose `lab13canary`, front nginx sur le port 33000, la meme image Express taguee `stable` et `canary`) :

| Scenario | Requetes | Stable | Canary | Erreurs canary | Decision |
|---|---|---|---|---|---|
| `check 200` apres `start` | 200 | 180 (90,0 %) | 20 (10,0 %) | 0 | (mesure seule) |
| `auto 200` (canary sain) | 200 | 179 (89,5 %) | 21 (10,5 %) | 0 (0,00 %) | promotion, puis `check 50` : 50/50 sur la version stable |
| `auto 200` avec `CANARY_API_KEY` faussee | 200 | 180 (90,0 %) | 20 (10,0 %) | 20 (100 %, des 401) | rollback, code de sortie 1, puis `check 20` : 20/20 sur la version stable |

Le round-robin pondere de nginx donne une repartition presque exacte (1 requete sur 10). Ce test m'a fait trouver un bug dans mon script : relancer `start` alors que le front tournait deja reecrivait la configuration sans recharger nginx, le canary recevait donc 0 % du trafic (le script a refuse de promouvoir un canary sans trafic, ce qui est le comportement voulu). `start` recharge maintenant nginx dans tous les cas.

Limite : c'est une demonstration locale. Un vrai canary en production demande une infrastructure que ce lab n'a pas (Kubernetes avec Argo Rollouts ou Flagger, un service mesh ou un load balancer manage, et des metriques reelles comme le taux de 5xx et la latence sur plusieurs minutes, pas 200 requetes).

### 3. Notification Slack

`notify-slack.yml` est un workflow reutilisable (`on: workflow_call`). Chaque workflow a un job `notify-failure` avec `needs:` sur ses autres jobs et `if: failure()`, qui lui transmet `SLACK_WEBHOOK_URL`. Si le secret n'existe pas, l'etape est ignoree avec une notice et le job reste vert. Le message contient le depot, le workflow, la branche et le lien du run ; il est construit avec `jq` (echappement JSON correct) et le webhook n'est jamais affiche. Les PR venant de forks n'ont pas acces aux secrets, donc pas de notification pour elles.

## Lire les rapports

- **Rapports JUnit** : page du run > section "Artifacts" en bas > `spring-junit-reports`, `express-junit-report` ou `laravel-junit-report` (zip de fichiers XML JUnit, lisibles par n'importe quel outil CI ou IDE). Pour Spring, le resume est aussi dans l'onglet "Summary" du run.
- **Rapports Trivy** : artefact `trivy-<image>` (SARIF, ouvrable dans VS Code avec l'extension SARIF Viewer) ; la table de la porte est dans les logs de l'etape "Trivy (porte ...)".
- En local : `spring-api/target/surefire-reports/`, `spring-api/target/failsafe-reports/`, `express-api/reports/junit.xml`, `laravel-api/reports/junit.xml`.

## Verifications faites en local

Tout ce qui suit a ete lance sur ma machine (Windows 11, Docker 29.2). Rien n'a tourne sur GitHub.

| Verification | Commande | Resultat reel |
|---|---|---|
| Syntaxe des workflows | `docker run rhysd/actionlint` (1.7.12, avec shellcheck sur les blocs `run:`) | 0 erreur sur les 6 fichiers |
| YAML | `docker run cytopia/yamllint` (1.32.0) avec `.yamllint.yml` | 0 erreur (workflows, dependabot, deux compose) |
| Scripts shell | `docker run koalaman/shellcheck` | 0 alerte (`smoke-test.sh`, `canary.sh`, `01-databases.sh`, `entrypoint.sh`) |
| Dockerfiles | `docker run hadolint/hadolint` | OK (info DL3066 seulement) |
| Spring CI | `./mvnw -B -ntp verify` avec `SPRING_DATASOURCE_*` vers un MySQL 8.0 (conteneur `lab13-mysql`, port 3314) | BUILD SUCCESS : 8 tests surefire + 2 tests failsafe sur MySQL, 0 echec (relance apres la mise a jour de Jackson et Tomcat : meme resultat) |
| Express CI | `npm ci`, `npm run lint`, `npm test -- --ci` dans un conteneur `node:20` (Node 20.20.2), `DB_*` vers le meme MySQL | lint OK, 19 tests sur 19 (3 suites, dont le test d'integration MySQL), `reports/junit.xml` genere ; `npm audit --omit=dev` : 0 vulnerabilite |
| Laravel CI | `composer install`, `key:generate`, `migrate --force`, `php artisan test --log-junit reports/junit.xml` avec les `DB_*` de la CI | migrations OK sur MySQL, 11 tests, 47 assertions, 0 echec (8 Feature + 3 Unit) ; aussi 11/11 sur SQLite sans les variables |
| Rapports JUnit | ouverture des XML | `TEST-...ProductControllerTest.xml` (tests="8" failures="0"), `TEST-...ProductMysqlIT.xml` (2), `express-api/reports/junit.xml` (tests="19" failures="0"), `laravel-api/reports/junit.xml` (tests="11" errors="0") |
| Images | `docker build` des trois dossiers | 3 images construites (tailles plus haut) |
| Demo | `docker compose -p lab13demo -f docker-compose.demo.yml --env-file .env up -d --wait` | 4 services healthy, MySQL non publie, bases `products_spring`, `products_express`, `products_laravel` creees |
| Smoke tests | `scripts/smoke-test.sh` sur 48080, 43000 et 48000 | 3 reussis (et 3 reussis depuis un conteneur Linux avec `jq` : 3 produits chacun) ; avec une mauvaise cle : sortie 1 (HTTP 401) ; port ferme : sortie 1 apres les reessais |
| Lancement sans Docker | les trois API sur 38080, 33000 et 38000 + smoke test | 3 reussis |
| Securite des conteneurs | `id` dans chaque conteneur, `curl /.env` | `app`, `node`, `www-data` ; `/.env` sur Laravel : 404 (racine Apache sur `public/`), en-tete `Server: Apache` sans version |
| Trivy | `docker run aquasec/trivy image` | voir l'exercice 1 |
| Canary | `scripts/canary.sh` | voir l'exercice 2 |
| act | | non disponible sur ma machine (pas installe), non essaye |

Sur ma machine, Spring a mis jusqu'a 123 s pour demarrer dans la demo (beaucoup d'autres conteneurs tournaient en meme temps). Le HEALTHCHECK de l'image (start-period 60 s) a donc marque le conteneur `unhealthy` avant qu'il soit pret. J'ai ajoute dans `docker-compose.demo.yml` le meme test avec un `start_period` de 180 s.

Ports : les valeurs par defaut de la demo sont celles du lab (8080, 3000, 8000). D'autres projets tournent sur ma machine, j'ai donc mis 48080, 43000 et 48000 dans mon `.env` local (non versionne). Le front du canary utilise 8088 par defaut, 33000 chez moi.

Ce qui n'a pas pu etre verifie ici : l'execution des workflows sur des runners GitHub, le push sur GHCR, le login GHCR, le cache `type=gha`, l'environnement `demo`, l'envoi Slack et le deploiement SSH (ils demandent GitHub, un webhook ou un serveur). Les commandes des workflows ont ete rejouees a la main, mais le comportement exact des actions (`setup-java`, `setup-php`, `trivy-action`...) ne sera confirme qu'apres le push.

## Problemes connus du lab et corrections

| # | Probleme dans l'enonce | Correction |
|---|---|---|
| 1 | La premiere branche peut s'appeler `master` alors que le push vise `main` | `git init -b main` + `git branch -M main` ; remote et push seulement dans `docs/PUSH_AND_VERIFY.md` |
| 2 | `php artisan ... --working-dir=laravel-api` : artisan n'a pas cette option | `defaults.run.working-directory: laravel-api` |
| 3 | `workflow_run` se declenche pour n'importe lequel des trois workflows, quelle que soit la conclusion, et le checkout prend la branche par defaut | job `select` : rien si `conclusion != success`, seulement l'API concernee ; checkout de `workflow_run.head_sha` |
| 4 | Le Docker Build ne construit que Spring et utilise un proprietaire fictif | matrice des trois images, `ghcr.io/<github.repository_owner en minuscules>/<api>` |
| 5 | L'exemple de secret affiche le secret (`echo "Using key $API_KEY"`) | verification `[ -n "$API_KEY" ]` sans affichage, passage par `env`, `::add-mask::` dans la CD |
| 6 | Healthcheck `mysqladmin ping` sans identifiants | `mysqladmin ping -h 127.0.0.1 -uroot -proot` + retries / start-period + etape d'attente ; requete `SELECT 1` dans les compose |
| 7 | Dockerfile Laravel : pas de Composer dans `php:8.2-apache`, pas de mod_rewrite, Apache sert `/var/www/html` | `COPY --from=composer:2`, `a2enmod rewrite`, DocumentRoot et `<Directory>` sur `public/` |
| 8 | Le Dockerfile Spring copie un jar construit hors de Docker | build multi-stage avec le wrapper, `finalName=app` (un seul jar) |
| 9 | Les tests Maven tournent deux fois (`package` puis `test`) | une seule commande `./mvnw -B -ntp verify` |
| 10 | La couverture xdebug ralentit les tests PHP | `coverage: none` (pcov si une couverture est voulue) |
| 11 | `npm ci --only=production` est obsolete | `npm ci --omit=dev` |
| 12 | "GITHUB_TOKEN fourni pour les depots prives" | il est fourni automatiquement a chaque run, public ou prive ; droits limites par `permissions:` |
| 13 | Les noms d'image doivent etre en minuscules | `${OWNER,,}` avant `metadata-action` |
| 14 | `/api/health` n'existe pas dans les API precedentes et `demo.example.com` est un exemple | `/api/health` ajoute aux trois API (avec `/health` conserve), smoke test sur les ports de la demo ou `BASE_URL` |
| 15 | Le workflow CD ne fait qu'un `echo` | vraie demo : pull GHCR, compose, smoke tests, nettoyage ; VPS optionnel par SSH |
| 16 | Les trois API lisent des noms de variables BD differents | variables adaptees par workflow (`SPRING_DATASOURCE_*` pour Spring, `DB_*` pour Express et Laravel), Express aligne sur Laravel |
| 17 | Le lab ne dit pas d'ou viennent la config de lint, les tests Jest et PHPUnit | `eslint.config.js`, tests Jest (unitaires + pool simule + integration), tests Spring et PHPUnit ecrits et verifies |

Autres points rencontres :

| Probleme | Ce que j'ai fait |
|---|---|
| Laravel 10/11 bloques par Composer (avis de securite), lock resolu pour PHP 8.3 | Laravel 12 et PHP 8.3 dans la CI et l'image (le lab dit 8.2) |
| `matrix` inutilisable dans le `if:` d'un job | job `select` qui calcule la matrice |
| Au premier push, la CD peut arriver avant que les trois images existent | verification `docker manifest inspect`, saut propre avec une notice |
| Un Docker Build lance a la main (sans push) declencherait aussi la CD | condition `workflow_run.event == 'workflow_run'` dans `cd-demo.yml` |
| Les `<env>` de `phpunit.xml` forcent SQLite | sans `force="true"`, les variables du job (MySQL) passent avant |
| `SPRING_DATASOURCE_URL` (CI) passerait avant le profil de test H2 | `@TestPropertySource` sur le test unitaire |
| Actions `@v4` du lab sur un runtime Node 20 abandonne | majeures actuelles, Dependabot pour la suite |
| Ports partages avec d'autres projets sur ma machine | ports configurables dans la demo (defauts du lab), 48080 / 43000 / 48000 dans mon `.env` local |
| Spring trop lent a demarrer sur une machine chargee (unhealthy dans la demo) | `start_period` de 180 s dans le compose de demo |
| Images avec des failles HIGH/CRITICAL corrigeables | `apk`/`apt-get upgrade`, npm retire de l'image Express, Jackson et Tomcat mis a jour, `.trivyignore` justifie pour Spring |
| Avis npm de severite moderee sur `glob` (dependance de Jest) | dependance de dev uniquement, absente de l'image (`npm audit --omit=dev` : 0 vulnerabilite) |

## Preuves d'execution

Depot : https://github.com/achakaj/backend-cicd-lab (premier push le 17/12/2026).

Au premier push, les trois CI ne se sont pas lancees : les filtres `paths` ne
declenchent rien sur le tout premier push d'une branche. Je les ai lancees a la
main avec "Run workflow" (`workflow_dispatch`), ensuite tout s'est enchaine.

| Workflow | Run | Resultat |
|---|---|---|
| Spring Boot CI | [#4](https://github.com/achakaj/backend-cicd-lab/actions/runs/50177485978) | vert, 8 tests + 2 tests d'integration MySQL |
| Express.js CI | [#2](https://github.com/achakaj/backend-cicd-lab/actions/runs/50177519327) | vert, rapport JUnit en artefact |
| Laravel CI | [#3](https://github.com/achakaj/backend-cicd-lab/actions/runs/50177567371) | vert, rapport JUnit en artefact |
| Docker Build | [#9](https://github.com/achakaj/backend-cicd-lab/actions/runs/50177758632) | vert (les runs #7 et #8 aussi, une image par CI) |
| CD Demo | [#3](https://github.com/achakaj/backend-cicd-lab/actions/runs/50178188451) | vert, stack demarree et smoke tests OK |

Les runs #1 et #2 de CD Demo sont verts mais sautent le deploiement : les trois
images n'etaient pas encore toutes publiees (comportement prevu). Le run #3 est
celui qui deploie vraiment.

Pull de l'image depuis GHCR, sur ma machine :

```
$ docker pull ghcr.io/achakaj/spring-api:latest
Digest: sha256:d3478c9a515c6185fc0ef0ddfce69fc62a531c61e4f83f44ed08902469fdd483
Status: Downloaded newer image for ghcr.io/achakaj/spring-api:latest
```

Dependabot a ouvert 6 PR. Celle qui passe Spring Boot en 4.2.0 (PR #4) casse la
CI Spring et le build Docker : la CI a bien bloque une mise a jour majeure. Je ne
l'ai pas fusionnee.

### Captures

| | |
|---|---|
| Liste des runs | ![](docs/screenshots/01-actions-liste.png) |
| Spring Boot CI | ![](docs/screenshots/02-spring-ci.png) |
| Express.js CI | ![](docs/screenshots/03-express-ci.png) |
| Laravel CI | ![](docs/screenshots/04-laravel-ci.png) |
| Docker Build et rapport Trivy | ![](docs/screenshots/05-docker-build.png) |
| CD Demo | ![](docs/screenshots/06-cd-demo.png) |
| Smoke tests | ![](docs/screenshots/07-smoke-tests.png) |
| Packages GHCR | ![](docs/screenshots/08-packages.png) |
| Tags de spring-api | ![](docs/screenshots/09-package-spring-api.png) |
| PR Dependabot Spring Boot 4 en echec | ![](docs/screenshots/10-dependabot-pr.png) |
