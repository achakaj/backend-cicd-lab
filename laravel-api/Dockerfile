# syntax=docker/dockerfile:1
# Image de l'API Laravel (Lab 13) avec Apache + mod_php, comme demande a l'etape 16.
# Le lab utilise php:8.2-apache ; le composer.lock est resolu pour PHP 8.3 (Laravel 12), d'ou 8.3 ici.

# ---- Etape 1 : dependances Composer (composer n'existe pas dans l'image php) ----
FROM php:8.6-apache AS vendor
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
# git et unzip ne sont pas necessaires : --prefer-dist telecharge des archives zip lues par l'extension zip
# version de libzip-dev non epinglee : etape de build seulement, absente de l'image finale
# hadolint ignore=DL3008
RUN apt-get update \
 && apt-get install -y --no-install-recommends libzip-dev \
 && docker-php-ext-install zip \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /var/www/html
# composer.json/lock d'abord (cache), sans scripts : le code n'est pas encore copie
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --prefer-dist --no-progress --no-scripts --no-autoloader
# ensuite le code, puis l'autoloader optimise et la decouverte des paquets
COPY . .
RUN composer dump-autoload --optimize --classmap-authoritative --no-dev \
 && php artisan package:discover --ansi \
 && php artisan l5-swagger:generate

# ---- Etape 2 : image finale Apache ----
FROM php:8.6-apache AS runtime
# extension MySQL + opcache, mod_rewrite pour le .htaccess de Laravel
# puis correctifs Debian et suppression des en-tetes de compilation (inutiles a l'execution, alertes Trivy)
# hadolint ignore=DL3005
RUN docker-php-ext-install pdo_mysql opcache \
 && apt-get update \
 && apt-get upgrade -y \
 && apt-get purge -y --auto-remove linux-libc-dev libc6-dev libc-dev-bin \
 && rm -rf /var/lib/apt/lists/* \
 && a2enmod rewrite \
 && { \
      echo 'opcache.enable=1'; \
      echo 'opcache.validate_timestamps=0'; \
      echo 'opcache.memory_consumption=64'; \
    } > /usr/local/etc/php/conf.d/opcache-prod.ini \
 && mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
# Apache ecoute sur 8080 pour pouvoir tourner sans root (les ports < 1024 demandent root)
RUN sed -i 's/^Listen 80$/Listen 8080/' /etc/apache2/ports.conf \
 && sed -i 's/^ServerTokens OS/ServerTokens Prod/; s/^ServerSignature On/ServerSignature Off/' /etc/apache2/conf-available/security.conf
# DocumentRoot et <Directory> sur public/
COPY docker/apache/000-default.conf /etc/apache2/sites-available/000-default.conf
WORKDIR /var/www/html
COPY --from=vendor --chown=www-data:www-data /var/www/html /var/www/html
COPY --chmod=755 docker/entrypoint.sh /usr/local/bin/entrypoint
# storage et bootstrap/cache inscriptibles par www-data, le reste en lecture seule
RUN rm -rf tests docker \
 && chown -R www-data:www-data storage bootstrap/cache \
 && chmod -R ug+rwX storage bootstrap/cache \
 && chown www-data:www-data /var/run/apache2 /var/lock/apache2 /var/log/apache2
# APP_KEY n'est jamais dans l'image : elle vient de l'environnement au demarrage
ENV APP_ENV=production APP_DEBUG=false LOG_CHANNEL=stderr
USER www-data
EXPOSE 8080
# curl est present dans l'image php officielle (Debian)
HEALTHCHECK --interval=10s --timeout=3s --start-period=30s --retries=5 \
  CMD ["curl", "-fsS", "-o", "/dev/null", "http://127.0.0.1:8080/api/health"]
ENTRYPOINT ["entrypoint"]
CMD ["apache2-foreground"]
