# laravel-api

API produits en Laravel 12 (PHP 8.3), reprise du Lab 11 et adaptee au Lab 13 : `GET /api/health`, image Apache (etape 16) a la place de PHP-FPM + nginx, migrations au demarrage du conteneur et plus au build.

## Lancer en local

```bash
cp .env.example .env          # puis DB_PASSWORD et API_KEY
composer install
php artisan key:generate
php artisan migrate --seed
php artisan serve --port=8000
```

## Tests

```bash
php artisan test                               # SQLite en memoire (valeurs de phpunit.xml)
php artisan test --log-junit reports/junit.xml # rapport JUnit, comme dans la CI
```

Dans la CI, `DB_CONNECTION=mysql` et `DB_DATABASE=test_db` sont definis au niveau du job. Les `<env>` de `phpunit.xml` n'ecrasent pas une variable deja definie (pas d'attribut `force`), donc les memes tests tournent sur le MySQL du service.

## Docker

```bash
docker build -t laravel-api:local .
docker run -e APP_KEY=base64:... -e DB_HOST=... -e DB_DATABASE=... -e DB_USERNAME=... -e DB_PASSWORD=... -e API_KEY=... -p 8000:8080 laravel-api:local
```

`php:8.3-apache`, Composer copie depuis `composer:2`, `pdo_mysql`, `mod_rewrite`, DocumentRoot sur `public/`, Apache sur le port 8080 en utilisateur `www-data`, `APP_KEY` fournie a l'execution, HEALTHCHECK sur `/api/health`.
