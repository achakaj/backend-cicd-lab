#!/bin/sh
# Initialisation MySQL de la demo (lance une seule fois, au premier demarrage du volume)
# Une base par API : Hibernate, mysql2 et Eloquent ne creent pas la meme table "products".
set -e

mysql --protocol=socket -uroot -p"$MYSQL_ROOT_PASSWORD" <<SQL
CREATE DATABASE IF NOT EXISTS products_spring;
CREATE DATABASE IF NOT EXISTS products_express;
CREATE DATABASE IF NOT EXISTS products_laravel;
GRANT ALL PRIVILEGES ON products_spring.* TO '${MYSQL_USER}'@'%';
GRANT ALL PRIVILEGES ON products_express.* TO '${MYSQL_USER}'@'%';
GRANT ALL PRIVILEGES ON products_laravel.* TO '${MYSQL_USER}'@'%';
FLUSH PRIVILEGES;
SQL
